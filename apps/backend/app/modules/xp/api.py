from typing import Annotated, Literal

from fastapi import APIRouter, Query

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.xp.schemas import BankPracticeIn, BankPracticeOut, BoardOut, MyXp, VisibleIn
from app.modules.xp.service import XpServiceDep

router = APIRouter(tags=["xp"])

_AUTH: dict[int | str, dict[str, object]] = {401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}}


@router.post(
    "/bank/practices",
    response_model=BankPracticeOut,
    responses={**_AUTH, 409: {"model": ErrorEnvelope}, 422: {"model": ErrorEnvelope}},
)
async def hand_in_bank_practice(
    learner: CurrentLearnerDep, payload: BankPracticeIn, service: XpServiceDep
) -> BankPracticeOut:
    """Store a practice from the question bank and what it earned. Never a mark, never readiness. Sending the same
    `practice_id` again returns what is stored; another student's is 409 `practice_conflict`."""
    return await service.hand_in(learner, payload)


@router.get("/leaderboard", response_model=BoardOut, responses={**_AUTH, 404: {"model": ErrorEnvelope}})
async def leaderboard(
    learner: CurrentLearnerDep,
    service: XpServiceDep,
    timeframe: Literal["weekly", "monthly", "all"] = "weekly",
    course_id: Annotated[
        str | None, Query(max_length=64, pattern=r"^[A-Za-z0-9_\-]+$", description="Only its unit; left out: everyone")
    ] = None,
    page: Annotated[int, Query(ge=1, le=1_000)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> BoardOut:
    """Students by XP, most first: since Sunday, since the 1st (Bangladesh time), or ever. Usernames only.
    404 `course_not_found`."""
    return await service.board(learner, timeframe=timeframe, course_id=course_id, page=page, per_page=per_page)


@router.get("/me/xp", response_model=MyXp, responses=_AUTH)
async def my_xp(learner: CurrentLearnerDep, service: XpServiceDep) -> MyXp:
    """My XP and what earns how much."""
    return await service.mine(learner)


@router.post("/me/leaderboard", status_code=204, responses=_AUTH)
async def show_me(learner: CurrentLearnerDep, payload: VisibleIn, service: XpServiceDep) -> None:
    """Show me on the leaderboards, or not. My XP stays."""
    await service.show(learner, payload.visible)
