"""F016: the Campus365 client. respx mocks every call (no test reaches the real API); fixtures are synthetic
(content/fixtures/campus365/). Each endpoint: 200, 401, timeout, 5xx and an unknown shape; tokens are never logged."""

import io
import json
from collections.abc import AsyncIterator, Callable, Iterator
from pathlib import Path
from typing import Any

import httpx
import pytest
import respx
from pydantic import SecretStr

from app.clients.campus365 import (
    AccessToken,
    Campus365Client,
    Campus365Error,
    Campus365InvalidCredentials,
    Campus365RequestError,
    Campus365ShapeError,
    Campus365Unauthorized,
    Campus365Unavailable,
)
from app.clients.campus365 import client as client_module
from app.core.config import Settings
from app.core.logging import configure_logging
from app.importer.paths import content_dir

BASE = "https://c365.test"
FIXTURES = content_dir() / "fixtures" / "campus365"
SPEC = content_dir().parent / "packages" / "campus365-openapi" / "openapi.beta.json"
TOKEN = AccessToken(SecretStr("test-token"))
EMAIL = "test@example.com"
PASSWORD = SecretStr("test-password")


def fixture(name: str) -> Any:
    return json.loads((FIXTURES / name).read_text(encoding="utf-8"))


@pytest.fixture
async def c365() -> AsyncIterator[Campus365Client]:
    async with Campus365Client(BASE, timeout_seconds=1.0) as client:
        yield client


@pytest.fixture
def api() -> Iterator[respx.MockRouter]:
    with respx.mock(base_url=BASE, assert_all_called=False) as router:
        yield router


@pytest.fixture
def logs() -> Iterator[io.StringIO]:
    stream = io.StringIO()
    configure_logging("DEBUG", stream=stream)
    yield stream
    configure_logging("INFO")


# Each endpoint as (method, path, call): the 401 / timeout / 5xx / shape cases run for all of them.
Call = Callable[[Campus365Client], Any]
ENDPOINTS: list[tuple[str, str, str, Call]] = [
    ("login", "POST", "/api/v1/auth/login", lambda c: c.login(EMAIL, PASSWORD)),
    ("refresh", "POST", "/api/v1/auth/refresh", lambda c: c.refresh(TOKEN)),
    ("me", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN)),
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN)),
]
IDS = [e[0] for e in ENDPOINTS]


def test_every_path_the_client_calls_is_in_the_spec_snapshot() -> None:
    """Rule I1: never invent an endpoint."""
    spec = json.loads(SPEC.read_text(encoding="utf-8"))["paths"]
    used = {
        ("post", client_module.LOGIN),
        ("post", client_module.REFRESH),
        ("get", client_module.ME),
        ("post", client_module.LOGOUT),
        ("get", client_module.STUDY_ROOM_LEADERBOARD),
        ("get", client_module.HEALTH),
    }
    for method, path in used:
        assert method in spec.get(path, {}), f"{method.upper()} {path} is not in openapi.beta.json"


# --- 200 ----------------------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    "body",
    [
        fixture("login.assumed.json"),
        {"token": "test-token"},
        {"data": {"access_token": "test-token", "user": {"uid": "x"}}},
    ],
    ids=["access_token", "token", "data.access_token"],
)
async def test_login_finds_the_token_in_each_assumed_shape(
    c365: Campus365Client, api: respx.MockRouter, body: dict[str, Any]
) -> None:
    route = api.post("/api/v1/auth/login").respond(200, json=body)
    token = await c365.login(EMAIL, PASSWORD)
    assert token.value.get_secret_value() == "test-token"
    sent = route.calls.last.request
    assert json.loads(sent.content) == {"email": EMAIL, "password": "test-password"}  # UserLoginModel exactly
    assert "authorization" not in sent.headers


