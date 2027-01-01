"""Delete my course data (FR-9.3, F060, D-050).

Everything course-service keeps about a learner: their attempts (with each answer and correction, by cascade) and
their learner row (uid, username, seen times), in one transaction. Identity stays with Campus365; nothing there is
touched. A later request by the same student starts over: the learner row comes back with the next sign-in check or
attempt (`ensure_learner`). Logged without uid, username or token: only how many attempts went.

Delete my account (F118, D-090): the same deletion, and in the same transaction a request that staff see in the console.
Campus365 has no endpoint that deletes an account, so a person there does it. The public page (Google Play asks for one
that works without the app) proves whose account it is with a Campus365 sign-in, which is closed again at once.
"""

import contextlib
import time
from collections.abc import Callable
from types import MappingProxyType
from typing import Annotated, NoReturn

import structlog
from fastapi import Depends
from sqlalchemy.exc import IntegrityError, InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.clients.campus365 import Campus365Client, Campus365Error, Campus365InvalidCredentials
from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.modules.auth.service import CurrentLearner, IdentityUnavailableError, uid_hash
from app.modules.privacy import repo
from app.modules.privacy.schemas import AccountDeletion, AccountDeletionSignIn

log = structlog.get_logger()

_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)
# A row written by a request racing the delete despite the lock: nothing was deleted (rolled back), so trying again
# is safe and finishes it.
_RETRYABLE = (*_DB_DOWN, IntegrityError)


class CredentialsRefusedError(AppError):
    status_code = 401
    code = "credentials_invalid"


class TooManyTriesError(AppError):
    status_code = 429
    code = "too_many_tries"
    headers = MappingProxyType({"Retry-After": "60"})


class RefusedSignIns:
    """How many sign-ins on the public page Campus365 refused in the last minute, in this process. Past the limit the
    page waits: otherwise anyone could try stolen passwords through it, and Campus365 might block our server's address,
    which every student's sign-in check needs. No address or email is looked at or kept. The app's
    own route has no limit."""

    LIMIT = 10
    WINDOW_SECONDS = 60.0

    def __init__(self, clock: Callable[[], float] = time.monotonic) -> None:
        self._clock = clock
        self._at: list[float] = []

    def begin(self) -> float | None:
        """Counts a try before Campus365 is asked, so a burst can't slip through while its answers are on the way. None
        when there were too many; else the try, for [take_back] unless Campus365 refuses it."""
        now = self._clock()
        self._at = [at for at in self._at if now - at < self.WINDOW_SECONDS]
        if len(self._at) >= self.LIMIT:
            return None
        self._at.append(now)
        return now

    def take_back(self, tried: float) -> None:
        with contextlib.suppress(ValueError):  # older than the window: gone already
            self._at.remove(tried)


class PrivacyService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    async def delete_my_data(self, learner: CurrentLearner) -> None:
        try:
            await repo.lock_learner(self._session, learner.uid)
            attempts = await repo.delete_attempts(self._session, learner.uid)
            await repo.delete_learner(self._session, learner.uid)
            await self._session.commit()
        except _RETRYABLE as exc:
            await self._failed(exc)
        log.info("course_data_deleted", attempts=attempts)

    async def delete_my_account(self, learner: CurrentLearner, source: str) -> AccountDeletion:
        """The course data goes now, the account when staff have handled the request. Asked again: whatever came back
        since is deleted too, and the first request stays."""
        hashed = uid_hash(learner.uid)
        try:
            # The request first, then the learner: the order in which the console's closing locks them (no deadlock).
            requested_at, added = await repo.put_request(self._session, learner.uid, learner.username, hashed, source)
            await repo.lock_learner(self._session, learner.uid)
            attempts = await repo.delete_attempts(self._session, learner.uid)
            await repo.delete_learner(self._session, learner.uid)
            await self._session.commit()
        except _RETRYABLE as exc:
            await self._failed(exc)
        log.info("account_deletion_requested", uid_hash=hashed, source=source, again=not added, attempts=attempts)
        return AccountDeletion(requested_at=requested_at)

    async def delete_account_signing_in(
        self, client: Campus365Client, form: AccountDeletionSignIn, refused: RefusedSignIns
    ) -> AccountDeletion:
        """The public page: sign in to Campus365, ask, sign out again (also when asking failed)."""
        tried = refused.begin()
        if tried is None:
            raise TooManyTriesError("Too many wrong sign-ins just now. Please try again in a minute.")
        failure: AppError | None = None
        try:
            token = await client.login(form.email, form.password)
        except Campus365InvalidCredentials:
            failure = CredentialsRefusedError("The email or password is not correct.")
        except Campus365Error as exc:
            refused.take_back(tried)
            failure = _cannot_check(exc)
        else:
            refused.take_back(tried)
        if failure is not None:
            raise failure  # outside the except blocks: no chain to the client error
        try:
            try:
                user = await client.me(token)
            except Campus365Error as exc:
                failure = _cannot_check(exc)
            if failure is not None:
                raise failure
            return await self.delete_my_account(CurrentLearner(uid=user.uid, username=user.username), "web")
        finally:
            with contextlib.suppress(Campus365Error):
                await client.logout(token)

    async def _failed(self, exc: BaseException) -> NoReturn:
        """Nothing was deleted (the transaction is rolled back); the app says so and the student can try again. The
        rollback itself may fail on a dead connection: the error is logged by type only (no uid, no SQL values)."""
        with contextlib.suppress(*_DB_DOWN):
            await self._session.rollback()
        log.warning("course_data_delete_failed", error=type(exc).__name__)
        raise DatabaseUnavailableError("Your course data could not be deleted; try again shortly.") from None


def _cannot_check(exc: Campus365Error) -> AppError:
    log.warning("account_deletion_sign_in_unavailable", endpoint=exc.endpoint, detail=exc.detail)
    return IdentityUnavailableError("Campus365 can't check the sign-in right now. Please try again.")


def get_privacy_service(session: SessionDep) -> PrivacyService:
    return PrivacyService(session)


PrivacyServiceDep = Annotated[PrivacyService, Depends(get_privacy_service)]
