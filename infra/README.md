# infra

`docker-compose.yml` (F003): postgres 16 (host `127.0.0.1:5433`) and course-service (host `127.0.0.1:8100`), both
with healthchecks. course-service is healthy only when `GET /api/v1/health/ready` returns 200 (database reachable).

```bash
docker compose -f infra/docker-compose.yml up -d --build --wait   # or: bash init.sh / bash scripts/verify.sh smoke
docker compose -f infra/docker-compose.yml up -d --wait postgres  # only the DB, for backend pytest
docker compose -f infra/docker-compose.yml logs -f course-service
docker compose -f infra/docker-compose.yml down                   # keeps the pgdata volume
```

Credentials default to the local-dev values from `.env.example` (`POSTGRES_*` can be overridden from the shell).
Ports bind to localhost only. A phone reaches course-service through `adb reverse` (`docs/Testing_Standards.md` §9).