async def test_refresh_sends_the_bearer_token_and_returns_the_new_one(
    c365: Campus365Client, api: respx.MockRouter
) -> None:
    route = api.post("/api/v1/auth/refresh").respond(200, json={"access_token": "test-token-2"})
    fresh = await c365.refresh(TOKEN)
    assert fresh.value.get_secret_value() == "test-token-2"
    assert route.calls.last.request.headers["authorization"] == "Bearer test-token"


async def test_me_keeps_only_uid_and_username(c365: Campus365Client, api: respx.MockRouter) -> None:
    body = fixture("me.json") | {"a_new_field": {"nested": True}}  # unknown fields are ignored
    body["uid"] = body["uid"].upper()
    api.get("/api/v1/auth/me").respond(200, json=body)
    user = await c365.me(TOKEN)
    assert user.uid == "00000000-0000-4000-8000-000000000001"  # canonical lower-case UUID
    assert user.username == "test_student"
    assert set(vars(user)) == {"uid", "username"}  # no email, names, phone kept (Rule B2)


async def test_logout_succeeds_on_200_and_on_an_already_ended_session(
    c365: Campus365Client, api: respx.MockRouter
) -> None:
    route = api.post("/api/v1/auth/logout")
    route.side_effect = [httpx.Response(200, json={"message": "ok"}), httpx.Response(401)]
    await c365.logout(TOKEN)
    await c365.logout(TOKEN)
    assert route.call_count == 2
    assert route.calls.last.request.headers["authorization"] == "Bearer test-token"


@pytest.mark.parametrize(
    "body",
    [
        fixture("study_room_leaderboard.assumed.json"),
        {"entries": [{"rank": 1, "username": "student_two", "total_points": 120},
                     {"rank": 2, "display_name": "T", "username": "t", "total_points": 95}]},
    ],
    ids=["documented-response", "username-only"],
)  # fmt: skip
async def test_the_leaderboard_parses_the_documented_layout(
    c365: Campus365Client, api: respx.MockRouter, body: Any
) -> None:
    route = api.get("/api/v1/study-libraries/leaderboard").respond(200, json=body)
    board = await c365.study_room_leaderboard(TOKEN, timeframe="monthly", page=2, per_page=50)
    assert [(e.rank, e.points) for e in board.entries] == [(1, 120), (2, 95)]
    assert board.timeframe == "monthly"
    assert dict(route.calls.last.request.url.params) == {"timeframe": "monthly", "page": "2", "per_page": "50"}


async def test_the_leaderboard_keeps_the_current_user_and_total(c365: Campus365Client, api: respx.MockRouter) -> None:
    api.get("/api/v1/study-libraries/leaderboard").respond(200, json=fixture("study_room_leaderboard.assumed.json"))
    board = await c365.study_room_leaderboard(TOKEN)
    assert board.current_user is not None and (board.current_user.rank, board.current_user.is_current_user) == (2, True)
    assert board.total_participants == 2
    assert [e.display_name for e in board.entries] == ["Student Two", "Test Student"]


async def test_health(c365: Campus365Client, api: respx.MockRouter) -> None:
    route = api.get("/health")
    route.side_effect = [httpx.Response(200, json={"status": "ok"}), httpx.Response(503), httpx.ConnectError("x")]
    assert [await c365.health(), await c365.health(), await c365.health()] == [True, False, False]


# --- 401 ----------------------------------------------------------------------------------------------------------


@pytest.mark.parametrize(("name", "method", "path", "call"), ENDPOINTS, ids=IDS)
@pytest.mark.parametrize("status", [401, 403])
async def test_401_and_403(
    c365: Campus365Client, api: respx.MockRouter, name: str, method: str, path: str, call: Call, status: int
) -> None:
    route = api.route(method=method, path=path).respond(status, json={"detail": "Not authenticated"})
    expected = Campus365InvalidCredentials if name == "login" else Campus365Unauthorized
    with pytest.raises(expected):
        await call(c365)
    assert route.call_count == 1  # never retried, never refreshed server-side


