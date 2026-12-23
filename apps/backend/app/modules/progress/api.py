from typing import Annotated

from fastapi import APIRouter, Query

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.progress.schemas import Progress
from app.modules.progress.service import ProgressServiceDep

router = APIRouter(tags=["progress"])


@router.get(
    "/me/progress",
    response_model=Progress,
    responses={401: {"model": ErrorEnvelope}, 404: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}},
)
async def my_progress(
    learner: CurrentLearnerDep,
    service: ProgressServiceDep,
    course_id: Annotated[str, Query(min_length=1, max_length=64)],
) -> Progress:
    """My progress in a course: accuracy by subject, mocks, best/last mark per set, readiness and its inputs."""
    return await service.progress(learner, course_id)
