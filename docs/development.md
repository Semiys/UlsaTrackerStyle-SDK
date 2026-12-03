# Разработка

Нужны Node.js 24, npm, Git, Docker в режиме Linux-контейнеров и Compose 2.24.4+. Для запуска Kotlin SDK из исходников используйте [руководство Kotlin](../sdk/kotlin/README.md).

## Команды

```bash
npm ci --omit=optional
npm --prefix frontend ci
npm run test:release
npm --prefix frontend run build
docker buildx build --target runtime --load -t semiys/ulsatrackerstyle-sdk:0.0.7 .
docker buildx build -f frontend/Dockerfile --load -t semiys/ulsatrackerstyle-frontend:0.0.7 .
docker compose up -d --wait
```

Локальные команды сборки создают теги, которые использует базовый Compose. Стенд доступен на http://localhost:8080. Для повторного прогона на пустых томах выделите отдельное Compose-имя и освободите порт 8080. Пройдите [сценарий проверки](testing.md). Полный `npm test` включает также исторические сценарии DuckDB, для них установите зависимости с optional-пакетами.

## Структура

| Путь | Назначение |
|---|---|
| `src/`, `src/migrations/` | Express API, хранилища и миграции ClickHouse |
| `frontend/`, `public/`, `views/` | React-кабинет, общие ресурсы и прежние страницы Express |
| `sdk/kotlin/`, `sdk/js/` | SDK для Android/JVM и веба |
| `grafana/`, `prometheus/`, `deploy/` | Панели, метрики и входящий HTTPS |
| `scripts/`, `test/`, `docs/` | Служебные команды, проверки и документация |

## Изменения и выпуск

1. Опишите проблему и ожидаемый результат в [Issues](https://github.com/Semiys/UlsaTrackerStyle-SDK/issues).
2. Создайте ветку от актуальной `main`. Коммит должен описывать одно изменение, например `fix: уточнить время приёма события`.
3. Проверьте сборку, тесты и затронутые шаги из [сценария проверки](testing.md). Откройте Pull Request в `main` со ссылкой на задачу и результатами проверок.
4. Добавляйте миграции новыми файлами. При выпуске меняйте версии согласованно и используйте новый тег образа. Сохраняйте ветки выпущенных лабораторных работ для воспроизведения запуска.

Ключи, файлы `.env.vps`, базы и резервные копии держите вне Git. При ошибке приложите к задаче версию, шаги воспроизведения и очищенные от секретов логи.