@pytest.mark.parametrize(
    ("status", "expected"),
    [
        (400, Campus365InvalidCredentials),
        (422, Campus365InvalidCredentials),
        (404, Campus365RequestError),  # a wrong base URL must not tell students their password is wrong
        (405, Campus365RequestError),
        (408, Campus365Unavailable),
    ],
)
async def test_only_a_real_refusal_means_wrong_credentials(
    c365: Campus365Client, api: respx.MockRouter, status: int, expected: type[Campus365Error]
) -> None:
    route = api.post("/api/v1/auth/login").respond(status, json={"detail": "x"})
    with pytest.raises(expected):
        await c365.login(EMAIL, PASSWORD)
    assert route.call_count == 1


async def test_logout_treats_403_as_an_ended_session(c365: Campus365Client, api: respx.MockRouter) -> None:
    api.post("/api/v1/auth/logout").respond(403)
    await c365.logout(TOKEN)


@pytest.mark.parametrize("raw", ["t\u00e9st-token", "test token", "test-token\n", "\u0995-token", ""])
async def test_a_token_that_cannot_be_a_header_is_unauthorized_and_never_sent(
    c365: Campus365Client, api: respx.MockRouter, raw: str
) -> None:
    route = api.get("/api/v1/auth/me").respond(200, json=fixture("me.json"))
    with pytest.raises(Campus365Unauthorized, match="malformed token") as info:
        await c365.me(AccessToken(SecretStr(raw)))
    assert route.call_count == 0
    assert info.value.__context__ is None


@pytest.mark.parametrize(
    ("email", "password"),
    [("", "test-password"), ("x" * 41, "test-password"), (EMAIL, "short"), (EMAIL, "x" * 101)],
)
async def test_login_input_outside_the_spec_limits_is_never_sent(
    c365: Campus365Client, api: respx.MockRouter, email: str, password: str
) -> None:
    route = api.post("/api/v1/auth/login").respond(200, json={"access_token": "test-token"})
    with pytest.raises(Campus365InvalidCredentials):
        await c365.login(email, SecretStr(password))
    assert route.call_count == 0


# --- timeout and 5xx ----------------------------------------------------------------------------------------------


@pytest.mark.parametrize(("name", "method", "path", "call"), [*ENDPOINTS, ("logout", "POST", "/api/v1/auth/logout",
                         lambda c: c.logout(TOKEN))], ids=[*IDS, "logout"])  # fmt: skip
@pytest.mark.parametrize(
    ("outcome", "detail"),
    [
        (httpx.ReadTimeout("slow"), "timeout"),
        (httpx.ConnectError("refused"), "ConnectError"),
        (httpx.Response(500), "HTTP 500"),
        (httpx.Response(503), "HTTP 503"),
        (httpx.Response(429), "HTTP 429"),
    ],
    ids=["timeout", "network", "500", "503", "429"],
)
async def test_timeout_network_and_5xx_are_unavailable(
    c365: Campus365Client,
    api: respx.MockRouter,
    name: str,
    method: str,
    path: str,
    call: Call,
    outcome: Any,
    detail: str,
) -> None:
    route = api.route(method=method, path=path)
    route.side_effect = [outcome]
    with pytest.raises(Campus365Unavailable) as info:
        await call(c365)
    assert info.value.detail == detail and info.value.endpoint == name
    assert route.call_count == 1  # login is never retried automatically; nothing else is either


async def test_the_timeout_setting_is_used(api: respx.MockRouter) -> None:
    settings = Settings(_env_file=None, c365_api_base=BASE, c365_timeout_seconds=2.5)
    route = api.get("/api/v1/auth/me").respond(200, json=fixture("me.json"))
    async with Campus365Client.from_settings(settings) as c365:
        await c365.me(TOKEN)
    assert route.calls.last.request.extensions["timeout"] == {"connect": 2.5, "read": 2.5, "write": 2.5, "pool": 2.5}


def test_a_deployed_environment_needs_https() -> None:
    settings = Settings(
        _env_file=None,
        app_env="staging",
        database_url="postgresql+asyncpg://u:p@db/x",
        c365_api_base="http://c365.test",
    )
    with pytest.raises(ValueError, match="https"):
        Campus365Client.from_settings(settings)


