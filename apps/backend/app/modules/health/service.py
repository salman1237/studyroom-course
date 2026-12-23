import asyncio
from typing import Annotated

import structlog
from fastapi import Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError
from app.modules.health import repo

log = structlog.get_logger()

# SQLAlchemy closes a cancelled pooled connection with its own 2 s grace, so the worst case is this + 2 s: kept under
# the compose healthcheck timeout (5 s).
READY_TIMEOUT_SECONDS = 2.5


class DatabaseUnavailableError(AppError):
    status_code = 503
    code = "db_unavailable"


class HealthService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    async def check_database(self) -> None:
        """Raise `DatabaseUnavailableError` unless the database answers `SELECT 1` within about 4.5 s (see above)."""
        try:
            async with asyncio.timeout(READY_TIMEOUT_SECONDS):
                await repo.ping(self._session)
        except Exception as exc:  # readiness: any failure to reach the DB means "not ready"
            log.warning("db_unavailable", error_type=type(exc).__name__)
            raise DatabaseUnavailableError("The database is not reachable.") from exc


def get_health_service(session: SessionDep) -> HealthService:
    return HealthService(session)


HealthServiceDep = Annotated[HealthService, Depends(get_health_service)]
