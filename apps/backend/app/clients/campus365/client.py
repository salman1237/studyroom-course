"""Campus365 API client for course-service (httpx, async). Phase D: read-only calls only (Rule I3).

Endpoints (all in packages/campus365-openapi/openapi.beta.json, Rule I1):
    POST /api/v1/auth/login            UserLoginModel -> any        (token field: Q-01a)
    POST /api/v1/auth/refresh          Bearer -> any                (same token lookup)
    GET  /api/v1/auth/me               Bearer -> CurrentUserModel   (we keep uid + username only, Rule B2)
    POST /api/v1/auth/logout           Bearer -> any
    GET  /api/v1/study-libraries/leaderboard  Bearer, timeframe/page/per_page -> any  (shape: Q-04)
    GET  /health                       -> any

Errors are typed (errors.py) and never carry a token or a body, nor chain to an exception that does. Timeout,
network error, 408, 429 and 5xx raise `Campus365Unavailable`; 401/403 (or a token that can't be sent as a header)
raise `Campus365Unauthorized`; a login refusal (400/401/403/422) raises `Campus365InvalidCredentials` and is never
retried.

course-service never refreshes a token on its own: the token belongs to the app, which sent it per request, and a
server-side refresh (a "sliding session", per the spec) would mint a token the app never receives and might end the
app's own. The app does refresh-once-then-sign-out (Rule I4, Campus365_Integration §5); `refresh()` exists for that
flow and for tests.

Responses the spec types `any` are parsed defensively (Rule I2): known field names only, unknown fields ignored, a
missing required field raises `Campus365ShapeError`. Accepted names: the Q-01a default token lookup, and for the
leaderboard only the documented `LeaderboardResponse`/`LeaderboardEntry` names (Q-04), until a human confirms the
real shapes in Campus365_Integration §6.

Logging: one `c365_call` event per request with the endpoint name, status and duration: never the URL query, the
token or the body.
"""

import time
import uuid
from types import TracebackType
from typing import Any, Self, TypeGuard

import httpx
import structlog
from pydantic import SecretStr

from app.clients.campus365.errors import (
    Campus365InvalidCredentials,
    Campus365RequestError,
    Campus365ShapeError,
    Campus365Unauthorized,
    Campus365Unavailable,
)
from app.clients.campus365.models import AccessToken, Campus365User, Leaderboard, LeaderboardEntry
from app.core.config import Settings

log = structlog.get_logger()

LOGIN = "/api/v1/auth/login"
REFRESH = "/api/v1/auth/refresh"
ME = "/api/v1/auth/me"
LOGOUT = "/api/v1/auth/logout"
STUDY_ROOM_LEADERBOARD = "/api/v1/study-libraries/leaderboard"
HEALTH = "/health"

# UserLoginModel limits (spec): checked before sending, so a bad input never reaches Campus365.
EMAIL_MAX = 40
PASSWORD_MIN, PASSWORD_MAX = 6, 100
PER_PAGE_MAX = 100
LOGIN_REFUSED = frozenset({400, 401, 403, 422})
_NOT_JSON = object()


def _header_safe(token: str) -> bool:
    return bool(token) and token.isascii() and token.isprintable() and " " not in token


def _is_int(value: object) -> TypeGuard[int]:
    return isinstance(value, int) and not isinstance(value, bool)


def _nonempty_str(value: object) -> str | None:
    return value if isinstance(value, str) and value.strip() else None


def _find_token(endpoint: str, body: object) -> AccessToken:
    """Q-01a default: `access_token`, then `token`, then `data.access_token`."""
    candidates: list[object] = []
    if isinstance(body, dict):
        candidates += [body.get("access_token"), body.get("token")]
        data = body.get("data")
        if isinstance(data, dict):
            candidates.append(data.get("access_token"))
    for candidate in candidates:
        token = _nonempty_str(candidate)
        if token is not None:
            return AccessToken(SecretStr(token))
    raise Campus365ShapeError(
        endpoint, "no access token in the response (looked for access_token, token, data.access_token)"
    )