# --- unknown shape ------------------------------------------------------------------------------------------------


SHAPES: list[tuple[str, str, str, Call, Any]] = [
    ("login", "POST", "/api/v1/auth/login", lambda c: c.login(EMAIL, PASSWORD), {"jwt": "test-token"}),
    ("login", "POST", "/api/v1/auth/login", lambda c: c.login(EMAIL, PASSWORD), {"access_token": ""}),
    ("login", "POST", "/api/v1/auth/login", lambda c: c.login(EMAIL, PASSWORD), ["test-token"]),
    ("refresh", "POST", "/api/v1/auth/refresh", lambda c: c.refresh(TOKEN), {"access_token": 123}),
    ("me", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN), {"username": "test_student"}),
    ("me", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN), {"uid": "not-a-uuid", "username": "test_student"}),
    ("me", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN), {"uid": "00000000-0000-4000-8000-000000000001"}),
    ("me", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN), [fixture("me.json")]),
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN),
     {"rows": []}),
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN),
     {"entries": [{"rank": True, "username": "a", "xp": 1}]}),
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN),
     [{"rank": 1, "username": "a", "xp": "12"}]),
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN),
     {"entries": [], "current_user_entry": "me"}),
    # F016 review: no guessed score names or layouts. A lifetime `xp` must never show as a weekly score (Q-04).
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN),
     {"entries": [{"rank": 1, "username": "a", "xp": 500, "weekly_xp": 30}]}),
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN),
     {"entries": [{"rank": 1, "username": "a", "points": 5}]}),
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN),
     [{"rank": 1, "username": "a", "total_points": 1}]),
    ("leaderboard", "GET", "/api/v1/study-libraries/leaderboard", lambda c: c.study_room_leaderboard(TOKEN),
     {"data": {"entries": [{"rank": 1, "username": "a", "total_points": 1}]}}),
]  # fmt: skip


@pytest.mark.parametrize(("name", "method", "path", "call", "body"), SHAPES)
async def test_an_unknown_shape_is_a_shape_error_without_the_payload(
    c365: Campus365Client, api: respx.MockRouter, name: str, method: str, path: str, call: Call, body: Any
) -> None:
    api.route(method=method, path=path).respond(200, json=body)
    with pytest.raises(Campus365ShapeError) as info:
        await call(c365)
    assert info.value.endpoint == name
    for secret in ("test-token", "test@example.com", "test_student"):
        assert secret not in str(info.value)


@pytest.mark.parametrize(("name", "method", "path", "call"), ENDPOINTS, ids=IDS)
async def test_a_non_json_body_is_a_shape_error(
    c365: Campus365Client, api: respx.MockRouter, name: str, method: str, path: str, call: Call
) -> None:
    api.route(method=method, path=path).respond(200, text="<html>maintenance</html>")
    with pytest.raises(Campus365ShapeError, match="not JSON"):
        await call(c365)


async def test_an_unknown_leaderboard_timeframe_is_a_request_error(
    c365: Campus365Client, api: respx.MockRouter
) -> None:
    api.get("/api/v1/study-libraries/leaderboard").respond(422, json={"detail": "bad timeframe"})
    with pytest.raises(Campus365RequestError) as info:
        await c365.study_room_leaderboard(TOKEN, timeframe="all")
    assert info.value.status_code == 422  # the app shows "Not available" for that timeframe (Q-04)


@pytest.mark.parametrize(("page", "per_page"), [(0, 20), (1, 0), (1, 101)])
async def test_leaderboard_paging_is_checked_before_sending(
    c365: Campus365Client, api: respx.MockRouter, page: int, per_page: int
) -> None:
    route = api.get("/api/v1/study-libraries/leaderboard").respond(200, json={"entries": []})
    with pytest.raises(ValueError, match="page"):
        await c365.study_room_leaderboard(TOKEN, page=page, per_page=per_page)
    assert route.call_count == 0


