"""Progress queries over one learner's stored attempts in one course (FR-7.1: every number from stored attempts)."""

import uuid
from dataclasses import dataclass
from datetime import datetime
from decimal import Decimal

from sqlalchemy import Select, and_, case, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import SCORED_MODES, Attempt, AttemptAnswer
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.repo import visible_sets


@dataclass(frozen=True)
class MockRow:
    attempt_id: uuid.UUID
    note_code: str
    release: str
    mark: Decimal
    percent: Decimal
    submitted_at: datetime


def _course_sets(course_id: str) -> Select[str]:
    # every set of the course, hidden ones too: an attempt taken offline still counts (D-026)
    return select(QuestionSet.note_code).where(QuestionSet.course_id == course_id)


async def mocks(session: AsyncSession, uid: str, course_id: str) -> list[MockRow]:
    """This learner's mocks in the course, oldest submitted first."""
    rows = await session.execute(
        select(Attempt, QuestionSetRelease.release)
        .join(QuestionSetRelease, QuestionSetRelease.id == Attempt.release_id)
        .where(Attempt.uid == uid, Attempt.mode.in_(SCORED_MODES), Attempt.note_code.in_(_course_sets(course_id)))
        .order_by(Attempt.submitted_at, Attempt.attempt_id)
    )
    out = []
    for attempt, release in rows:
        if attempt.mark is None or attempt.percent is None:  # CHECK mark_only_for_mock makes this impossible
            raise LookupError(f"mock {attempt.attempt_id} has no mark")
        out.append(
            MockRow(attempt.attempt_id, attempt.note_code, release, attempt.mark, attempt.percent, attempt.submitted_at)
        )
    return out


async def subject_counts(session: AsyncSession, uid: str, course_id: str) -> list[tuple[str, int, int]]:
    """(subject, right, wrong) over every answer in every mode; held and blank answers are not counted."""
    right = func.count().filter(AttemptAnswer.outcome == "right")
    wrong = func.count().filter(AttemptAnswer.outcome == "wrong")
    rows = await session.execute(
        select(Question.subject_id, right, wrong)
        .select_from(AttemptAnswer)
        .join(Attempt, Attempt.attempt_id == AttemptAnswer.attempt_id)
        .join(Question, and_(Question.release_id == Attempt.release_id, Question.id == AttemptAnswer.question_id))
        .where(
            Attempt.uid == uid,
            Attempt.note_code.in_(_course_sets(course_id)),
            AttemptAnswer.outcome.in_(("right", "wrong")),
        )
        .group_by(Question.subject_id)
        .order_by(Question.subject_id)
    )
    return [(subject, int(r), int(w)) for subject, r, w in rows]


async def coverage(session: AsyncSession, uid: str, course_id: str) -> tuple[int, int]:
    """(answered right at least once, scorable questions) over the course's current releases (Exam_Engine_Spec §6).

    Scorable = not held and not bonus only (a bonus question without an answer key can never be answered right, Q-14,
    F078). A question counts when this learner answered it right in any attempt on that set (any
    release: question ids are the source's and stay the same across releases)."""
    visible = visible_sets().where(QuestionSet.course_id == course_id).subquery()
    scorable = (
        select(Question.id, visible.c.note_code)
        .join(visible, visible.c.release_id == Question.release_id)
        .where(Question.held.is_(False), ~and_(Question.bonus, Question.answer.is_(None)))
        .subquery()
    )
    total = await session.scalar(select(func.count()).select_from(scorable))
    covered = (
        select(scorable.c.note_code, scorable.c.id)
        .distinct()  # one per (set, question): two sets may share a source question id
        .select_from(scorable)
        .join(AttemptAnswer, AttemptAnswer.question_id == scorable.c.id)
        .join(
            Attempt,
            and_(
                Attempt.attempt_id == AttemptAnswer.attempt_id,
                Attempt.note_code == scorable.c.note_code,
                Attempt.uid == uid,
            ),
        )
        .where(AttemptAnswer.outcome == "right")
        .subquery()
    )
    right = await session.scalar(select(func.count()).select_from(covered))
    return int(right or 0), int(total or 0)


async def seconds_between(
    session: AsyncSession, uid: str, course_id: str, since: datetime, until: datetime, untimed_cap: int
) -> int:
    """Time studied in attempts submitted in [since, until]. A mock's time is already capped at its duration (D-026);
    an untimed practice/drill counts at most `untimed_cap` seconds. A submitted_at after `until` (a phone clock set
    ahead) is not counted."""
    seconds = case(
        (Attempt.mode.in_(SCORED_MODES), Attempt.time_taken_seconds),
        else_=func.least(Attempt.time_taken_seconds, untimed_cap),
    )
    total = await session.scalar(
        select(func.coalesce(func.sum(seconds), 0)).where(
            Attempt.uid == uid,
            Attempt.note_code.in_(_course_sets(course_id)),
            Attempt.submitted_at >= since,
            Attempt.submitted_at <= until,
        )
    )
    return int(total or 0)
