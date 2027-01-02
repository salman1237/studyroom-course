from fastapi import APIRouter

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.performance.schemas import Performance
from app.modules.performance.service import PerformanceServiceDep

router = APIRouter(tags=["progress"])


@router.get(
    "/me/performance",
    response_model=Performance,
    responses={401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}},
)
async def my_performance(learner: CurrentLearnerDep, service: PerformanceServiceDep) -> Performance:
    """Everything I have done in every course: mocks, drills and question-bank practice, by subject and by day."""
    return await service.of(learner.uid)
