"""Storage for corrections (F052): the attempts a new release can re-grade, and the correction rows."""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.content.models import QuestionSet, QuestionSetRelease
from app.modules.corrections.models import AttemptCorrection


async def current_release(session: AsyncSession, note_code: str) -> QuestionSetRelease | None:
    return await session.scalar(
        select(QuestionSetRelease)
        .join(QuestionSet, QuestionSet.note_code == QuestionSetRelease.note_code)
        .where(QuestionSet.note_code == note_code, QuestionSetRelease.release == QuestionSet.current_release)
    )


async def release(session: AsyncSession, release_id: uuid.UUID) -> QuestionSetRelease:
    return await session.get_one(QuestionSetRelease, release_id)


async def attempts_on_other_releases(session: AsyncSession, note_code: str, release_id: uuid.UUID) -> list[Attempt]:
    """The set's attempts not graded on `release_id`, locked for the re-grade (a concurrent submit of the same attempt
    can't interleave)."""
    rows = await session.scalars(
        select(Attempt)
        .where(Attempt.note_code == note_code, Attempt.release_id != release_id)
        .order_by(Attempt.submitted_at, Attempt.attempt_id)
        .with_for_update()
    )
    return list(rows)


async def answers(session: AsyncSession, attempt_id: uuid.UUID) -> list[AttemptAnswer]:
    rows = await session.scalars(select(AttemptAnswer).where(AttemptAnswer.attempt_id == attempt_id))
    return list(rows)


async def set_outcomes(session: AsyncSession, attempt_id: uuid.UUID, outcomes: dict[str, str]) -> None:
    for question_id, outcome in outcomes.items():
        await session.execute(
            update(AttemptAnswer)
            .where(AttemptAnswer.attempt_id == attempt_id, AttemptAnswer.question_id == question_id)
            .values(outcome=outcome)
        )


async def add_correction(session: AsyncSession, values: dict[str, Any]) -> None:
    session.add(AttemptCorrection(**values))
    await session.flush()


async def unseen(
    session: AsyncSession, uid: str, course_id: str | None, limit: int
) -> list[tuple[AttemptCorrection, Attempt, str, str, str]]:
    """(correction, attempt, course id, from release, to release) of my unseen corrections, newest first."""
    from_release = QuestionSetRelease.__table__.alias("from_release")
    to_release = QuestionSetRelease.__table__.alias("to_release")
    query = (
        select(AttemptCorrection, Attempt, QuestionSet.course_id, from_release.c.release, to_release.c.release)
        .join(Attempt, Attempt.attempt_id == AttemptCorrection.attempt_id)
        .join(QuestionSet, QuestionSet.note_code == Attempt.note_code)
        .join(from_release, from_release.c.id == AttemptCorrection.from_release_id)
        .join(to_release, to_release.c.id == AttemptCorrection.to_release_id)
        .where(Attempt.uid == uid, AttemptCorrection.seen_at.is_(None))
        .order_by(AttemptCorrection.created_at.desc(), AttemptCorrection.id)
        .limit(limit)
    )
    if course_id is not None:
        query = query.where(QuestionSet.course_id == course_id)
    return [(c, a, course, old, new) for c, a, course, old, new in await session.execute(query)]


async def mark_seen(session: AsyncSession, uid: str, correction_id: uuid.UUID, now: datetime) -> bool:
    """False when there is no such correction of mine (someone else's is "not found")."""
    mine = select(Attempt.attempt_id).where(Attempt.uid == uid)
    found = await session.scalar(
        update(AttemptCorrection)
        .where(AttemptCorrection.id == correction_id, AttemptCorrection.attempt_id.in_(mine))
        .values(seen_at=func.coalesce(AttemptCorrection.seen_at, now))  # the first time counts; a repeat is a no-op
        .returning(AttemptCorrection.id)
    )
    return found is not None


async def corrected_attempt_ids(session: AsyncSession, attempt_ids: set[uuid.UUID]) -> set[uuid.UUID]:
    if not attempt_ids:
        return set()
    rows = await session.scalars(
        select(AttemptCorrection.attempt_id).where(AttemptCorrection.attempt_id.in_(attempt_ids)).distinct()
    )
    return set(rows)
