# Эксплуатация UlsaTrackerStyle SDK

## Развёртывание

Для локального запуска выполните [быструю установку](../README.md#быстрая-установка). Проверьте `docker compose ps` и http://localhost:8080/health. Тома сохраняются после `docker compose down`. Для чтения журнала используйте `docker compose logs --tail=100 app db dashboard`. Prometheus доступен внутри проекта. Состояние сборщика можно проверить командой `docker compose exec prometheus wget -qO- http://localhost:9090/-/ready`.

### Linux-сервер с HTTPS

Оба установщика поднимают готовые образы выпуска `0.0.7`. Для демонстрации подойдёт ВМ с 2 vCPU, 4 ГБ RAM и диском 25 ГБ.

#### Готовая ВМ с Ubuntu 24.04

Откройте входящие TCP 80 и 443. Для доступа по SSH разрешите TCP 22 со своего публичного IP. Передайте на ВМ файл [`deploy/install.sh`](../deploy/install.sh), затем запустите его с публичным IPv4 или доменом. Для домена заранее направьте DNS A-запись на IP ВМ.

```bash
sudo bash install.sh stats.example.org
```

Установщик подготовит Docker при необходимости, скачает конфигурацию выпуска, сгенерирует пароли и запустит Compose. Настройки хранятся в `/opt/ulsatracker/.env.vps`. Повторите команду с прежним адресом, чтобы запустить существующий стенд с теми же настройками и томами. При выборе IPv4 Caddy запрашивает короткоживущий сертификат для IP. [Сертификаты Let's Encrypt для IP](https://letsencrypt.org/2026/01/15/6day-and-ip-general-availability).

#### Yandex Cloud из PowerShell

Установите [Yandex Cloud CLI](https://yandex.cloud/ru/docs/cli/quickstart) и выполните `yc init`. Выберите каталог, где у вас есть доступ к созданию ВМ, сети и публичного IP. Подготовьте открытый SSH-ключ, например `id_ed25519.pub`. Адрес в `SshSourceIp` — публичный IPv4 вашей сети для подключения к ВМ.

Склонируйте `main` обычным `git clone` с историей и в корне репозитория подставьте свои значения.

```powershell
$folderId = 'ID_КАТАЛОГА'
$publicIp = 'ВАШ_ПУБЛИЧНЫЙ_IP'
$keyPath = "$HOME\.ssh\id_ed25519.pub"
.\deploy\deploy-yandex.ps1 -FolderId $folderId -SshPublicKeyPath $keyPath -SshSourceIp $publicIp -WhatIf
```

Для запуска повторите последнюю строку без `-WhatIf`. Скрипт создаст сеть, ВМ Ubuntu 24.04 со статическим IPv4 и запустит установщик через `cloud-init`. Команда выведет HTTPS-адрес после проверки `/health`. Повторный запуск с теми же `FolderId` и `Name` использует существующую ВМ. [Создание ВМ с cloud-init](https://yandex.cloud/ru/docs/compute/operations/vm-create/create-with-cloud-init-scripts) · [Тарификация](https://yandex.cloud/ru/docs/compute/pricing).

После прогона временного стенда удалите ВМ, проверьте удаление загрузочного диска и отдельно освободите зарезервированный IP. Затем удалите созданную группу безопасности, подсеть и сеть. Пустой тестовый каталог можно удалить последним.

При задержке запуска смотрите `/var/log/cloud-init-output.log` на ВМ или вывод последовательного порта в консоли Yandex Cloud. Если нужно повторить установку на этой ВМ, подключитесь как `ulsa-admin` и выполните `sudo bash /var/lib/ulsa-install/install.sh ПУБЛИЧНЫЙ_IP_ВМ`.

#### Ручная настройка Compose

На сервере с Docker Engine, Compose 2.24.4+, Git и OpenSSL выполните из корня клона ветки `lab7`:

```bash
umask 077
cp -i .env.vps.example .env.vps
openssl rand -hex 32
openssl rand -hex 32
nano .env.vps
docker compose --env-file .env.vps -f docker-compose.yml -f docker-compose.vps.yml up -d --wait
```

В `.env.vps` укажите домен без протокола и два разных сгенерированных пароля. Для короткой пробы без домена укажите публичный IPv4 и `ULSA_CADDYFILE=Caddyfile.ip`. В этом случае Caddy запрашивает короткоживущий сертификат Let's Encrypt для IP. Если IP поменяется, адрес клиента нужно обновить. [Сертификаты для IPv4 и IPv6](https://letsencrypt.org/2026/01/15/6day-and-ip-general-availability)

#### Проверка и обслуживание

Откройте `https://адрес-стенда/health`. Для серверной установки ожидаются `storage: "clickhouse"` и `demoMode: false`. При задержке выпуска сертификата посмотрите `logs caddy`. На ВМ, которую подготовил установщик, запускайте Compose из `/opt/ulsatracker` с правами администратора. Для всех команд Compose на сервере добавляйте `--env-file .env.vps -f docker-compose.yml -f docker-compose.vps.yml` после `docker compose`. Снаружи доступны порты Caddy 80 и 443, а ClickHouse, Grafana и Prometheus остаются во внутренней сети.

### Проверка с телефона

Создайте тестовый проект и приложение Android. Используйте его package name, например `ru.semius.domcollection`, и ключ из кабинета. В `local.properties` приложения «Дом Коллекционера» укажите `ulsaTracker.endpoint` с полным HTTPS-адресом и `ulsaTracker.ingestKey` с выданным ключом. Соберите debug APK. Выключите Wi-Fi на телефоне, откройте приложение, выполните несколько действий и нажмите «Обновить события» в кабинете. С тем же доменом и восстановленными данными аккаунтов переезд по новому IP совместим с уже установленным APK.

## Обновление

Закрепите текущий Git-коммит и запишите теги двух образов. Сделайте копию перед сменой версии. После перехода на ветку выпуска выполните `docker compose pull` и `docker compose up -d --wait`. Проверяйте `/health`, вход и контрольное событие. Миграции применяются при запуске. При откате используйте совместимый checkout предыдущего выпуска и копию до миграции.

## Резервное копирование

В Bash остановите запись командой `docker compose stop app`. Сделайте логическую копию ClickHouse и отдельно сохраните данные кабинета:

```bash
umask 077
mkdir -p backup
docker compose run --rm backup
docker compose run --rm --no-deps -T --entrypoint tar app -C /app/data -czf - . > backup/accounts-data.tar.gz
docker compose up -d --wait
```

Скопируйте оба архива и конфигурацию стенда в защищённое хранилище вне ВМ. Скопируйте `.env.vps` защищённым способом. Для восстановления в чистом проекте сначала создайте `backup/` с двумя архивами, затем выполните:

```bash
docker compose up -d --wait db
docker compose run --rm restore
docker compose run --rm --no-deps -T --user 0 --entrypoint tar app -C /app/data -xzf - < backup/accounts-data.tar.gz
docker compose up -d --wait
```

Сервисы `backup` и `restore` работают со схемой, событиями, записями приёма и миграциями. Восстановление требует пустой базы. SQLite-архив сохраняет проекты, аккаунты и проверку ключей. Панели владельцев пересоздаются при открытии, история метрик в этих архивах отсутствует.

## План восстановления

Оценки приведены для небольшого стенда при наличии ежедневной внешней копии. Засекайте фактическое время при собственной проверке.

| Сбой | Как заметить | Действия | Время | Потеря данных |
|---|---|---|---|---|
| Упало приложение | `/health` недоступен | Проверить `docker compose logs app`, устранить причину, выполнить `docker compose up -d --wait app` | 5–15 мин | Подтверждённые записи сохраняются при исправном диске |
| Повреждена база | ClickHouse не проходит проверку готовности, новые события отклоняются | Сохранить повреждённый том для диагностики. В чистом проекте выполнить `restore` и сверить статистику | 15–30 мин | До 24 ч |
| Неудачное обновление | Новые контейнеры не готовы или сценарий проверки даёт сбой | Перейти на checkout предыдущего выпуска и поднять его из копии, сделанной до обновления | 15–30 мин | Записи после копии перед обновлением |
| Потерян сервер | ВМ и кабинет недоступны | Поднять новую ВМ, восстановить оба архива и конфигурацию, обновить DNS, проверить событием с прежнего ключа | 30–90 мин плюс DNS | До 24 ч |
