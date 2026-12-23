"""F017: `current_learner` validates the Campus365 bearer token through a cached `GET /auth/me` (sha256 key, TTL) and
upserts the learner; 401 `auth_required` / `token_invalid`, 503 `identity_unavailable`; `GET /api/v1/me`.

Campus365 is mocked with respx (no real call). The app runs in-process over ASGI with the per-test rolled-back
`db_session`, so learner rows never reach the dev database."""

import io
import json
from collections.abc import AsyncIterator, Iterator
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import select
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession

from app.clients.campus365 import Campus365Client
from app.core.config import Settings
from app.core.db import get_session
from app.core.logging import configure_logging
from app.main import create_app
from app.modules.auth import repo
from app.modules.auth.cache import Identity, IdentityCache, token_key
from app.modules.auth.service import AuthService, IdentityUnavailableError, TokenInvalidError
from app.modules.learners.models import Learner

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
UID = "00000000-0000-4000-8000-000000000001"
USER = {
    "uid": UID,
    "username": "test_student",
    "first_name": "Test",
    "last_name": "Student",
    "email": "test@example.com",
    "role": "student",
    "is_verified": True,
    "phone": "+8801000000000",
}
AUTH = {"Authorization": "Bearer test-token"}


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    application = create_app(Settings(_env_file=None, app_env="ci", c365_api_base=C365, c365_me_cache_seconds=60))

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    return application


@pytest.fixture
async def http(app: FastAPI) -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://course.test") as client:
        yield client
    await app.state.c365_client.aclose()


@pytest.fixture
def c365() -> Iterator[respx.MockRouter]:
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        yield router


@pytest.fixture
def logs() -> Iterator[io.StringIO]:
    stream = io.StringIO()
    configure_logging("DEBUG", stream=stream)
    yield stream
    configure_logging("INFO")


async def committed(session: AsyncSession) -> None:
    """Drop whatever the request left uncommitted (the test session runs in savepoint mode, so only committed work
    survives a rollback): a learner row seen afterwards was really committed (F017 review)."""
    await session.rollback()
    session.expunge_all()


def error(response: httpx.Response) -> dict[str, Any]:
    body = response.json()
    assert set(body) == {"error"} and set(body["error"]) == {"code", "message", "details"}
    return dict(body["error"])


# --- happy path ---------------------------------------------------------------------------------------------------


async def test_me_returns_the_learner_and_upserts_them(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession
) -> None:
    route = c365.get(ME).respond(200, json=USER)

    response = await http.get("/api/v1/me", headers=AUTH)

    assert response.status_code == 200, response.text
    assert response.json() == {"uid": UID, "username": "test_student"}  # nothing outside the schema
    assert route.calls.last.request.headers["authorization"] == "Bearer test-token"  # the same header, forwarded
    await committed(db_session)
    learner = await db_session.get(Learner, UID)
    assert learner is not None and learner.username == "test_student"