async def test_a_redirect_is_not_followed_with_the_token(c365: Campus365Client, api: respx.MockRouter) -> None:
    api.get("/api/v1/auth/me").respond(302, headers={"Location": "https://elsewhere.test/me"})
    with respx.mock(assert_all_called=False) as other:
        elsewhere = other.get("https://elsewhere.test/me").respond(200, json=fixture("me.json"))
        with pytest.raises(Campus365RequestError, match="HTTP 302"):
            await c365.me(TOKEN)
    assert elsewhere.call_count == 0


# --- no secrets in logs or errors -----------------------------------------------------------------------------------


async def test_tokens_credentials_and_bodies_are_never_logged(
    c365: Campus365Client, api: respx.MockRouter, logs: io.StringIO
) -> None:
    api.post("/api/v1/auth/login").respond(200, json={"access_token": "test-token-from-login"})
    api.get("/api/v1/auth/me").respond(200, json=fixture("me.json"))
    api.post("/api/v1/auth/refresh").respond(401)
    api.get("/api/v1/study-libraries/leaderboard").respond(200, json={"oops": "test-token"})
    api.post("/api/v1/auth/logout").side_effect = httpx.ReadTimeout("slow")

    await c365.login(EMAIL, PASSWORD)
    await c365.me(TOKEN)
    for call in (c365.refresh(TOKEN), c365.study_room_leaderboard(TOKEN), c365.logout(TOKEN)):
        with pytest.raises(Campus365Error):
            await call

    out = logs.getvalue()
    assert out.count('"c365_call"') == 5
    assert "HTTP Request" not in out  # httpx's own request line (with the URL query) stays quiet
    for secret in ("test-token", "test-password", EMAIL, "test_student", "Student", "Bearer"):
        assert secret not in out, secret
    events = [json.loads(line) for line in out.splitlines() if '"c365_call"' in line]
    assert {e["endpoint"] for e in events} == {"login", "me", "refresh", "leaderboard", "logout"}
    allowed = {"endpoint", "status", "outcome", "duration_ms", "event", "level", "timestamp", "logger", "request_id"}
    assert all(set(e) <= allowed for e in events), [sorted(set(e) - allowed) for e in events]


ERRORS: list[tuple[str, str, str, Call, Any]] = [
    ("timeout", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN), httpx.ReadTimeout("slow")),
    ("network", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN), httpx.ConnectError("refused")),
    ("login-refused", "POST", "/api/v1/auth/login", lambda c: c.login(EMAIL, PASSWORD), httpx.Response(401)),
    ("not-json", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN), httpx.Response(200, text="<html>")),
    ("bad-uid", "GET", "/api/v1/auth/me", lambda c: c.me(TOKEN),
     httpx.Response(200, json={"uid": "x", "username": "u"})),
]  # fmt: skip


@pytest.mark.parametrize(("case", "method", "path", "call", "outcome"), ERRORS, ids=[e[0] for e in ERRORS])
async def test_an_error_does_not_chain_to_the_request_or_the_body(
    c365: Campus365Client, api: respx.MockRouter, case: str, method: str, path: str, call: Call, outcome: Any
) -> None:
    """The httpx error's request carries `Authorization: Bearer …`; a crash reporter walking __context__ must not
    reach it (F016 review)."""
    api.route(method=method, path=path).side_effect = [outcome]
    with pytest.raises(Campus365Error) as info:
        await call(c365)
    assert info.value.__cause__ is None and info.value.__context__ is None


def test_a_token_never_prints() -> None:
    assert "test-token" not in repr(TOKEN) and "test-token" not in str(TOKEN)


def test_fixtures_are_synthetic() -> None:
    for path in Path(FIXTURES).glob("*.json"):
        text = path.read_text(encoding="utf-8")
        emails = {e for e in json.dumps(json.loads(text)).split('"') if "@" in e}
        assert emails <= {"test@example.com"}, path.name
