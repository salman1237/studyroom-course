"""Students in the console (F085): queries over learner rows and their stored attempts, and the counts taken just
before an admin deletes a student's course data. The delete itself reuses the privacy module's statements (F060), so
it removes exactly what DELETE /api/v1/me removes."""

import uuid
from dataclasses import dataclass
from datetime import datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import Select, exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import MODES, Attempt
from app.modules.content.models import QuestionSet, QuestionSetRelease
from app.modules.corrections.models import AttemptCorrection
from app.modules.courses.models import Course
from app.modules.learners.models import Learner, LearnerDeletion
from app.modules.ranked.models import RankedAttempt
from app.modules.reports.models import QuestionReport


@dataclass(frozen=True)
class StudentRow:
    uid: str
    username: str | None
    first_seen_at: datetime
    last_seen_at: datetime
    by_mode: dict[str, int]
    course_ids: list[str]


@dataclass(frozen=True)
class AttemptRow:
    attempt_id: uuid.UUID
    note_code: str
    release: str
    course_id: str
    mode: str
    started_at: datetime
    submitted_at: datetime
    mark: Decimal | None
    percent: Decimal | None
    counts: dict[str, Any]
    corrected: bool


@dataclass(frozen=True)
class DeletionCounts:
    attempts: int
    reports: int
    ranked: int


def like_pattern(q: str) -> str:
    """`q` anywhere in the text, its `%`, `_` and `\\` taken literally (with `escape="\\"`)."""
    return f"%{q.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_')}%"


def _learners(q: str | None, staff: frozenset[str]) -> Select[Learner]:
    query = select(Learner)
    if staff:
        query = query.where(Learner.uid.not_in(staff))
    if q:
        # a username containing q, or exactly the uid (what a deletion request or another admin may hand over)
        query = query.where(or_(Learner.username.ilike(like_pattern(q), escape="\\"), Learner.uid == q))
    return query


async def students(
    session: AsyncSession, q: str | None, staff: frozenset[str], offset: int, limit: int
) -> tuple[list[StudentRow], int]:
    """Learners (not staff), most recently seen first, with their attempts per mode and the courses they took."""
    query = _learners(q, staff)
    total = int(await session.scalar(select(func.count()).select_from(query.subquery())) or 0)
    learners = list(
        await session.scalars(query.order_by(Learner.last_seen_at.desc(), Learner.uid).offset(offset).limit(limit))
    )
    uids = [learner.uid for learner in learners]
    by_mode = await _modes(session, uids)
    courses = await _courses(session, uids)
    return [
        StudentRow(
            uid=learner.uid,
            username=learner.username,
            first_seen_at=learner.first_seen_at,
            last_seen_at=learner.last_seen_at,
            by_mode=by_mode.get(learner.uid, {}),
            course_ids=courses.get(learner.uid, []),
        )
        for learner in learners
    ], total


async def student_row(session: AsyncSession, learner: Learner) -> StudentRow:
    """One learner's row of the list (their attempts per mode and courses)."""
    by_mode = await _modes(session, [learner.uid])
    courses = await _courses(session, [learner.uid])
    return StudentRow(
        uid=learner.uid,
        username=learner.username,
        first_seen_at=learner.first_seen_at,
        last_seen_at=learner.last_seen_at,
        by_mode=by_mode.get(learner.uid, {}),
        course_ids=courses.get(learner.uid, []),
    )


async def _modes(session: AsyncSession, uids: list[str]) -> dict[str, dict[str, int]]:
    if not uids:
        return {}
    rows = await session.execute(
        select(Attempt.uid, Attempt.mode, func.count()).where(Attempt.uid.in_(uids)).group_by(Attempt.uid, Attempt.mode)
    )
    out: dict[str, dict[str, int]] = {}
    for uid, mode, count in rows:
        out.setdefault(uid, dict.fromkeys(MODES, 0))[mode] = int(count)
    return out


