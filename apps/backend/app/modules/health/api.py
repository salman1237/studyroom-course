from fastapi import APIRouter

from app.modules.health.schemas import HealthStatus

router = APIRouter(prefix="/health", tags=["health"])


@router.get("", response_model=HealthStatus)
async def liveness() -> HealthStatus:
    """Liveness: the process is up. Needs no token."""
    return HealthStatus(status="ok")
