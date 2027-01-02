"""XP and the leaderboards (F129, D-100). XP is earned only for work course-service has stored and graded itself: the
app sends answers, never points. It is no proof against cheating, as the answers of a paper are on the phone; the daily
limit and "each thing once" keep what can be gained by it small."""

import uuid
from collections.abc import AsyncIterator, Callable
from contextlib import asynccontextmanager
from datetime import UTC, datetime
from decimal import Decimal
from typing import Annotated, Any

import structlog
from fastapi import Depends, Request
from sqlalchemy.exc import InterfaceError, OperationalError, SQLAlchemyError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.domain.ranked import RankedSets
from app.domain.xp import (
    RULES,
    Timeframe,
    day_of,
    day_start,
    first_mock,
    mock_counts,
    period_start,
    practice,
    shown_name,
)
from app.modules.attempts.models import SCORED_MODES, Attempt
from app.modules.attempts.repo import ensure_learner
from app.modules.auth.service import CurrentLearner
from app.modules.bank.policy import hidden_questions
from app.modules.xp import repo
from app.modules.xp.models import BankPractice
from app.modules.xp.schemas import BankPracticeIn, BankPracticeOut, BoardEntry, BoardOut, MyXp, XpRulesOut

log = structlog.get_logger()


class PracticeConflictError(AppError):
    status_code = 409
    code = "practice_conflict"


class PracticeInvalidError(AppError):
    status_code = 422
    code = "validation_error"


class CourseUnknownError(AppError):
    status_code = 404
    code = "course_not_found"


class _Earner:
    """Writes what one stored piece of work earned, in the caller's transaction."""

    def __init__(self, session: AsyncSession, uid: str, source_id: uuid.UUID, unit: str | None, now: datetime) -> None:
        self._session = session
        self._uid = uid
        self._source = source_id
        self._unit = unit
        self._day = day_of(now)
        self._since = day_start(self._day)

    async def add(self, earned: list[tuple[str, str, int]]) -> None:
        """(ref, kind, points) each."""
        rows: list[dict[str, Any]] = [
            {
                "uid": self._uid,
                "ref": ref,
                "kind": kind,
                "points": points,
                "unit": self._unit,
                "source_id": self._source,
            }
            for ref, kind, points in earned
        ]
        await repo.add_events(self._session, rows)

    async def practised(self, prefix: str, right: list[str], mistakes: set[str]) -> None:
        refs = {f"{prefix}:{question}": question for question in right}
        earned = {refs[ref] for ref in await repo.earned(self._session, self._uid, list(refs))}
        used = await repo.points(self._session, self._uid, since=self._since, practice_only=True)
        found = practice(right, earned, mistakes, RULES.practice_a_day - used)
        await self.add([(f"{prefix}:{question}", kind, points) for question, kind, points in found])
        await self._both()

    async def mock(self, note_code: str, percent: Decimal) -> None:
        paper = await repo.first_of_twins(self._session, note_code)
        first = f"mock:{paper}"
        if await repo.earned(self._session, self._uid, [first]):
            await self.add([(f"again:{paper}:{self._day}", "mock_again", RULES.mock_again)])
        else:
            await self.add([(first, "mock", first_mock(percent))])
        await self._both()

    async def _both(self) -> None:
        if await repo.practised_since(self._session, self._uid, self._since) and await repo.mock_earned_since(
            self._session, self._uid, self._since
        ):
            await self.add([(f"both:{self._day}", "both", RULES.both)])


async def award_attempt(session: AsyncSession, attempt_id: uuid.UUID) -> int:
    """Counts what the attempt just stored in this transaction earns, and says how much. A failure here never costs the
    student the attempt: it is undone alone (a savepoint) and logged."""
    try:
        async with session.begin_nested():
            attempt = await session.get(Attempt, attempt_id, populate_existing=True)
            if attempt is None:
                return 0
            await _count(session, attempt)
            return await repo.points_of(session, attempt.uid, attempt_id)
    except SQLAlchemyError as exc:
        log.error("xp_not_counted", attempt_id=str(attempt_id), error=type(exc).__name__)
        return 0


async def _count(session: AsyncSession, attempt: Attempt) -> None:
    await repo.lock_learner(session, attempt.uid)
    unit = await repo.unit_of_paper(session, attempt.note_code)
    earner = _Earner(session, attempt.uid, attempt.attempt_id, unit, datetime.now(UTC))
    answers = await repo.outcomes(session, attempt.attempt_id)
    if attempt.mode in SCORED_MODES:
        answered = sum(1 for choice, _ in answers.values() if choice is not None)
        if attempt.percent is not None and mock_counts(answered, len(answers)):
            await earner.mock(attempt.note_code, attempt.percent)
        return
    # a skipped question has no choice and earns nothing
    right = [q for q, (choice, outcome) in answers.items() if choice is not None and outcome == "right"]
    mistakes = await repo.mistakes_on_paper(session, attempt.uid, attempt.note_code, right, attempt.attempt_id)
    await earner.practised(f"q:{attempt.note_code}", right, mistakes)


@asynccontextmanager
async def _database() -> AsyncIterator[None]:
    """The database out of reach is a 503 the app tries again later, never a 500."""
    try:
        yield
    except (OperationalError, InterfaceError, OSError, TimeoutError) as exc:
        log.warning("xp_db_unavailable", error=type(exc).__name__)
        raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None