def _user(body: object) -> Campus365User:
    if not isinstance(body, dict):
        raise Campus365ShapeError("me", "the response is not an object")
    raw_uid, username = body.get("uid"), _nonempty_str(body.get("username"))
    try:
        uid = str(uuid.UUID(raw_uid)) if isinstance(raw_uid, str) else None
    except ValueError:
        uid = None
    if uid is None:
        raise Campus365ShapeError("me", "uid is missing or not a UUID")
    if username is None:
        raise Campus365ShapeError("me", "username is missing")
    return Campus365User(uid=uid, username=username)


def _entry(raw: object) -> LeaderboardEntry:
    """Only the documented `LeaderboardEntry` names (the global leaderboard's schema): `rank`, `display_name` (or
    `username`, also in that schema) and `total_points`. No other score field is guessed (Q-04): a lifetime score
    shown as a weekly one would mislead every student, so anything else is a shape error ("Not available")."""
    if not isinstance(raw, dict):
        raise Campus365ShapeError("leaderboard", "an entry is not an object")
    rank, points = raw.get("rank"), raw.get("total_points")
    name = _nonempty_str(raw.get("display_name")) or _nonempty_str(raw.get("username"))
    if not _is_int(rank) or not _is_int(points) or name is None:
        raise Campus365ShapeError("leaderboard", "an entry lacks rank, display_name/username or total_points")
    current = raw.get("is_current_user")
    return LeaderboardEntry(rank=rank, display_name=name, points=points, is_current_user=current is True)


def _leaderboard(timeframe: str, body: object) -> Leaderboard:
    """The documented `LeaderboardResponse` layout: an object with `entries`; `current_user_entry` and
    `total_participants` optional. Any other layout is a shape error until Q-04 is answered."""
    if not isinstance(body, dict) or not isinstance(body.get("entries"), list):
        raise Campus365ShapeError("leaderboard", "no list of entries in the response")
    current = body.get("current_user_entry")
    total = body.get("total_participants")
    return Leaderboard(
        timeframe=timeframe,
        entries=[_entry(e) for e in body["entries"]],
        current_user=_entry(current) if current is not None else None,
        total_participants=total if _is_int(total) else None,
    )


