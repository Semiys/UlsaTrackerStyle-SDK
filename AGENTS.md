# Правила работы с репозиторием

Стек: Node.js 24, Express, React, TypeScript, ClickHouse, SQLite, Grafana, Prometheus, Docker Compose.

- Установить зависимости: `npm ci --omit=optional` и `npm --prefix frontend ci`.
- Проверить изменения: `npm run test:release` и `npm --prefix frontend run build`.
- Собрать API: `docker buildx build --target runtime --load -t semiys/ulsatrackerstyle-sdk:0.0.7 .`.
- Собрать кабинет: `docker buildx build -f frontend/Dockerfile --load -t semiys/ulsatrackerstyle-frontend:0.0.7 .`.
- Запустить: `docker compose up -d --wait`, кабинет по адресу http://localhost:8080.

API находится в `src/`, кабинет в `frontend/`, библиотеки в `sdk/`, инструкции в `docs/`. Миграции добавляйте в `src/migrations/` новыми файлами. Сохраняйте опубликованные теги и имя Compose-проекта. Ведите изменения через ветку и Pull Request. Ключи, базы, резервные копии и `.env.vps` храните вне Git. Проверяйте затронутые шаги в [docs/testing.md](docs/testing.md). Подробнее в [docs/development.md](docs/development.md).
