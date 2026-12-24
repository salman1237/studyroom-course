"""Delete my course data (FR-9.3, F060, D-050).

Everything course-service keeps about a learner: their attempts (with each answer and correction, by cascade) and
their learner row (uid, username, seen times), in one transaction. Identity stays with Campus365; nothing there is
touched. A later request by the same student starts over: the learner row comes back with the next sign-in check or
attempt (`ensure_learner`). Logged without uid, username or token: only how many attempts went.
"""

import contextlib
from typing import Annotated, NoReturn

import structlog
from fastapi import Depends
from sqlalchemy.exc import IntegrityError, InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import DatabaseUnavailableError
from app.modules.auth.service import CurrentLearner
from app.modules.privacy import repo

log = structlog.get_logger()

_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)
# A row written by a request racing the delete despite the lock: nothing was deleted (rolled back), so trying again
# is safe and finishes it.
_RETRYABLE = (*_DB_DOWN, IntegrityError)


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

    async def _failed(self, exc: BaseException) -> NoReturn:
        """Nothing was deleted (the transaction is rolled back); the app says so and the student can try again. The
        rollback itself may fail on a dead connection: the error is logged by type only (no uid, no SQL values)."""
        with contextlib.suppress(*_DB_DOWN):
            await self._session.rollback()
        log.warning("course_data_delete_failed", error=type(exc).__name__)
        raise DatabaseUnavailableError("Your course data could not be deleted; try again shortly.") from None


def get_privacy_service(session: SessionDep) -> PrivacyService:
    return PrivacyService(session)


PrivacyServiceDep = Annotated[PrivacyService, Depends(get_privacy_service)]
