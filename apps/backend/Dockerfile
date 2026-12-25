# course-service image, built by infra/docker-compose.yml (F003). Image tags checked with `docker pull` (D-012).
FROM ghcr.io/astral-sh/uv:0.14.0 AS uv

FROM python:3.12.16-slim
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/opt/venv \
    PATH=/opt/venv/bin:$PATH \
    PYTHONUNBUFFERED=1
# uvicorn worker processes (uvicorn reads WEB_CONCURRENCY): one is CPU-bound below the NFR-P1 targets at 50 concurrent
# users, four meet them (F065, D-065). Each worker has its own DB pool (up to 15 connections) and identity cache.
ENV WEB_CONCURRENCY=4
WORKDIR /srv
COPY pyproject.toml uv.lock .python-version ./
RUN uv sync --locked --no-dev --no-install-project
COPY app ./app
RUN useradd --system --uid 10001 --no-create-home course
USER course
EXPOSE 8100
CMD ["uvicorn", "--factory", "app.main:create_app", "--host", "0.0.0.0", "--port", "8100", "--no-access-log"]
