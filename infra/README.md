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

## Deployed course-service (D-066)

`deploy/` runs course-service at **https://api-studyroom.salmandev.io** on the Dokploy VPS: Dokploy project
`admission-aid`, compose service `course-service-api`, built from this repo's `main` branch
(`infra/deploy/docker-compose.yml`). A push to `main` that changes `apps/backend/`, `apps/admin/`,
`packages/api-contract/`, `content/` or `infra/deploy/` redeploys it.

- `postgres` (16.16, volume `pgdata`, no host port), `course-service` (migrations with `alembic upgrade head`, then
  uvicorn, 4 workers) and `catalog-sync` (on every start: the university guide, `import --all`, then the daily sync at
  21:00 UTC). Dokploy's Traefik routes the domain to `course-service:8100` with a Let's Encrypt certificate.
- Secrets live only in the Dokploy environment of the compose service: the database password `POSTGRES_PASSWORD`
  (required), `ADMIN_UIDS` (optional, F081: who gets into the admin console) and `GUIDE_ADMIN_UIDS` (optional,
  F077). Never in git.
- `admin` (F081, D-068): the admin console at https://admissionaid.salmandev.io. `infra/deploy/admin.Dockerfile`
  builds `apps/admin` with Node and serves it with nginx (`admin-nginx.conf`: the single-page app, hashed assets
  cached for a year, gzip, `/api/` forwarded to `course-service:8100` without cookies, strict CSP and security
  headers from `admin-headers.conf`, no access log, error log at `crit` only). `python scripts/smoke_admin.py`
  (part of `verify.sh smoke`) builds the image and checks all of that against a stub course-service. Dokploy routes the domain to `admin:80`. A push that changes `apps/admin/`
  or `packages/api-contract/` redeploys too. To let someone in: they sign in, the console shows their Campus365
  user id, and an admin adds it to `ADMIN_UIDS` in the Dokploy environment, then redeploys.
- `infra/deploy/Dockerfile` builds from the repo root: unlike `apps/backend/Dockerfile` it carries `alembic/` and
  `content/catalog`, `content/universities` and `content/figures`, which the migrations and the importer need
  (`apps/backend/tests/test_deploy_image.py` fails if a folder the importer reads is missing).
- Check it: `curl https://api-studyroom.salmandev.io/api/v1/health/ready` gives `{"status":"ok","database":"ok"}`.
- Try the stack locally: set the database password variable to any value in your shell, then
  `docker compose -p aa-deploy-test -f infra/deploy/docker-compose.yml up -d --wait`.
