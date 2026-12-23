"""F003: GET /api/v1/health/ready is 200 when the database answers and 503 (`db_unavailable`) when it doesn't.

Needs the compose Postgres on localhost:5433 (`docker compose -f infra/docker-compose.yml up -d --wait postgres`).
"""

import asyncio
import io
import json
import time

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.logging import configure_logging
from app.main import create_app
from app.modules.health import repo, service

UNREACHABLE_DB = "postgresql+asyncpg://course:not-the-password@127.0.0.1:1/course"


def test_ready_is_200_when_database_answers(client: TestClient) -> None:
    r = client.get("/api/v1/health/ready")
    assert r.status_code == 200, r.text
    assert r.json() == {"status": "ok", "database": "ok"}


def test_ready_is_503_envelope_when_database_is_down() -> None:
    app = create_app(Settings(_env_file=None, app_env="ci", database_url=UNREACHABLE_DB))
    started = time.monotonic()
    with TestClient(app, raise_server_exceptions=False) as c:
        r = c.get("/api/v1/health/ready", headers={"Authorization": "Bearer fake-token-abc123"})
    assert time.monotonic() - started < 5
    assert r.status_code == 503
    body = r.json()
    assert body["error"]["code"] == "db_unavailable"
    assert set(body["error"]) == {"code", "message", "details"}
    assert "not-the-password" not in r.text
    assert "127.0.0.1" not in r.text


def test_db_failure_log_has_no_dsn_or_token() -> None:
    stream = io.StringIO()
    app = create_app(Settings(_env_file=None, app_env="ci", database_url=UNREACHABLE_DB))
    configure_logging("DEBUG", stream=stream)
    try:
        with TestClient(app, raise_server_exceptions=False) as c:
            c.get("/api/v1/health/ready", headers={"Authorization": "Bearer fake-token-abc123"})
    finally:
        configure_logging("INFO")
    raw = stream.getvalue()
    assert "not-the-password" not in raw
    assert "fake-token-abc123" not in raw
    events = [json.loads(line)["event"] for line in raw.splitlines()]
    assert "db_unavailable" in events


def test_liveness_does_not_touch_the_database() -> None:
    app = create_app(Settings(_env_file=None, app_env="ci", database_url=UNREACHABLE_DB))
    with TestClient(app) as c:
        assert c.get("/api/v1/health").status_code == 200


def test_ready_is_503_when_database_hangs(
    client: TestClient, log_stream: io.StringIO, monkeypatch: pytest.MonkeyPatch
) -> None:
    async def hang(_session: object) -> None:
        await asyncio.sleep(10)

    monkeypatch.setattr(repo, "ping", hang)
    monkeypatch.setattr(service, "READY_TIMEOUT_SECONDS", 0.2)
    started = time.monotonic()
    r = client.get("/api/v1/health/ready")
    assert time.monotonic() - started < 2
    assert r.status_code == 503
    assert r.json()["error"]["code"] == "db_unavailable"
    lines = [json.loads(line) for line in log_stream.getvalue().splitlines()]
    assert {"event": "db_unavailable", "error_type": "TimeoutError"}.items() <= next(
        line for line in lines if line["event"] == "db_unavailable"
    ).items()
