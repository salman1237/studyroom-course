"""Attempt storage. Writes only through `insert_attempt` (insert-or-ignore on attempt_id, Rule D6)."""

import uuid
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.learners.models import Learner


async def ensure_learner(session: AsyncSession, uid: str, username: str | None) -> None:
    """The learner row the attempt FK needs. `current_learner` upserts it on a cache miss only; a cached identity
    whose row is gone (e.g. a reset DB) must not turn a submit into a 500."""
    await session.execute(insert(Learner).values(uid=uid, username=username).on_conflict_do_nothing())


async def get_attempt(session: AsyncSession, attempt_id: uuid.UUID) -> Attempt | None:
    return await session.get(Attempt, attempt_id, populate_existing=True)


async def get_release(session: AsyncSession, note_code: str, release: str) -> QuestionSetRelease | None:
    return await session.scalar(
        select(QuestionSetRelease).where(
            QuestionSetRelease.note_code == note_code, QuestionSetRelease.release == release
        )
    )


async def set_exists(session: AsyncSession, note_code: str) -> bool:
    return await session.get(QuestionSet, note_code) is not None


async def release_name(session: AsyncSession, release_id: uuid.UUID) -> str:
    name = await session.scalar(select(QuestionSetRelease.release).where(QuestionSetRelease.id == release_id))
    if name is None:  # the composite FK makes this impossible
        raise LookupError(f"release {release_id} of a stored attempt is missing")
    return name


async def subject_orders(session: AsyncSession, release_ids: set[uuid.UUID]) -> dict[uuid.UUID, list[str]]:
    """Each release's subjects in paper order (by their first question). JSONB does not keep `by_subject`'s key order
    (content review), and the app lists subjects in the order it gets them."""
    if not release_ids:
        return {}
    rows = await session.execute(
        select(Question.release_id, Question.subject_id, func.min(Question.num).label("first"))
        .where(Question.release_id.in_(release_ids))
        .group_by(Question.release_id, Question.subject_id)
        .order_by(Question.release_id, "first")
    )
    orders: dict[uuid.UUID, list[str]] = {}
    for release_id, subject, _first in rows:
        orders.setdefault(release_id, []).append(subject)
    return orders


async def questions(session: AsyncSession, release_id: uuid.UUID) -> list[Question]:
    rows = await session.scalars(select(Question).where(Question.release_id == release_id).order_by(Question.num))
    return list(rows)


async def insert_attempt(session: AsyncSession, values: dict[str, Any], answers: list[dict[str, Any]]) -> bool:
    """Insert the attempt and its answers; False (nothing written) when the attempt_id already exists."""
    inserted = await session.scalar(
        insert(Attempt)
        .values(**values)
        .on_conflict_do_nothing(index_elements=[Attempt.attempt_id])
        .returning(Attempt.attempt_id)
    )
    if inserted is None:
        return False
    if answers:
        await session.execute(insert(AttemptAnswer).values(answers))
    return True


async def answers_with_num(session: AsyncSession, attempt: Attempt) -> list[tuple[AttemptAnswer, int]]:
    rows = await session.execute(
        select(AttemptAnswer, Question.num)
        .join(Question, (Question.release_id == attempt.release_id) & (Question.id == AttemptAnswer.question_id))
        .where(AttemptAnswer.attempt_id == attempt.attempt_id)
        .order_by(Question.num)
    )
    return [(answer, num) for answer, num in rows]


async def list_attempts(
    session: AsyncSession, uid: str, *, course_id: str | None, note_code: str | None, offset: int, limit: int
) -> tuple[list[tuple[Attempt, str, str]], int]:
    where = [Attempt.uid == uid]
    if note_code is not None:
        where.append(Attempt.note_code == note_code)
    if course_id is not None:
        where.append(Attempt.note_code.in_(select(QuestionSet.note_code).where(QuestionSet.course_id == course_id)))
    total = await session.scalar(select(func.count()).select_from(Attempt).where(*where))
    rows = await session.execute(
        select(Attempt, QuestionSetRelease.release, QuestionSet.course_id)
        .join(QuestionSetRelease, QuestionSetRelease.id == Attempt.release_id)
        .join(QuestionSet, QuestionSet.note_code == Attempt.note_code)
        .where(*where)
        .order_by(Attempt.submitted_at.desc(), Attempt.attempt_id)
        .offset(offset)
        .limit(limit)
    )
    return [(attempt, release, course) for attempt, release, course in rows], int(total or 0)
