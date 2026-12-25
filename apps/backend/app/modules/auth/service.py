"""Who is calling: the Campus365 bearer token, checked through `GET /auth/me` (Rule B4, Campus365_Integration §3).

1. No `Authorization: Bearer <token>` (or an empty token) → 401 `auth_required`.
2. `sha256(token)` in the identity cache → that learner.
3. Otherwise ask Campus365:
   - 200 → upsert `learner(uid, username)`, cache it, continue;
   - 401/403 (or a token that can't be a header) → 401 `token_invalid`, not cached;
   - timeout, network error, 5xx, an unexpected status or response shape → 503 `identity_unavailable` with
     `Retry-After`. Never "trust the token" when Campus365 can't confirm it.
Logs carry `uid_hash` only: never the token, the `/auth/me` body or the username (Rule B2).

The upsert is committed on the request's session, so `current_learner` must resolve before anything in the request
writes: a session with pending changes is refused (a programming error), so it can never commit someone else's work
early. A failed upsert (any DB or connection error) is 503 `db_unavailable` and nothing is cached.
"""

import contextlib
import hashlib
from dataclasses import dataclass
from types import MappingProxyType

import structlog
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession

from app.clients.campus365 import (
    AccessToken,
    Campus365Client,
    Campus365Error,
    Campus365ShapeError,
    Campus365Unauthorized,
)
from app.core.errors import AppError, DatabaseUnavailableError
from app.modules.auth import repo
from app.modules.auth.cache import Identity, IdentityCache, token_key

log = structlog.get_logger()

RETRY_AFTER_SECONDS = 5


class AuthRequiredError(AppError):
    status_code = 401
    code = "auth_required"
    headers = MappingProxyType({"WWW-Authenticate": "Bearer"})


class TokenInvalidError(AppError):
    status_code = 401
    code = "token_invalid"
    headers = MappingProxyType({"WWW-Authenticate": 'Bearer error="invalid_token"'})


class IdentityUnavailableError(AppError):
    status_code = 503
    code = "identity_unavailable"
    headers = MappingProxyType({"Retry-After": str(RETRY_AFTER_SECONDS)})


@dataclass(frozen=True)
class CurrentLearner:
    uid: str
    username: str | None


def uid_hash(uid: str) -> str:
    return hashlib.sha256(uid.encode("utf-8")).hexdigest()[:16]


def bearer_token(authorization: str | None) -> str:
    """The token from `Authorization: Bearer <token>`. Anything else is `auth_required`."""
    scheme, _, token = (authorization or "").strip().partition(" ")
    token = token.strip()
    if scheme.lower() != "bearer" or not token:
        raise AuthRequiredError("Sign in with your Campus365 account.")
    return token


class AuthService:
    def __init__(self, client: Campus365Client, cache: IdentityCache, session: AsyncSession) -> None:
        self._client = client
        self._cache = cache
        self._session = session

    async def authenticate(self, authorization: str | None, *, use_cache: bool = True) -> CurrentLearner:
        """[use_cache] False asks Campus365 every time (the admin panel, F065/D-065): the identity cache lives in each
        worker process, so a sign-out that evicts it in one worker would leave the token cached in the others."""
        token = bearer_token(authorization)
        key = token_key(token)
        cached = self._cache.get(key) if use_cache else None
        if cached is not None:
            return CurrentLearner(uid=cached.uid, username=cached.username)

        failure: AppError | None = None
        try:
            user = await self._client.me(AccessToken.of(token))
        except Campus365Unauthorized:
            log.info("c365_rejected_credentials")
            failure = TokenInvalidError("Your session has ended. Please sign in again.")
        except Campus365ShapeError as exc:
            log.warning("c365_shape_error", endpoint=exc.endpoint)
            failure = IdentityUnavailableError("We can't check your sign-in right now. Please try again.")
        except Campus365Error as exc:
            log.warning("identity_unavailable", endpoint=exc.endpoint, detail=exc.detail)
            failure = IdentityUnavailableError("We can't check your sign-in right now. Please try again.")
        if failure is not None:
            raise failure  # raised outside the except block: no chain to the client error

        if self._session.new or self._session.dirty or self._session.deleted:
            raise RuntimeError("current_learner must resolve before anything in the request writes to the session")
        stored = True
        try:
            await repo.upsert_learner(self._session, user.uid, user.username)
            await self._session.commit()
        except (DBAPIError, OSError, TimeoutError) as exc:  # asyncpg raises bare OSErrors (refused, DNS)
            log.warning("db_unavailable", error_type=type(exc).__name__)
            stored = False
        if not stored:
            with contextlib.suppress(DBAPIError, OSError, TimeoutError):
                await self._session.rollback()
            raise DatabaseUnavailableError("The database is not reachable.")
        self._cache.put(key, Identity(uid=user.uid, username=user.username))
        log.info("learner_verified", uid_hash=uid_hash(user.uid))
        return CurrentLearner(uid=user.uid, username=user.username)