async def _courses(session: AsyncSession, uids: list[str]) -> dict[str, list[str]]:
    """The courses of each learner's attempts (hidden papers too: their attempts still count, D-026), by id."""
    if not uids:
        return {}
    rows = await session.execute(
        select(Attempt.uid, QuestionSet.course_id)
        .join(QuestionSet, QuestionSet.note_code == Attempt.note_code)
        .where(Attempt.uid.in_(uids))
        .distinct()
        .order_by(Attempt.uid, QuestionSet.course_id)
    )
    out: dict[str, list[str]] = {}
    for uid, course_id in rows:
        out.setdefault(uid, []).append(course_id)
    return out


async def learner(session: AsyncSession, uid: str) -> Learner | None:
    return await session.scalar(select(Learner).where(Learner.uid == uid))


async def courses(session: AsyncSession, course_ids: list[str]) -> dict[str, Course]:
    if not course_ids:
        return {}
    found = await session.scalars(select(Course).where(Course.id.in_(course_ids)))
    return {course.id: course for course in found}


async def recent_attempts(session: AsyncSession, uid: str, limit: int) -> list[AttemptRow]:
    """The learner's attempts, newest handed in first, each with its release and whether it was ever re-graded."""
    corrected = exists().where(AttemptCorrection.attempt_id == Attempt.attempt_id)
    rows = await session.execute(
        select(Attempt, QuestionSetRelease.release, QuestionSet.course_id, corrected)
        .join(QuestionSetRelease, QuestionSetRelease.id == Attempt.release_id)
        .join(QuestionSet, QuestionSet.note_code == Attempt.note_code)
        .where(Attempt.uid == uid)
        .order_by(Attempt.submitted_at.desc(), Attempt.attempt_id)
        .limit(limit)
    )
    return [
        AttemptRow(
            attempt_id=attempt.attempt_id,
            note_code=attempt.note_code,
            release=release,
            course_id=course_id,
            mode=attempt.mode,
            started_at=attempt.started_at,
            submitted_at=attempt.submitted_at,
            mark=attempt.mark,
            percent=attempt.percent,
            counts=attempt.counts if isinstance(attempt.counts, dict) else {},
            corrected=bool(was_corrected),
        )
        for attempt, release, course_id, was_corrected in rows
    ]


async def report_counts(session: AsyncSession, uid: str) -> tuple[int, int]:
    """The learner's question reports: (open, all)."""
    row = (
        await session.execute(
            select(func.count().filter(QuestionReport.status == "open"), func.count()).where(QuestionReport.uid == uid)
        )
    ).one()
    return int(row[0]), int(row[1])


async def ranked_count(session: AsyncSession, uid: str) -> int:
    return int(await session.scalar(select(func.count()).where(RankedAttempt.uid == uid)) or 0)


async def deletion_counts(session: AsyncSession, uid: str) -> DeletionCounts:
    """What deleting [uid]'s course data removes, counted under the learner row's lock (taken by the caller)."""
    attempts = int(await session.scalar(select(func.count()).where(Attempt.uid == uid)) or 0)
    _, reports = await report_counts(session, uid)
    return DeletionCounts(attempts=attempts, reports=reports, ranked=await ranked_count(session, uid))


def record_deletion(
    session: AsyncSession, uid_hash: str, by_uid: str, by_username: str | None, counts: DeletionCounts
) -> LearnerDeletion:
    row = LearnerDeletion(
        uid_hash=uid_hash,
        by_uid=by_uid,
        by_username=by_username,
        attempts=counts.attempts,
        reports=counts.reports,
        ranked=counts.ranked,
    )
    session.add(row)
    return row


async def deletions(session: AsyncSession, offset: int, limit: int) -> tuple[list[LearnerDeletion], int]:
    total = int(await session.scalar(select(func.count()).select_from(LearnerDeletion)) or 0)
    rows = await session.scalars(
        select(LearnerDeletion).order_by(LearnerDeletion.at.desc(), LearnerDeletion.id).offset(offset).limit(limit)
    )
    return list(rows), total
