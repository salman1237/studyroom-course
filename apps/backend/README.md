# course-service

FastAPI service for the StudyRoom admission course (content, attempts, grading, progress).
Identity comes from Campus365; this service never stores passwords. See `docs/Architecture.md`.

```bash
uv sync                                                   # install (Python 3.12, uv.lock committed)
uv run uvicorn --factory app.main:create_app --port 8100 --no-access-log   # run; GET /api/v1/health
uv run pytest -q && uv run mypy --strict app && uv run ruff check . && uv run ruff format --check .
```

Settings are read from the environment, then `.env` at the repo root, then `apps/backend/.env`
(names: `docs/Technical_Requirements.md` §4). `create_app` routes uvicorn's own loggers through the
redacting structlog chain and disables uvicorn's access log (raw paths, query strings, client IPs); the app logs one
`http_request` line per request with the route template instead. `--no-access-log` is belt and braces.
