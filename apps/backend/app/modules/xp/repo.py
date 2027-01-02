"""XP storage and the boards. Each event is written once, by insert-or-ignore on (uid, ref)."""

import uuid
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import datetime
from typing import Any

from sqlalchemy import ColumnElement, func, select, true, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.bank.models import BankQuestion
from app.modules.content.models import QuestionSet
from app.modules.courses.models import Course
from app.modules.learners.models import Learner
from app.modules.xp.models import PRACTICE_KINDS, BankPractice, BankPracticeAnswer, XpEvent


async def lock_learner(session: AsyncSession, uid: str) -> None:
    """One student's XP is counted by one transaction at a time, so the daily limit holds when a phone sends several
    attempts together. Weaker than the delete's lock and compatible with the foreign keys' own, so it can't deadlock
    with another attempt being stored."""
    await session.execute(select(Learner.uid).where(Learner.uid == uid).with_for_update(key_share=True))


async def unit_of_paper(session: AsyncSession, note_code: str) -> str | None:
    return await session.scalar(
        select(Course.university_code + "-" + Course.unit_code)
        .join(QuestionSet, QuestionSet.course_id == Course.id)
        .where(QuestionSet.note_code == note_code)
    )


async def unit_of_course(session: AsyncSession, course_id: str) -> str | None:
    return await session.scalar(
        select(Course.university_code + "-" + Course.unit_code).where(Course.id == course_id, Course.is_active)
    )


async def first_of_twins(session: AsyncSession, note_code: str) -> str:
    """One name for a paper and its twin in the other language: they are one paper (D-060)."""
    twin = await session.scalar(select(QuestionSet.twin_note_code).where(QuestionSet.note_code == note_code))
    return min(note_code, twin) if twin else note_code


async def mistakes_on_paper(
    session: AsyncSession, uid: str, note_code: str, questions: Sequence[str], current: uuid.UUID
) -> set[str]:
    """Which of [questions] the student got wrong in another attempt on this paper."""
    rows = await session.scalars(
        select(AttemptAnswer.question_id)
        .join(Attempt, Attempt.attempt_id == AttemptAnswer.attempt_id)
        .where(
            Attempt.uid == uid,
            Attempt.note_code == note_code,
            Attempt.attempt_id != current,
            AttemptAnswer.question_id.in_(questions),
            AttemptAnswer.outcome == "wrong",
        )
    )
    return set(rows)


async def mistakes_in_bank(session: AsyncSession, uid: str, questions: Sequence[str], current: uuid.UUID) -> set[str]:
    rows = await session.scalars(
        select(BankPracticeAnswer.question_id)
        .join(BankPractice, BankPractice.id == BankPracticeAnswer.practice_id)
        .where(
            BankPractice.uid == uid,
            BankPractice.id != current,
            BankPracticeAnswer.question_id.in_(questions),
            BankPracticeAnswer.is_right.is_(False),
        )
    )
    return set(rows)


async def outcomes(session: AsyncSession, attempt_id: uuid.UUID) -> dict[str, tuple[str | None, str]]:
    """The attempt's answers as stored (after any re-grading): question id -> (choice, outcome)."""
    rows = await session.execute(
        select(AttemptAnswer.question_id, AttemptAnswer.choice, AttemptAnswer.outcome)
        .where(AttemptAnswer.attempt_id == attempt_id)
        .order_by(AttemptAnswer.question_id)
    )
    return {question: (choice, outcome) for question, choice, outcome in rows}


async def practised_since(session: AsyncSession, uid: str, since: datetime) -> bool:
    """Whether at least one question was answered in a practice received since then."""
    attempt = (
        select(Attempt.attempt_id)
        .join(AttemptAnswer, AttemptAnswer.attempt_id == Attempt.attempt_id)
        .where(
            Attempt.uid == uid,
            Attempt.mode.in_(("practice", "drill")),
            Attempt.created_at >= since,
            AttemptAnswer.choice.is_not(None),
        )
    )
    bank = (
        select(BankPractice.id)
        .join(BankPracticeAnswer, BankPracticeAnswer.practice_id == BankPractice.id)
        .where(BankPractice.uid == uid, BankPractice.created_at >= since, BankPracticeAnswer.choice.is_not(None))
    )
    return bool(await session.scalar(select(attempt.exists() | bank.exists())))


async def mock_earned_since(session: AsyncSession, uid: str, since: datetime) -> bool:
    earned = select(XpEvent.ref).where(
        XpEvent.uid == uid, XpEvent.kind.in_(("mock", "mock_again")), XpEvent.at >= since
    )
    return bool(await session.scalar(select(earned.exists())))


async def earned(session: AsyncSession, uid: str, refs: Sequence[str]) -> set[str]:
    """Which of [refs] have earned already."""
    return set(await session.scalars(select(XpEvent.ref).where(XpEvent.uid == uid, XpEvent.ref.in_(refs))))


async def points(session: AsyncSession, uid: str, *, since: datetime | None = None, practice_only: bool = False) -> int:
    where: list[ColumnElement[bool]] = [XpEvent.uid == uid]
    if since is not None:
        where.append(XpEvent.at >= since)
    if practice_only:
        where.append(XpEvent.kind.in_(PRACTICE_KINDS))
    return int(await session.scalar(select(func.coalesce(func.sum(XpEvent.points), 0)).where(*where)) or 0)


async def points_of(session: AsyncSession, uid: str, source_id: uuid.UUID) -> int:
    """What one attempt or bank practice earned."""
    total = select(func.coalesce(func.sum(XpEvent.points), 0)).where(XpEvent.uid == uid, XpEvent.source_id == source_id)
    return int(await session.scalar(total) or 0)


