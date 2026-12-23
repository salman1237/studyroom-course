import uuid
from typing import Annotated

from fastapi import APIRouter, Query

from app.core.errors import ErrorEnvelope
from app.modules.attempts.schemas import AttemptDetail, AttemptIn, AttemptPage, AttemptResult
from app.modules.attempts.service import AttemptServiceDep
from app.modules.auth.deps import CurrentLearnerDep

router = APIRouter(tags=["attempts"])

_AUTH: dict[int | str, dict[str, object]] = {401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}}


@router.post(
    "/attempts",
    response_model=AttemptResult,
    responses={**_AUTH, 404: {"model": ErrorEnvelope}, 409: {"model": ErrorEnvelope}, 422: {"model": ErrorEnvelope}},
)
async def submit_attempt(learner: CurrentLearnerDep, payload: AttemptIn, service: AttemptServiceDep) -> AttemptResult:
    """Grade and store an attempt. Retrying with the same `attempt_id` and payload returns the stored result (200);
    a different payload under that id is 409 `attempt_conflict`. 404 `set_not_found` / `release_not_found`."""
    return await service.submit(learner, payload)


@router.get("/attempts", response_model=AttemptPage, responses=_AUTH)
async def list_attempts(
    learner: CurrentLearnerDep,
    service: AttemptServiceDep,
    course_id: str | None = None,
    note_code: str | None = None,
    page: Annotated[int, Query(ge=1, le=10_000)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> AttemptPage:
    """My attempts, newest submitted first."""
    return await service.list(learner, course_id=course_id, note_code=note_code, page=page, per_page=per_page)


@router.get("/attempts/{attempt_id}", response_model=AttemptDetail, responses={**_AUTH, 404: {"model": ErrorEnvelope}})
async def get_attempt(attempt_id: uuid.UUID, learner: CurrentLearnerDep, service: AttemptServiceDep) -> AttemptDetail:
    """One of my attempts with per-question outcomes. Someone else's attempt is 404 `attempt_not_found`."""
    return await service.get(learner, attempt_id)
