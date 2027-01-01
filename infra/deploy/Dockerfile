# Deployed course-service image (Dokploy, D-066). Build context: the repo root (infra/deploy/docker-compose.yml).
# Unlike apps/backend/Dockerfile (local dev, app/ only), it also carries alembic/ (migrations run before uvicorn
# starts) and content/ (the importer reads content/catalog, content/universities and content/figures from a checkout layout:
# app/importer/paths.py walks up from app/ to find content/). Same base images as apps/backend/Dockerfile (D-012).
FROM ghcr.io/astral-sh/uv:0.14.0 AS uv

FROM python:3.12.16-slim
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/opt/venv \
    PATH=/opt/venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1
# uvicorn worker processes: four meet the NFR-P1 targets at 50 concurrent users (F065, D-065).
ENV WEB_CONCURRENCY=4
WORKDIR /repo/apps/backend
COPY apps/backend/pyproject.toml apps/backend/uv.lock apps/backend/.python-version ./
RUN uv sync --locked --no-dev --no-install-project
COPY apps/backend/app ./app
COPY apps/backend/alembic ./alembic
COPY apps/backend/alembic.ini ./
COPY content/catalog /repo/content/catalog
COPY content/universities /repo/content/universities
COPY content/figures /repo/content/figures
COPY content/file_papers /repo/content/file_papers
RUN useradd --system --uid 10001 --no-create-home course
USER course
EXPOSE 8100
# Migrations first (one container runs them; the importer service waits for this one to be healthy), then uvicorn.
CMD ["sh", "-c", "alembic upgrade head && exec uvicorn --factory app.main:create_app --host 0.0.0.0 --port 8100 --no-access-log --proxy-headers --forwarded-allow-ips='*'"]
