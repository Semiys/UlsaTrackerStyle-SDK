<#
.SYNOPSIS
Deploys UlsaTrackerStyle SDK 0.0.7 to an Ubuntu VM in Yandex Cloud.
.DESCRIPTION
Run from the repository after signing in to the Yandex Cloud CLI. The folder
must allow you to create compute and network resources. The VM and its static
IPv4 are retained. Rerun with the same folder and name to use the same deployment.
.EXAMPLE
.\deploy\deploy-yandex.ps1 -FolderId $folder -SshPublicKeyPath ~/.ssh/id_ed25519.pub -SshSourceIp $myPublicIp -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('\A[a-z0-9]{20}\z')]
    [string]$FolderId,

    [Parameter(Mandatory)]
    [string]$SshPublicKeyPath,

    [Parameter(Mandatory)]
    [ValidatePattern('\A\d{1,3}(?:\.\d{1,3}){3}\z')]
    [string]$SshSourceIp,

    [ValidatePattern('\A[a-z](?:[a-z0-9-]{1,35}[a-z0-9])\z')]
    [string]$Name = 'ulsatracker',

    [ValidatePattern('\Aru-central1-[a-z]\z')]
    [string]$Zone = 'ru-central1-a',

    [string]$YcExecutable = 'yc'
)

$ErrorActionPreference = 'Stop'
$installerLabel = 'ulsa-install=release-007'
$releaseCommit = 'b289696328b7966f2411155898672a2ff372f9f7'
$releaseFiles = @(
    'docker-compose.yml', 'docker-compose.vps.yml', 'deploy/Caddyfile', 'deploy/Caddyfile.ip',
    'grafana/clickhouse-users.xml', 'grafana/clickhouse-server.xml', 'grafana/clickhouse-private.xml',
    'grafana/provisioning', 'grafana/lab5-dashboard.json', 'prometheus/prometheus.yml', 'scripts/lab6-database.sh'
)

function Invoke-YcJson {
    param([string[]]$Command)
    $output = & $yc @Command --folder-id $FolderId --format json --no-browser
    if ($LASTEXITCODE -ne 0) {
        throw ('Yandex Cloud CLI failed for {0}. Rerun with the same name to resume.' -f ($Command[0..2] -join ' '))
    }
    if ($output) { ($output -join "`n") | ConvertFrom-Json }
}

function Find-DeploymentResource {
    param([string]$Service, [string]$Kind, [string]$ResourceName)
    $matchesByName = @(Invoke-YcJson @($Service, $Kind, 'list') | Where-Object { $_.name -ceq $ResourceName })
    if ($matchesByName.Count -gt 1 -or ($matchesByName.Count -eq 1 -and
        $matchesByName[0].labels.'ulsa-install' -cne 'release-007')) {
        throw "Resource name conflict for $Kind '$ResourceName'. Choose another deployment name."
    }
    $matchesByName | Select-Object -First 1
}

function Get-OrCreateDeploymentResource {
    param([string]$Service, [string]$Kind, [string]$ResourceName, [string[]]$Options = @())
    $resource = Find-DeploymentResource $Service $Kind $ResourceName
    if ($resource) { return $resource }
    Write-Host "Creating $Kind $ResourceName"
    Invoke-YcJson (@($Service, $Kind, 'create', '--name', $ResourceName, '--labels', $installerLabel) + $Options)
}

function Confirm-Installation {
    param([string]$Address)
    $origin = "https://$Address"
    $deadline = [DateTime]::UtcNow.AddMinutes(10)
    while ([DateTime]::UtcNow -lt $deadline) {
        try {
            $reply = Invoke-RestMethod -Uri "$origin/health" -TimeoutSec 10
            if ($reply.storage -eq 'clickhouse' -and $reply.demoMode -eq $false -and $reply.version -eq '0.12.3') {
                Write-Output "$origin/"
                return
            }
        } catch {
            Write-Verbose "Waiting for HTTPS at $origin"
        }
        Start-Sleep -Seconds 8
    }
    throw "HTTPS is still unavailable at $origin. Check /var/log/cloud-init-output.log or the VM serial log. To retry installation on the existing VM, connect as ulsa-admin and run: sudo bash /var/lib/ulsa-install/install.sh $Address"
}

$clientIp = [IPAddress]::Parse($SshSourceIp)
if ($clientIp.ToString() -cne $SshSourceIp -or $clientIp.Equals([IPAddress]::Any)) {
    throw 'SshSourceIp must be your public IPv4 address in dotted decimal notation.'
}
$publicKey = (Get-Content -Raw -LiteralPath $SshPublicKeyPath).Trim()
if ($publicKey -notmatch '\A(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(?:256|384|521)) ([A-Za-z0-9+/]+={0,2})(?: [^\r\n]*)?\z') {
    throw 'SshPublicKeyPath must point to one OpenSSH public key (.pub).'
}
$publicKey = "$($Matches[1]) $($Matches[2])"

