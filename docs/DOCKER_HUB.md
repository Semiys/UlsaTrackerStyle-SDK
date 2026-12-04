# UlsaTrackerStyle SDK

Сервис продуктовой аналитики для Android-приложений и сайтов. API принимает события, сохраняет их в ClickHouse и передаёт статистику в React-кабинет и Grafana.

## Запуск 0.0.7

Docker Compose скачивает два образа выпуска. Каждый содержит `linux/amd64` и `linux/arm64`.

| Компонент | Образ |
| --- | --- |
| API | `semiys/ulsatrackerstyle-sdk:0.0.7` |
| React-кабинет | `semiys/ulsatrackerstyle-frontend:0.0.7` |

Для локальной демонстрации запустите Compose из ветки `lab7` и откройте `http://localhost:8080`. [Команды запуска](https://github.com/Semiys/UlsaTrackerStyle-SDK#быстрая-установка).

Для доступа из интернета в `main` есть установщики на готовую Ubuntu 24.04 и на Yandex Cloud. Они поднимают тот же выпуск с HTTPS и выводят адрес кабинета. [Инструкция по развёртыванию](https://github.com/Semiys/UlsaTrackerStyle-SDK/blob/main/docs/operations.md#linux-сервер-с-https).

## Подключение SDK

- [Kotlin SDK 0.2.0 для Android и JVM](https://github.com/Semiys/UlsaTrackerStyle-SDK/tree/main/sdk/kotlin#подключение-из-maven-central).
- [JavaScript SDK 0.1.1 для сайтов](https://github.com/Semiys/UlsaTrackerStyle-SDK/tree/main/sdk/js).

## Предыдущие выпуски

Для старого тега используйте ветку и команды его выпуска. [ЛР1](https://github.com/Semiys/UlsaTrackerStyle-SDK/blob/main/docs/LAB1.md) · [ЛР2](https://github.com/Semiys/UlsaTrackerStyle-SDK/blob/main/docs/LAB2.md) · [ЛР3](https://github.com/Semiys/UlsaTrackerStyle-SDK/blob/main/docs/LAB3.md) · [ЛР4](https://github.com/Semiys/UlsaTrackerStyle-SDK/blob/main/docs/LAB4.md) · [История выпусков](https://github.com/Semiys/UlsaTrackerStyle-SDK/blob/main/CHANGELOG.md).
