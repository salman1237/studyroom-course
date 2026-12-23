"""F002: course-service skeleton. Health route, error envelope, no PII in logs."""

import io
import json
import logging
import logging.config
from typing import Any

import pytest
import structlog
import uvicorn.config
from fastapi import APIRouter, FastAPI, Query
from fastapi.testclient import TestClient
from pydantic import BaseModel, ValidationError

from app.core.config import Settings
from app.core.errors import AppError
from app.main import create_app


def log_lines(stream: io.StringIO) -> list[dict[str, Any]]:
    return [json.loads(line) for line in stream.getvalue().splitlines() if line.strip()]


def assert_envelope(body: Any, code: str) -> None:
    assert set(body) == {"error"}
    assert set(body["error"]) == {"code", "message", "details"}
    assert body["error"]["code"] == code
    assert isinstance(body["error"]["message"], str)
    assert body["error"]["message"]
    assert isinstance(body["error"]["details"], dict)


def test_health_returns_ok(client: TestClient) -> None:
    r = client.get("/api/v1/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_unknown_route_uses_error_envelope(client: TestClient) -> None:
    r = client.get("/api/v1/nope")
    assert r.status_code == 404
    assert_envelope(r.json(), "not_found")


def test_wrong_method_uses_error_envelope(client: TestClient) -> None:
    r = client.post("/api/v1/health")
    assert r.status_code == 405
    assert_envelope(r.json(), "method_not_allowed")


class Shape(BaseModel):
    n: int


class Scores(BaseModel):
    scores: dict[str, int]


class TeapotError(AppError):
    status_code = 418
    code = "teapot"


@pytest.fixture
def app_with_probe_routes(app: FastAPI) -> FastAPI:
    router = APIRouter()

    @router.get("/probe/app-error")
    async def app_error() -> None:
        raise TeapotError("Short and stout.", details={"spout": True})

    @router.get("/probe/crash")
    async def crash() -> None:
        raise RuntimeError("secret internal detail")

    @router.get("/probe/bad-shape")
    async def bad_shape() -> None:
        Shape.model_validate({"n": "leak.learner@example.com"})

    @router.get("/probe/keyed")
    async def keyed() -> None:
        Scores.model_validate({"scores": {"keyed.learner@example.com": "x", "01711111111": "y", "ok_key": "z"}})

    @router.get("/probe/validate")
    async def validate(n: int = Query()) -> dict[str, int]:
        return {"n": n}

    app.include_router(router, prefix="/api/v1")
    return app


def test_app_error_maps_to_envelope(app_with_probe_routes: FastAPI) -> None:
    with TestClient(app_with_probe_routes) as c:
        r = c.get("/api/v1/probe/app-error")
    assert r.status_code == 418
    assert_envelope(r.json(), "teapot")
    assert r.json()["error"]["message"] == "Short and stout."
    assert r.json()["error"]["details"] == {"spout": True}


def test_validation_error_maps_to_envelope_without_echoing_input(app_with_probe_routes: FastAPI) -> None:
    with TestClient(app_with_probe_routes) as c:
        r = c.get("/api/v1/probe/validate", params={"n": "private-value"})
    assert r.status_code == 422
    body = r.json()
    assert_envelope(body, "validation_error")
    errors = body["error"]["details"]["errors"]
    assert errors[0]["loc"] == ["query", "n"]
    assert "private-value" not in r.text


def test_unhandled_error_is_500_envelope_without_internals(
    app_with_probe_routes: FastAPI, log_stream: io.StringIO
) -> None:
    with TestClient(app_with_probe_routes, raise_server_exceptions=False) as c:
        r = c.get("/api/v1/probe/crash")
    assert r.status_code == 500
    assert_envelope(r.json(), "internal_error")
    assert "secret internal detail" not in r.text
    assert "secret internal detail" not in log_stream.getvalue()
    (line,) = [entry for entry in log_lines(log_stream) if entry["event"] == "unhandled_error"]
    assert line["path"] == "/api/v1/probe/crash"
    assert line["error_type"] == "RuntimeError"
    assert line["exception"][0]["type"] == "builtins.RuntimeError"
    assert line["exception"][0]["frames"]


def test_validation_error_inside_handler_does_not_log_input(
    app_with_probe_routes: FastAPI, log_stream: io.StringIO
) -> None:
    with TestClient(app_with_probe_routes, raise_server_exceptions=False) as c:
        r = c.get("/api/v1/probe/bad-shape")
    assert r.status_code == 500
    assert_envelope(r.json(), "internal_error")
    assert "leak.learner@example.com" not in log_stream.getvalue()
    (line,) = [entry for entry in log_lines(log_stream) if entry["event"] == "unhandled_error"]
    assert line["exception"][0]["errors"] == [{"loc": ["n"], "type": "int_parsing"}]


def test_validation_loc_parts_from_input_keys_are_masked(
    app_with_probe_routes: FastAPI, log_stream: io.StringIO
) -> None:
    logging.config.dictConfig(uvicorn.config.LOGGING_CONFIG)
    with TestClient(app_with_probe_routes, raise_server_exceptions=False) as c:
        assert c.get("/api/v1/probe/keyed").status_code == 500
        try:
            Scores.model_validate({"scores": {"keyed.learner@example.com": "x"}})
        except ValidationError as exc:
            logging.getLogger("uvicorn.error").error("Exception in ASGI application", exc_info=exc)
    raw = log_stream.getvalue()
    assert "keyed.learner@example.com" not in raw
    assert "01711111111" not in raw
    (line,) = [entry for entry in log_lines(log_stream) if entry["event"] == "unhandled_error"]
    locs = sorted(tuple(e["loc"]) for e in line["exception"][0]["errors"])
    assert locs == [("scores", "*"), ("scores", "*"), ("scores", "ok_key")]


def test_uvicorn_error_log_goes_through_redaction(log_stream: io.StringIO) -> None:
    try:
        Shape.model_validate({"n": "leak.learner@example.com"})
    except ValidationError as exc:
        logging.getLogger("uvicorn.error").error("Exception in ASGI application", exc_info=exc)
    logging.getLogger("uvicorn.error").warning("client test.learner@example.com sent Bearer fake-token-abc123")
    raw = log_stream.getvalue()
    assert "leak.learner@example.com" not in raw
    assert "test.learner@example.com" not in raw
    assert "fake-token-abc123" not in raw
    lines = log_lines(log_stream)
    (crash,) = [entry for entry in lines if entry["event"] == "Exception in ASGI application"]
    assert crash["logger"] == "uvicorn.error"
    assert crash["level"] == "error"
    assert crash["exception"][0]["type"] == "pydantic_core._pydantic_core.ValidationError"


def test_startup_reapplies_logging_after_uvicorn_reconfigures(app: FastAPI, log_stream: io.StringIO) -> None:
    logging.config.dictConfig(uvicorn.config.LOGGING_CONFIG)
    with TestClient(app):
        logging.getLogger("uvicorn.error").error("client test.learner@example.com")
    raw = log_stream.getvalue()
    assert "test.learner@example.com" not in raw
    assert json.loads(raw.splitlines()[-1])["logger"] == "uvicorn.error"


def test_httpx_info_lines_are_dropped(log_stream: io.StringIO) -> None:
    logging.getLogger("httpx").info("HTTP Request: GET https://example.test/x?q=1")
    logging.getLogger("httpx").warning("retrying")
    assert [entry["event"] for entry in log_lines(log_stream)] == ["retrying"]


def test_uvicorn_access_log_is_off(log_stream: io.StringIO) -> None:
    logging.getLogger("uvicorn.access").info('127.0.0.1:5000 - "GET /api/v1/x?email=test@example.com HTTP/1.1" 200')
    assert log_stream.getvalue() == ""


def test_request_log_has_no_token_or_query(client: TestClient, log_stream: io.StringIO) -> None:
    client.get(
        "/api/v1/health",
        params={"email": "test.learner@example.com"},
        headers={"Authorization": "Bearer fake-token-abc123"},
    )
    lines = log_lines(log_stream)
    req = [line for line in lines if line["event"] == "http_request"]
    assert len(req) == 1
    assert req[0]["method"] == "GET"
    assert req[0]["path"] == "/api/v1/health"
    assert req[0]["status"] == 200
    assert isinstance(req[0]["duration_ms"], float)
    raw = log_stream.getvalue()
    assert "fake-token-abc123" not in raw
    assert "test.learner@example.com" not in raw


def test_unmatched_path_is_not_logged_verbatim(client: TestClient, log_stream: io.StringIO) -> None:
    client.get("/api/v1/learner/test.learner@example.com")
    raw = log_stream.getvalue()
    assert "test.learner@example.com" not in raw
    req = [line for line in log_lines(log_stream) if line["event"] == "http_request"]
    assert req[0]["status"] == 404


def test_event_text_is_scrubbed(log_stream: io.StringIO) -> None:
    structlog.get_logger().warning("lookup failed for test.learner@example.com with Bearer fake-token-abc123")
    raw = log_stream.getvalue()
    assert "test.learner@example.com" not in raw
    assert "fake-token-abc123" not in raw


def test_logger_redacts_pii_fields(log_stream: io.StringIO) -> None:
    log = structlog.get_logger()
    log.info(
        "probe",
        uid="u-123",
        token="fake-token-abc123",
        access_token="fake-access",
        Authorization="Bearer fake",
        email="test.learner@example.com",
        phone="+8801000000000",
        password="hunter2",
        name="Test Learner",
        username="testlearner",
        answers={"q1": "B"},
        nested={"refresh_token": "fake-refresh", "attempt_id": "a-1"},
        first_name="Testfirst",
        mobile="01700000000",
        answer="C",
        api_key="fake-key",
        client_ip="203.0.113.7",
        note="contact leak2@example.com",
    )
    (line,) = [entry for entry in log_lines(log_stream) if entry["event"] == "probe"]
    assert line["uid"] == "u-123"
    assert line["nested"]["attempt_id"] == "a-1"
    raw = log_stream.getvalue()
    for secret in (
        "fake-token-abc123",
        "fake-access",
        "Bearer fake",
        "test.learner@example.com",
        "+8801000000000",
        "hunter2",
        "Test Learner",
        "testlearner",
        "fake-refresh",
        '"B"',
        "Testfirst",
        "01700000000",
        '"C"',
        "fake-key",
        "203.0.113.7",
        "leak2@example.com",
    ):
        assert secret not in raw, secret


def test_settings_defaults_and_env_override(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("C365_ME_CACHE_SECONDS", "30")
    monkeypatch.setenv("CORS_ORIGINS", "https://a.example, https://b.example")
    s = Settings(_env_file=None)
    assert s.c365_me_cache_seconds == 30
    assert s.cors_origin_list == ["https://a.example", "https://b.example"]


@pytest.mark.parametrize("env", ["staging", "production"])
def test_deployed_env_refuses_local_database_url(env: str, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("APP_ENV", env)
    monkeypatch.delenv("DATABASE_URL", raising=False)
    with pytest.raises(ValueError, match="DATABASE_URL"):
        Settings(_env_file=None)
    monkeypatch.setenv("DATABASE_URL", "postgresql+asyncpg://db.internal:5432/course")
    assert Settings(_env_file=None).app_env == env


def test_settings_reject_unknown_app_env(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("APP_ENV", "prod")
    with pytest.raises(ValueError):
        Settings(_env_file=None)


def test_openapi_docs_hidden_in_production() -> None:
    app = create_app(
        Settings(_env_file=None, app_env="production", database_url="postgresql+asyncpg://db.internal:5432/course")
    )
    with TestClient(app) as c:
        assert c.get("/docs").status_code == 404
        assert c.get("/api/v1/health").status_code == 200


def test_request_log_uses_route_template_not_path_values(app: FastAPI, log_stream: io.StringIO) -> None:
    router = APIRouter(prefix="/probe")

    @router.get("/sets/{note_code}")
    async def probe(note_code: str) -> dict[str, str]:
        return {"note_code": note_code}

    app.include_router(router, prefix="/api/v1")
    with TestClient(app) as c:
        assert c.get("/api/v1/probe/sets/DU_A_2025-26").status_code == 200
    req = [line for line in log_lines(log_stream) if line["event"] == "http_request"]
    assert req[0]["path"] == "/api/v1/probe/sets/{note_code}"