async def add_events(session: AsyncSession, events: list[dict[str, Any]]) -> None:
    if events:
        await session.execute(insert(XpEvent).values(events).on_conflict_do_nothing(index_elements=["uid", "ref"]))


# --- practice from the question bank


async def get_practice(session: AsyncSession, practice_id: uuid.UUID) -> BankPractice | None:
    return await session.get(BankPractice, practice_id, populate_existing=True)


async def keys(
    session: AsyncSession, questions: Sequence[str]
) -> dict[str, tuple[frozenset[str], bool, frozenset[str]]]:
    """question id -> (every right option, whether the key is verified, its options), of ready questions only."""
    rows = await session.execute(
        select(
            BankQuestion.id, BankQuestion.answer, BankQuestion.accepted, BankQuestion.verified,
            func.array(select(func.jsonb_object_keys(BankQuestion.options)).correlate(BankQuestion).scalar_subquery()),
        ).where(BankQuestion.id.in_(questions), func.cardinality(BankQuestion.problems) == 0)
    )  # fmt: skip
    return {q: (frozenset(ok or [str(answer)]), verified, frozenset(opts)) for q, answer, ok, verified, opts in rows}


async def insert_practice(session: AsyncSession, values: dict[str, Any], answers: list[dict[str, Any]]) -> bool:
    """False (nothing written) when the id is already there."""
    inserted = await session.scalar(
        insert(BankPractice).values(**values).on_conflict_do_nothing(index_elements=["id"]).returning(BankPractice.id)
    )
    if inserted is None:
        return False
    await session.execute(insert(BankPracticeAnswer).values(answers))
    return True


async def practice_counts(session: AsyncSession, practice_id: uuid.UUID) -> tuple[int, int, int]:
    """(right, wrong, skipped) as stored."""
    right = func.count().filter(BankPracticeAnswer.is_right.is_(True))
    wrong = func.count().filter(BankPracticeAnswer.is_right.is_(False))
    row = (
        await session.execute(select(right, wrong, func.count()).where(BankPracticeAnswer.practice_id == practice_id))
    ).one()
    return int(row[0]), int(row[1]), int(row[2] - row[0] - row[1])


# --- the boards


@dataclass(frozen=True)
class Place:
    rank: int
    username: str
    points: int
    me: bool


@dataclass(frozen=True)
class Board:
    places: list[Place]
    me: Place | None
    total: int
    to_next: int | None


def _a_student(staff: frozenset[str]) -> ColumnElement[bool]:
    """Console staff have a learner row from their sign-in there: listed only once they earned XP in the app."""
    if not staff:
        return true()
    return Learner.uid.not_in(staff) | select(XpEvent.ref).where(XpEvent.uid == Learner.uid).exists()


async def board(
    session: AsyncSession, uid: str, *, since: datetime | None, unit: str | None, staff: frozenset[str],
    offset: int, limit: int,
) -> Board:  # fmt: skip
    """Students by the XP of a period, most first; equal XP shares a place. Everyone who ever signed in is there, with 0
    until they earn some (F134); the board of a [unit] has those who earned XP for it. Only those who let themselves be
    shown. One query: the period is summed once, for the page, the student's own place and the number of students."""
    where: list[ColumnElement[bool]] = []
    if since is not None:
        where.append(XpEvent.at >= since)
    if unit is not None:
        where.append(XpEvent.unit == unit)
    earned = (
        select(XpEvent.uid, func.sum(XpEvent.points).label("points")).where(*where).group_by(XpEvent.uid).subquery()
    )
    sums = (
        select(Learner.uid, Learner.username, func.coalesce(earned.c.points, 0).label("points"))
        .join(earned, earned.c.uid == Learner.uid, isouter=unit is None)
        .where(Learner.on_board.is_(True), Learner.username.is_not(None), _a_student(staff))
        .subquery()
    )
    most_first = sums.c.points.desc()
    ranked = select(
        sums.c.uid,
        sums.c.username,
        sums.c.points,
        func.rank().over(order_by=most_first).label("rank"),
        func.row_number().over(order_by=(most_first, sums.c.username, sums.c.uid)).label("row"),
        func.count().over().label("total"),
        # the XP of the nearest student above
        func.min(sums.c.points).over(order_by=most_first, groups=(None, -1)).label("above"),
    ).subquery()
    on_page = (ranked.c.row > offset) & (ranked.c.row <= offset + limit)
    # the first row too, so the number of students is known on a page past the last
    wanted = on_page | (ranked.c.uid == uid) | (ranked.c.row == 1)
    rows = (await session.execute(select(ranked).where(wanted).order_by(ranked.c.row))).all()

    def place(row: Any) -> Place:
        return Place(int(row.rank), row.username, int(row.points), row.uid == uid)

    mine = next((r for r in rows if r.uid == uid), None)
    return Board(
        places=[place(r) for r in rows if offset < r.row <= offset + limit],
        me=None if mine is None else place(mine),
        total=int(rows[0].total) if rows else 0,
        to_next=None if mine is None or mine.above is None else int(mine.above) - int(mine.points),
    )


async def on_board(session: AsyncSession, uid: str) -> bool:
    """Shown unless they left; one whose data was just deleted has no row and has not left."""
    return await session.scalar(select(Learner.on_board).where(Learner.uid == uid)) is not False


async def set_on_board(session: AsyncSession, uid: str, visible: bool) -> None:
    await session.execute(update(Learner).where(Learner.uid == uid).values(on_board=visible))
