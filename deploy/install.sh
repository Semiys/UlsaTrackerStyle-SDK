#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
    cat <<'USAGE'
Usage: sudo bash install.sh <public IPv4 or domain>

Installs UlsaTrackerStyle SDK 0.0.7 on Ubuntu 24.04 in /opt/ulsatracker.
Open TCP 80 and 443. With a domain, point its A record to this server first.
Run the same command again to check or restart the deployment with its existing data.
USAGE
}

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

check_release() {
    local config=$1/docker-compose.yml
    if ! grep -Eq '^    image: semiys/ulsatrackerstyle-sdk:0[.]0[.]7[[:space:]]*$' "$config" ||
        ! grep -Eq '^    image: semiys/ulsatrackerstyle-frontend:0[.]0[.]7[[:space:]]*$' "$config"; then
        fail "$1 does not contain the expected 0.0.7 release. Check that directory before retrying."
    fi
}

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
    usage
    exit 0
fi
if [[ $# -ne 1 ]]; then
    usage >&2
    exit 2
fi
[[ $EUID == 0 ]] || fail 'Run this installer with sudo.'

origin=${1,,}
caddyfile=Caddyfile
if [[ $origin =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then
    IFS=. read -r -a octets <<< "$origin"
    for octet in "${octets[@]}"; do
        [[ $octet == 0 || $octet != 0* ]] && (( 10#$octet <= 255 )) || fail 'Invalid IPv4 address.'
    done
    caddyfile=Caddyfile.ip
elif [[ ! $origin =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$ ||
    ! $origin =~ \.[a-z][a-z0-9-]*$ || ${#origin} -gt 253 ]]; then
    fail 'Use a public IPv4 address or domain without a scheme, port or path.'
fi

. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 24.04 ]] || fail 'This installer requires Ubuntu 24.04.'

release_dir=/opt/ulsatracker
release_archive=$(dirname -- "$(realpath -- "$0")")/release.tar.gz
umask 077
exec 9>/run/lock/ulsatracker-install.lock
flock -n 9 || fail 'Another UlsaTracker installation is running.'

packages=()
if ! command -v docker >/dev/null; then packages+=(docker.io docker-compose-v2); fi
if ! command -v openssl >/dev/null; then packages+=(openssl); fi
if ! command -v curl >/dev/null; then packages+=(curl ca-certificates); fi
if [[ ! -d $release_dir && ! -f $release_archive ]] && ! command -v git >/dev/null; then
    packages+=(git)
fi
if (( ${#packages[@]} )); then
    export DEBIAN_FRONTEND=noninteractive
    apt-get -o Acquire::Retries=2 update
    apt-get -o Acquire::Retries=2 install -y --no-install-recommends "${packages[@]}"
fi

compose_version=$(docker compose version --short) || fail 'Install the Docker Compose plugin, version 2.24.4 or newer.'
if [[ ! $compose_version =~ ^v?([0-9]+\.[0-9]+\.[0-9]+) ]] ||
    ! dpkg --compare-versions "${BASH_REMATCH[1]}" ge 2.24.4; then
    fail 'Docker Compose 2.24.4 or newer is required.'
fi
systemctl enable --now docker

scratch=
settings_tmp=
trap 'if [[ -n $settings_tmp ]]; then rm -f -- "$settings_tmp"; fi; if [[ -n $scratch ]]; then rm -rf -- "$scratch"; fi' EXIT
if [[ ! -e $release_dir ]]; then
    scratch=$(mktemp -d /opt/.ulsatracker-install.XXXXXXXX)
    if [[ -f $release_archive ]]; then
        tar -xzf "$release_archive" -C "$scratch"
    else
        git init --quiet "$scratch"
        git -C "$scratch" fetch --quiet --depth 1 https://github.com/Semiys/UlsaTrackerStyle-SDK.git b289696328b7966f2411155898672a2ff372f9f7
        git -C "$scratch" checkout --quiet --detach FETCH_HEAD
    fi
    check_release "$scratch"
    mv -T -- "$scratch" "$release_dir"
    scratch=
fi

cd "$release_dir"
check_release "$release_dir"
if [[ -L .env.vps ]]; then fail 'Expected .env.vps to be a regular file.'; fi
if [[ -e .env.vps ]]; then
    saved_caddyfile=$(sed -n 's/^ULSA_CADDYFILE=//p' .env.vps)
    if ! grep -Fqx "ULSA_DOMAIN=$origin" .env.vps || [[ ${saved_caddyfile:-Caddyfile} != "$caddyfile" ]]; then
        fail 'The existing .env.vps uses another address or Caddy configuration. Review it before retrying.'
    fi
else
    settings_tmp=$(mktemp .env.vps.XXXXXXXX)
    db_password=$(openssl rand -hex 32)
    grafana_password=$(openssl rand -hex 32)
    printf 'ULSA_DOMAIN=%s\nULSA_CADDYFILE=%s\nULSA_DB_PASSWORD=%s\nULSA_GRAFANA_PASSWORD=%s\n' \
        "$origin" "$caddyfile" "$db_password" "$grafana_password" > "$settings_tmp"
    unset db_password grafana_password
    mv -- "$settings_tmp" .env.vps
    settings_tmp=
fi
chmod 600 .env.vps

compose=(docker compose --env-file .env.vps -f docker-compose.yml -f docker-compose.vps.yml)
unset ULSA_DOMAIN ULSA_CADDYFILE ULSA_DB_PASSWORD ULSA_GRAFANA_PASSWORD
"${compose[@]}" config --quiet
"${compose[@]}" up -d --wait --wait-timeout 180

if [[ $caddyfile == Caddyfile.ip ]]; then
    probe=(--connect-to "$origin:443:127.0.0.1:443")
else
    probe=(--resolve "$origin:443:127.0.0.1")
fi
for (( attempt=1; attempt<=36; attempt++ )); do
    # Use the public TLS identity over loopback. The launcher also checks it from outside the VM.
    if curl --noproxy '*' --fail --silent --output /dev/null --max-time 5 "${probe[@]}" "https://$origin/health"; then
        printf 'UlsaTrackerStyle SDK is ready at https://%s/\n' "$origin"
        exit 0
    fi
    sleep 5
done
"${compose[@]}" logs --tail 25 caddy >&2
fail "HTTPS is not ready. Check DNS or inbound TCP 80/443 and retry the same command. Deployment is in $release_dir."