class Campus365Client:
    def __init__(
        self, base_url: str, *, timeout_seconds: float, transport: httpx.AsyncBaseTransport | None = None
    ) -> None:
        self._client = httpx.AsyncClient(
            base_url=base_url.rstrip("/"),
            timeout=timeout_seconds,
            transport=transport,
            headers={"Accept": "application/json"},
            follow_redirects=False,  # a redirect could carry the Authorization header to another host
        )

    @classmethod
    def from_settings(cls, settings: Settings, *, transport: httpx.AsyncBaseTransport | None = None) -> Self:
        if settings.app_env in ("staging", "production") and not settings.c365_api_base.startswith("https://"):
            raise ValueError("C365_API_BASE must use https outside local dev (Rule B5)")
        return cls(settings.c365_api_base, timeout_seconds=settings.c365_timeout_seconds, transport=transport)

    async def __aenter__(self) -> Self:
        return self

    async def __aexit__(
        self, exc_type: type[BaseException] | None, exc: BaseException | None, tb: TracebackType | None
    ) -> None:
        await self.aclose()

    async def aclose(self) -> None:
        await self._client.aclose()

    # --- transport -------------------------------------------------------------------------------------------------

    async def _send(
        self,
        method: str,
        path: str,
        endpoint: str,
        *,
        token: AccessToken | None = None,
        json: dict[str, Any] | None = None,
        params: dict[str, Any] | None = None,
    ) -> httpx.Response:
        if token is not None and not _header_safe(token.value.get_secret_value()):
            # httpx would raise a bare UnicodeEncodeError holding the whole header; a client can send any latin-1
            raise Campus365Unauthorized(endpoint, "malformed token")
        headers = {"Authorization": token.bearer()} if token is not None else {}
        started = time.monotonic()
        failure: str | None = None
        try:
            response = await self._client.request(method, path, headers=headers, json=json, params=params)
        except httpx.TimeoutException:
            failure = "timeout"
        except httpx.HTTPError as exc:
            failure = type(exc).__name__
        if failure is not None:
            # Raised outside the except block: no __context__ chain to the httpx error, whose request holds the
            # Authorization header (Rule B2 also covers crash reporters that walk __context__).
            log.warning("c365_call", endpoint=endpoint, outcome=failure, duration_ms=_ms(started))
            raise Campus365Unavailable(endpoint, failure)
        log.info("c365_call", endpoint=endpoint, status=response.status_code, duration_ms=_ms(started))
        status = response.status_code
        if status >= 500 or status in (408, 429):
            raise Campus365Unavailable(endpoint, f"HTTP {status}")
        if status in (401, 403):
            raise Campus365Unauthorized(endpoint, f"HTTP {status}")
        if not response.is_success:
            raise Campus365RequestError(endpoint, status)
        return response

    @staticmethod
    def _json(endpoint: str, response: httpx.Response) -> object:
        try:
            body: object = response.json()
        except ValueError:  # JSONDecodeError and bad encodings
            body = _NOT_JSON
        if body is _NOT_JSON:
            raise Campus365ShapeError(endpoint, "the response is not JSON")  # no chain to the body
        return body

    # --- endpoints -------------------------------------------------------------------------------------------------

    async def login(self, email: str, password: SecretStr) -> AccessToken:
        """Sign in; never retried. 400/401/403/422 raise Campus365InvalidCredentials ("Email or password is
        incorrect"); 408/429/5xx/timeout raise Campus365Unavailable; any other 4xx (e.g. 404 from a wrong base URL)
        stays Campus365RequestError, so an outage or a config error never tells students their password is wrong."""
        secret = password.get_secret_value()
        if not email or len(email) > EMAIL_MAX or not PASSWORD_MIN <= len(secret) <= PASSWORD_MAX:
            raise Campus365InvalidCredentials("login", "email or password outside the accepted length")
        refused: str | None = None
        try:
            response = await self._send("POST", LOGIN, "login", json={"email": email, "password": secret})
        except Campus365Unauthorized as exc:
            refused = exc.detail
        except Campus365RequestError as exc:
            if exc.status_code not in LOGIN_REFUSED:
                raise
            refused = exc.detail
        if refused is not None:
            raise Campus365InvalidCredentials("login", refused)
        return _find_token("login", self._json("login", response))

    async def refresh(self, token: AccessToken) -> AccessToken:
        """Exchange a still-valid token for a fresh one. An expired token raises Campus365Unauthorized."""
        response = await self._send("POST", REFRESH, "refresh", token=token)
        return _find_token("refresh", self._json("refresh", response))

    async def me(self, token: AccessToken) -> Campus365User:
        response = await self._send("GET", ME, "me", token=token)
        return _user(self._json("me", response))

    async def logout(self, token: AccessToken) -> None:
        """Sign out. A 401/403 means the session has already ended, which is the goal, so it is not an error."""
        try:
            await self._send("POST", LOGOUT, "logout", token=token)
        except Campus365Unauthorized:
            return

    async def study_room_leaderboard(
        self, token: AccessToken, *, timeframe: str = "weekly", page: int = 1, per_page: int = 20
    ) -> Leaderboard:
        """A 4xx for an unknown timeframe raises Campus365RequestError: the app shows "Not available" (Q-04)."""
        if page < 1:
            raise ValueError("page must be >= 1")
        if not 1 <= per_page <= PER_PAGE_MAX:
            raise ValueError(f"per_page must be 1..{PER_PAGE_MAX} (the documented global leaderboard limit)")
        params = {"timeframe": timeframe, "page": page, "per_page": per_page}
        response = await self._send("GET", STUDY_ROOM_LEADERBOARD, "leaderboard", token=token, params=params)
        return _leaderboard(timeframe, self._json("leaderboard", response))

    async def health(self) -> bool:
        """True when Campus365 answers 2xx: tells "Campus365 down" apart from "no internet" (§2)."""
        try:
            await self._send("GET", HEALTH, "health")
        except (Campus365Unavailable, Campus365RequestError, Campus365Unauthorized):
            return False
        return True


def _ms(started: float) -> int:
    return round((time.monotonic() - started) * 1000)