$installer = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'install.sh')
if (-not $PSCmdlet.ShouldProcess("$FolderId/$Name", 'Create or reuse the VM, disk, network and static IPv4')) { return }
$yc = (Get-Command $YcExecutable -CommandType Application).Source

$mutex = New-Object Threading.Mutex($false, "ulsatracker-install-$FolderId-$Name")
$locked = $false
$archive = $null
$metadata = $null
try {
    try { $locked = $mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $locked = $true }
    if (-not $locked) { throw 'This deployment is already running on this computer.' }

    $vm = Find-DeploymentResource compute instance $Name
    if (-not $vm) {
        $repo = Split-Path -Parent $PSScriptRoot
        $archive = [IO.Path]::GetTempFileName()
        & git -C $repo archive --format=tar.gz --output=$archive $releaseCommit -- @releaseFiles
        if ($LASTEXITCODE -ne 0) { throw "Could not archive release $releaseCommit. Use a full clone of the repository." }
        $archiveB64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($archive))
        $installerB64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($installer.Replace("`r`n", "`n")))

        $network = Get-OrCreateDeploymentResource vpc network "$Name-net"
        $subnet = Get-OrCreateDeploymentResource vpc subnet "$Name-subnet" @(
            '--zone', $Zone, '--network-id', $network.id, '--range', '10.87.20.0/24'
        )
        $group = Get-OrCreateDeploymentResource vpc security-group "$Name-web" @(
            '--network-id', $network.id,
            '--rule', 'direction=ingress,port=80,protocol=tcp,v4-cidrs=[0.0.0.0/0]',
            '--rule', 'direction=ingress,port=443,protocol=tcp,v4-cidrs=[0.0.0.0/0]',
            '--rule', "direction=ingress,port=22,protocol=tcp,v4-cidrs=[$clientIp/32]",
            '--rule', 'direction=egress,port=any,protocol=tcp,v4-cidrs=[0.0.0.0/0]',
            '--rule', 'direction=egress,port=53,protocol=udp,v4-cidrs=[0.0.0.0/0]',
            '--rule', 'direction=egress,port=123,protocol=udp,v4-cidrs=[0.0.0.0/0]'
        )
        if ($subnet.zone_id -ne $Zone -or $subnet.network_id -ne $network.id -or $group.network_id -ne $network.id) {
            throw 'The existing network resources do not match the requested deployment.'
        }
        $address = Get-OrCreateDeploymentResource vpc address "$Name-ip" @('--external-ipv4', "zone=$Zone")
        $publicIp = $address.external_ipv4_address.address
        if (-not $publicIp -or $address.external_ipv4_address.zone_id -ne $Zone) {
            throw 'The IPv4 address does not match the deployment zone.'
        }
        $metadata = [IO.Path]::GetTempFileName()
        $cloudConfig = @"
#cloud-config
ssh_pwauth: false
users:
  - name: ulsa-admin
    groups: sudo
    sudo: ['ALL=(ALL) NOPASSWD:ALL']
    shell: /bin/bash
    ssh_authorized_keys:
      - $publicKey
write_files:
  - path: /var/lib/ulsa-install/install.sh
    permissions: '0700'
    encoding: b64
    content: $installerB64
  - path: /var/lib/ulsa-install/release.tar.gz
    permissions: '0600'
    encoding: b64
    content: $archiveB64
runcmd:
  - [bash, /var/lib/ulsa-install/install.sh, '$publicIp']
"@
        [IO.File]::WriteAllText($metadata, $cloudConfig, [Text.UTF8Encoding]::new($false))

        $vm = Get-OrCreateDeploymentResource compute instance $Name @(
            '--zone', $Zone, '--platform', 'standard-v3', '--cores', '2', '--core-fraction', '100', '--memory', '4',
            '--create-boot-disk', "name=$Name-boot,auto-delete=true,image-folder-id=standard-images,image-family=ubuntu-2404-lts,size=25,type=network-hdd",
            '--network-interface', "subnet-id=$($subnet.id),security-group-ids=$($group.id),nat-ip-version=ipv4,nat-address=$publicIp",
            '--metadata', 'enable-oslogin=false', '--metadata-from-file', "user-data=$metadata"
        )
    } elseif ($vm.status -eq 'STOPPED') {
        Invoke-YcJson @('compute', 'instance', 'start', '--id', $vm.id) | Out-Null
        $vm = Invoke-YcJson @('compute', 'instance', 'get', '--id', $vm.id)
    }

    $attachedIp = $vm.network_interfaces[0].primary_v4_address.one_to_one_nat.address
    if (-not $attachedIp) { throw "VM '$Name' has no public IPv4 address." }
    Write-Host "VM $Name ($($vm.id)). Waiting for the public HTTPS endpoint."
    Confirm-Installation $attachedIp
} finally {
    foreach ($file in @($archive, $metadata)) {
        if ($file) { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue }
    }
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
