"""Ranked mocks (F050, FR-4.8): POST /api/v1/ranked/{note_code}/start and /submit."""

from typing import Annotated

from fastapi import APIRouter, Path, Response

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.ranked.schemas import RankedResult, RankedStart, RankedSubmitIn
from app.modules.ranked.service import RankedServiceDep

router = APIRouter(prefix="/ranked", tags=["ranked"])

NoteCode = Annotated[str, Path(min_length=1, max_length=64)]
_ERRORS: dict[int | str, dict[str, object]] = {
    401: {"model": ErrorEnvelope}, 404: {"model": ErrorEnvelope}, 409: {"model": ErrorEnvelope},
    422: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope},
}  # fmt: skip


@router.post(
    "/{note_code}/start",
    status_code=201,
    response_model=RankedStart,
    responses={**_ERRORS, 200: {"model": RankedStart}},
)
async def start_ranked(
    note_code: NoteCode, learner: CurrentLearnerDep, service: RankedServiceDep, response: Response
) -> RankedStart:
    """Start my one ranked mock of a ranked-only paper: 201 with the paper (no answers) and the server's times; 200
    with the same attempt and times when it was started before and not handed in; 409 `ranked_already_taken`
    (`details.attempt_id`) once handed in; 404 `ranked_set_not_found` for a paper that isn't ranked."""
    started, new = await service.start(learner, note_code)
    if not new:
        response.status_code = 200
    return started


@router.post("/{note_code}/submit", response_model=RankedResult, responses=_ERRORS)
async def submit_ranked(
    note_code: NoteCode, body: RankedSubmitIn, learner: CurrentLearnerDep, service: RankedServiceDep
) -> RankedResult:
    """Hand in my ranked mock: graded on the server, with `on_time` and the paper's answers and explanations. The same
    body again returns the stored result; a different one under the same id is 409 `attempt_conflict`."""
    return await service.submit(learner, note_code, body)