async def test_a_cached_token_is_not_checked_again(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    route = c365.get(ME).respond(200, json=USER)
    for _ in range(3):
        assert (await http.get("/api/v1/me", headers=AUTH)).status_code == 200
    assert route.call_count == 1


async def test_the_cache_is_keyed_by_the_token_hash_and_expires(
    app: FastAPI, http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    now = [0.0]
    app.state.identity_cache = IdentityCache(60, clock=lambda: now[0])
    route = c365.get(ME).respond(200, json=USER)

    await http.get("/api/v1/me", headers=AUTH)
    cache: IdentityCache = app.state.identity_cache
    assert cache.get(token_key("test-token")) is not None
    assert "test-token" not in repr(cache._entries)  # only the sha256 key is stored
    now[0] = 59.9
    await http.get("/api/v1/me", headers=AUTH)
    assert route.call_count == 1
    now[0] = 60.0
    await http.get("/api/v1/me", headers=AUTH)
    assert route.call_count == 2  # expired: checked with Campus365 again


async def test_a_ttl_of_zero_checks_every_request(
    app: FastAPI, http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    app.state.identity_cache = IdentityCache(0)
    route = c365.get(ME).respond(200, json=USER)
    await http.get("/api/v1/me", headers=AUTH)
    await http.get("/api/v1/me", headers=AUTH)
    assert route.call_count == 2


async def test_a_returning_learner_keeps_one_row_with_a_fresh_username(
    app: FastAPI, http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession
) -> None:
    app.state.identity_cache = IdentityCache(0)
    route = c365.get(ME)
    route.side_effect = [httpx.Response(200, json=USER), httpx.Response(200, json=USER | {"username": "renamed"})]
    await http.get("/api/v1/me", headers=AUTH)
    await http.get("/api/v1/me", headers=AUTH)
    await committed(db_session)
    rows = list(await db_session.scalars(select(Learner)))
    assert [(r.uid, r.username) for r in rows] == [(UID, "renamed")]


async def test_two_tokens_of_one_learner_are_two_checks_and_one_row(
    app: FastAPI, http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession
) -> None:
    route = c365.get(ME).respond(200, json=USER)
    await http.get("/api/v1/me", headers=AUTH)
    await http.get("/api/v1/me", headers={"Authorization": "Bearer test-token-phone-2"})
    await http.get("/api/v1/me", headers={"Authorization": "Bearer test-token-phone-2"})
    assert route.call_count == 2
    assert len(app.state.identity_cache) == 2
    await committed(db_session)
    assert len(list(await db_session.scalars(select(Learner)))) == 1


@pytest.mark.parametrize(
    "failure",
    [ConnectionRefusedError("refused"), OSError("dns"), TimeoutError(), DBAPIError("INSERT", {}, Exception("x"))],
    ids=["refused", "oserror", "timeout", "dbapi"],
)
async def test_a_db_failure_on_the_upsert_is_503_db_unavailable_and_not_cached(
    app: FastAPI, http: httpx.AsyncClient, c365: respx.MockRouter, monkeypatch: pytest.MonkeyPatch, failure: Exception
) -> None:
    async def broken(*_: Any) -> None:
        raise failure

    monkeypatch.setattr(repo, "upsert_learner", broken)
    route = c365.get(ME).respond(200, json=USER)
    for _ in range(2):
        response = await http.get("/api/v1/me", headers=AUTH)
        assert (response.status_code, error(response)["code"]) == (503, "db_unavailable")
    assert len(app.state.identity_cache) == 0
    assert route.call_count == 2  # not cached: the next request checks again


# --- 401 ----------------------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    "headers",
    [{}, {"Authorization": ""}, {"Authorization": "Bearer"}, {"Authorization": "Bearer   "},
     {"Authorization": "Basic dGVzdDp0ZXN0"}, {"Authorization": "test-token"}],
    ids=["missing", "empty", "no-token", "blank-token", "basic", "no-scheme"],
)  # fmt: skip
async def test_no_bearer_token_is_auth_required_without_calling_campus365(
    http: httpx.AsyncClient, c365: respx.MockRouter, headers: dict[str, str]
) -> None:
    route = c365.get(ME).respond(200, json=USER)
    response = await http.get("/api/v1/me", headers=headers)
    assert response.status_code == 401
    assert error(response)["code"] == "auth_required"
    assert response.headers["www-authenticate"] == "Bearer"
    assert route.call_count == 0


@pytest.mark.parametrize("status", [401, 403])
async def test_a_token_campus365_rejects_is_token_invalid_and_never_cached(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, status: int
) -> None:
    route = c365.get(ME).respond(status, json={"detail": "Not authenticated"})
    for _ in range(2):
        response = await http.get("/api/v1/me", headers=AUTH)
        assert response.status_code == 401
        assert error(response)["code"] == "token_invalid"
        assert response.headers["www-authenticate"] == 'Bearer error="invalid_token"'
    assert route.call_count == 2  # failures are not cached
    assert await db_session.get(Learner, UID) is None


async def test_a_token_that_cannot_be_a_header_is_token_invalid(
    http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    route = c365.get(ME).respond(200, json=USER)
    # sent as latin-1 bytes, as any client can (Starlette decodes headers as latin-1)
    response = await http.get("/api/v1/me", headers=[(b"authorization", "Bearer t\u00e9st-token".encode("latin-1"))])
    assert (response.status_code, error(response)["code"]) == (401, "token_invalid")
    assert route.call_count == 0


async def test_the_scheme_is_case_insensitive(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    c365.get(ME).respond(200, json=USER)
    assert (await http.get("/api/v1/me", headers={"Authorization": "bearer test-token"})).status_code == 200


# --- 503 ----------------------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    "outcome",
    [
        httpx.ReadTimeout("slow"),
        httpx.ConnectError("refused"),
        httpx.Response(500),
        httpx.Response(503),
        httpx.Response(429),
        httpx.Response(404),  # an unexpected status: can't confirm, so never trust
        httpx.Response(200, json={"username": "no uid"}),  # an unknown shape
        httpx.Response(200, text="<html>maintenance</html>"),
    ],
    ids=["timeout", "network", "500", "503", "429", "404", "shape", "not-json"],
)
async def test_campus365_unable_to_confirm_is_503_identity_unavailable(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, outcome: Any
) -> None:
    route = c365.get(ME)
    route.side_effect = [outcome, outcome]
    for _ in range(2):
        response = await http.get("/api/v1/me", headers=AUTH)
        assert response.status_code == 503
        assert error(response)["code"] == "identity_unavailable"
        assert response.headers["retry-after"] == "5"
    assert route.call_count == 2  # not cached: the next request asks again
    assert await db_session.get(Learner, UID) is None


async def test_health_needs_no_token(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    route = c365.get(ME).respond(401)
    assert (await http.get("/api/v1/health")).status_code == 200
    assert route.call_count == 0


# --- privacy ------------------------------------------------------------------------------------------------------


async def test_logs_hold_only_a_uid_hash(http: httpx.AsyncClient, c365: respx.MockRouter, logs: io.StringIO) -> None:
    route = c365.get(ME)
    route.side_effect = [httpx.Response(200, json=USER), httpx.Response(401), httpx.ReadTimeout("slow")]
    await http.get("/api/v1/me", headers=AUTH)
    await http.get("/api/v1/me", headers={"Authorization": "Bearer test-token-2"})
    await http.get("/api/v1/me", headers={"Authorization": "Bearer test-token-3"})

    out = logs.getvalue()
    for secret in ("test-token", "test@example.com", "test_student", "Student", UID, "+8801000000000"):
        assert secret not in out, secret
    verified = [json.loads(line) for line in out.splitlines() if '"learner_verified"' in line]
    assert len(verified) == 1 and len(verified[0]["uid_hash"]) == 16


def test_the_cache_stays_bounded() -> None:
    cache = IdentityCache(60, max_entries=3, clock=lambda: 0.0)
    for i in range(5):
        cache.put(f"k{i}", Identity(uid=str(i), username=None))
    assert len(cache) == 3
    assert cache.get("k0") is None and cache.get("k4") is not None


@pytest.mark.parametrize(
    ("outcome", "expected"),
    [(httpx.Response(401), TokenInvalidError), (httpx.ReadTimeout("slow"), IdentityUnavailableError)],
)
async def test_auth_errors_do_not_chain_to_the_client_error(
    c365: respx.MockRouter, db_session: AsyncSession, outcome: Any, expected: type[Exception]
) -> None:
    c365.get(ME).side_effect = [outcome]
    async with Campus365Client(C365, timeout_seconds=1.0) as client:
        service = AuthService(client, IdentityCache(60), db_session)
        with pytest.raises(expected) as info:
            await service.authenticate("Bearer test-token")
    assert info.value.__cause__ is None and info.value.__context__ is None


async def test_pending_writes_in_the_session_are_refused_not_committed(
    c365: respx.MockRouter, db_session: AsyncSession
) -> None:
    """current_learner commits the request session, so it must run before anything writes (F017 review)."""
    c365.get(ME).respond(200, json=USER)
    db_session.add(Learner(uid="00000000-0000-4000-8000-000000000009", username="someone_else"))
    async with Campus365Client(C365, timeout_seconds=1.0) as client:
        service = AuthService(client, IdentityCache(60), db_session)
        with pytest.raises(RuntimeError, match="must resolve before anything"):
            await service.authenticate("Bearer test-token")
    await committed(db_session)
    assert await db_session.get(Learner, "00000000-0000-4000-8000-000000000009") is None


def test_the_contract_marks_me_as_bearer_protected(app: FastAPI) -> None:
    spec = app.openapi()
    assert spec["components"]["securitySchemes"]["HTTPBearer"]["scheme"] == "bearer"
    assert spec["paths"]["/api/v1/me"]["get"]["security"] == [{"HTTPBearer": []}]
    assert "security" not in spec["paths"]["/api/v1/health"]["get"]
