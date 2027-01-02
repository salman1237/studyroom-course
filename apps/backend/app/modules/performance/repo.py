"""One student's stored answers, counted (F133). Papers and the question bank are counted apart and added up."""

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import and_, case, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import SCORED_MODES, Attempt, AttemptAnswer
from app.modules.bank.models import BankQuestion
from app.modules.content.models import Question
from app.modules.xp.models import BankPractice, BankPracticeAnswer

DHAKA = "Asia/Dhaka"
_ANSWERED = ("right", "wrong")


async def paper_subjects(session: AsyncSession, uid: str) -> dict[str, tuple[int, int]]:
    """subject -> (answered, right) over mocks and drills, by the release each is graded on."""
    rows = await session.execute(
        select(Question.subject_id, func.count(), func.count().filter(AttemptAnswer.outcome == "right"))
        .select_from(AttemptAnswer)
        .join(Attempt, Attempt.attempt_id == AttemptAnswer.attempt_id)
        .join(Question, and_(Question.release_id == Attempt.release_id, Question.id == AttemptAnswer.question_id))
        .where(Attempt.uid == uid, AttemptAnswer.outcome.in_(_ANSWERED))
        .group_by(Question.subject_id)
    )
    return {subject: (int(answered), int(right)) for subject, answered, right in rows}


async def bank_subjects(session: AsyncSession, uid: str) -> dict[str | None, tuple[int, int]]:
    """The same over bank practice, verified answers only. None: a question the bank no longer has."""
    rows = await session.execute(
        select(BankQuestion.subject_id, func.count(), func.count().filter(BankPracticeAnswer.is_right.is_(True)))
        .select_from(BankPracticeAnswer)
        .join(BankPractice, BankPractice.id == BankPracticeAnswer.practice_id)
        .outerjoin(BankQuestion, BankQuestion.id == BankPracticeAnswer.question_id)
        .where(BankPractice.uid == uid, BankPracticeAnswer.choice.is_not(None), BankPracticeAnswer.verified.is_(True))
        .group_by(BankQuestion.subject_id)
    )
    return {subject: (int(answered), int(right)) for subject, answered, right in rows}


async def unverified(session: AsyncSession, uid: str) -> int:
    count = (
        select(func.count())
        .select_from(BankPracticeAnswer)
        .join(BankPractice, BankPractice.id == BankPracticeAnswer.practice_id)
        .where(BankPractice.uid == uid, BankPracticeAnswer.choice.is_not(None), BankPracticeAnswer.verified.is_(False))
    )
    return int(await session.scalar(count) or 0)


async def seconds(session: AsyncSession, uid: str, untimed_cap: int) -> int:
    """A mock's time is capped at its paper's length already; an untimed one counts at most [untimed_cap]."""
    spent = case(
        (Attempt.mode.in_(SCORED_MODES), Attempt.time_taken_seconds),
        else_=func.least(Attempt.time_taken_seconds, untimed_cap),
    )
    papers = await session.scalar(select(func.sum(spent)).where(Attempt.uid == uid))
    bank = await session.scalar(
        select(func.sum(func.least(BankPractice.seconds, untimed_cap))).where(BankPractice.uid == uid)
    )
    return int(papers or 0) + int(bank or 0)


async def mocks(session: AsyncSession, uid: str) -> tuple[int, Decimal | None, Decimal | None]:
    """(how many, mean percent, best percent)."""
    row = (
        await session.execute(
            select(func.count(), func.avg(Attempt.percent), func.max(Attempt.percent)).where(
                Attempt.uid == uid, Attempt.mode.in_(SCORED_MODES)
            )
        )
    ).one()
    return int(row[0]), row[1], row[2]


async def practices(session: AsyncSession, uid: str) -> tuple[int, int]:
    """(drill attempts, bank practices)."""
    drills = select(func.count()).where(Attempt.uid == uid, Attempt.mode.not_in(SCORED_MODES))
    bank = select(func.count()).where(BankPractice.uid == uid)
    return int(await session.scalar(drills) or 0), int(await session.scalar(bank) or 0)


async def days(session: AsyncSession, uid: str, since: datetime, until: datetime) -> dict[date, int]:
    """Day in Bangladesh -> questions answered, from [since] to [until]. An attempt counts on the day it was handed in;
    a phone's clock set ahead counts on no day yet."""
    handed_in = func.date(func.timezone(DHAKA, Attempt.submitted_at))
    papers = await session.execute(
        select(handed_in, func.count())
        .select_from(AttemptAnswer)
        .join(Attempt, Attempt.attempt_id == AttemptAnswer.attempt_id)
        .where(
            Attempt.uid == uid,
            Attempt.submitted_at >= since,
            Attempt.submitted_at <= until,
            AttemptAnswer.outcome.in_(_ANSWERED),
        )
        .group_by(handed_in)
    )
    received = func.date(func.timezone(DHAKA, BankPractice.created_at))
    bank = await session.execute(
        select(received, func.count())
        .select_from(BankPracticeAnswer)
        .join(BankPractice, BankPractice.id == BankPracticeAnswer.practice_id)
        .where(BankPractice.uid == uid, BankPractice.created_at >= since, BankPracticeAnswer.choice.is_not(None))
        .group_by(received)
    )
    total: dict[date, int] = {}
    for day, count in [*papers, *bank]:
        total[day] = total.get(day, 0) + int(count)
    return total
