from fastapi import APIRouter

from app.core.errors import ErrorEnvelope
from app.modules.health.schemas import HealthStatus, ReadyStatus
from app.modules.health.service import HealthServiceDep

router = APIRouter(prefix="/health", tags=["health"])


@router.get("", response_model=HealthStatus)
async def liveness() -> HealthStatus:
    """Liveness: the process is up. Needs no token and doesn't touch the database."""
    return HealthStatus(status="ok")


@router.get("/ready", response_model=ReadyStatus, responses={503: {"model": ErrorEnvelope}})
async def readiness(service: HealthServiceDep) -> ReadyStatus:
    """Readiness: the database answers. 503 `db_unavailable` otherwise. Needs no token."""
    await service.check_database()
    return ReadyStatus(status="ok", database="ok")