class XpService:
    def __init__(
        self, session: AsyncSession, ranked: RankedSets, staff: frozenset[str] = frozenset(),
        clock: Callable[[], datetime] = lambda: datetime.now(UTC),
    ) -> None:  # fmt: skip
        self._session = session
        self._staff = staff
        self._ranked = ranked
        self._clock = clock

    @_database()
    async def hand_in(self, learner: CurrentLearner, payload: BankPracticeIn) -> BankPracticeOut:
        """Stores a practice from the question bank, graded with the bank's keys as they are now. A question the bank
        no longer shows is left out."""
        existing = await repo.get_practice(self._session, payload.practice_id)
        if existing is not None:
            return await self._stored(existing, learner)
        keys = await repo.keys(self._session, list(payload.answers))
        hidden = await hidden_questions(self._session, self._ranked)
        answers = []
        for question, choice in payload.answers.items():
            if question not in keys or question in hidden:
                continue
            accepted, verified, options = keys[question]
            if choice is not None and choice not in options:
                raise PracticeInvalidError("An answer picks an option its question doesn't have.")
            answers.append(
                {"practice_id": payload.practice_id, "question_id": question, "choice": choice,
                 "is_right": None if choice is None else choice in accepted, "verified": verified}
            )  # fmt: skip
        if not answers:
            raise PracticeInvalidError("None of these questions are in the question bank.")
        unit = None if payload.course_id is None else await repo.unit_of_course(self._session, payload.course_id)
        await ensure_learner(self._session, learner.uid, learner.username)
        await repo.lock_learner(self._session, learner.uid)
        values = {"id": payload.practice_id, "uid": learner.uid, "course_id": payload.course_id,
                  "seconds": payload.seconds}  # fmt: skip
        if not await repo.insert_practice(self._session, values, answers):  # the same one sent twice at once
            await self._session.rollback()
            stored = await repo.get_practice(self._session, payload.practice_id)
            if stored is None:
                raise PracticeConflictError("This practice_id is in use; try again.")
            return await self._stored(stored, learner)
        if any(a["choice"] is not None for a in answers):
            right = [str(a["question_id"]) for a in answers if a["is_right"] and a["verified"]]
            mistakes = await repo.mistakes_in_bank(self._session, learner.uid, right, payload.practice_id)
            earner = _Earner(self._session, learner.uid, payload.practice_id, unit, self._clock())
            await earner.practised("b", right, mistakes)
        await self._session.commit()
        log.info("bank_practice_stored", practice_id=str(payload.practice_id))
        return await self._out(payload.practice_id, learner.uid)

    async def _stored(self, practice_row: BankPractice, learner: CurrentLearner) -> BankPracticeOut:
        if practice_row.uid != learner.uid:
            raise PracticeConflictError("This practice_id was already used.")
        return await self._out(practice_row.id, learner.uid)

    async def _out(self, practice_id: uuid.UUID, uid: str) -> BankPracticeOut:
        right, wrong, skipped = await repo.practice_counts(self._session, practice_id)
        xp = await repo.points_of(self._session, uid, practice_id)
        return BankPracticeOut(practice_id=practice_id, right=right, wrong=wrong, skipped=skipped, xp=xp)

    @_database()
    async def board(
        self, learner: CurrentLearner, *, timeframe: Timeframe, course_id: str | None, page: int, per_page: int
    ) -> BoardOut:
        unit = None
        if course_id is not None:
            unit = await repo.unit_of_course(self._session, course_id)
            if unit is None:
                raise CourseUnknownError(f"No course {course_id}.")
        found = await repo.board(
            self._session, learner.uid, since=period_start(timeframe, self._clock()), unit=unit, staff=self._staff,
            offset=(page - 1) * per_page, limit=per_page,
        )  # fmt: skip
        return BoardOut(
            timeframe=timeframe,
            unit=unit,
            entries=[_entry(p) for p in found.places],
            current_user_entry=None if found.me is None else _entry(found.me),
            total_participants=found.total,
            points_to_next=found.to_next,
            visible=await repo.on_board(self._session, learner.uid),
        )

    @_database()
    async def mine(self, learner: CurrentLearner) -> MyXp:
        now = self._clock()
        return MyXp(
            total=await repo.points(self._session, learner.uid),
            week=await repo.points(self._session, learner.uid, since=period_start("weekly", now)),
            today=await repo.points(self._session, learner.uid, since=day_start(day_of(now))),
            visible=await repo.on_board(self._session, learner.uid),
            rules=XpRulesOut.model_validate(RULES, from_attributes=True),
        )

    @_database()
    async def show(self, learner: CurrentLearner, visible: bool) -> None:
        await ensure_learner(self._session, learner.uid, learner.username)
        await repo.set_on_board(self._session, learner.uid, visible)
        await self._session.commit()


def _entry(place: repo.Place) -> BoardEntry:
    return BoardEntry(
        rank=place.rank, username=shown_name(place.username), total_points=place.points, is_current_user=place.me
    )


def get_xp_service(request: Request, session: SessionDep) -> XpService:
    return XpService(session, request.app.state.ranked_sets, request.app.state.guide_admin_uids)  # with ADMIN_UIDS


XpServiceDep = Annotated[XpService, Depends(get_xp_service)]
