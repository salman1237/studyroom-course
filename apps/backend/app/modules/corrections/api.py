import uuid
from typing import Annotated

from fastapi import APIRouter, Query, Response

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.corrections.schemas import CorrectionList
from app.modules.corrections.service import CorrectionServiceDep

router = APIRouter(tags=["corrections"])

_AUTH: dict[int | str, dict[str, object]] = {401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}}


@router.get("/me/corrections", response_model=CorrectionList, responses=_AUTH)
async def my_corrections(
    learner: CurrentLearnerDep,
    service: CorrectionServiceDep,
    course_id: Annotated[str | None, Query(min_length=1, max_length=64)] = None,
) -> CorrectionList:
    """My attempts re-graded after a corrected release that my app has not stored yet (newest first, at most 100)."""
    return await service.unseen(learner, course_id)


@router.post(
    "/me/corrections/{correction_id}/seen",
    status_code=204,
    responses={**_AUTH, 404: {"model": ErrorEnvelope}},
)
async def correction_seen(
    correction_id: uuid.UUID, learner: CurrentLearnerDep, service: CorrectionServiceDep
) -> Response:
    """My app stored the re-graded result (and told me). Repeating it is fine. Someone else's is 404."""
    await service.mark_seen(learner, correction_id)
    return Response(status_code=204)
