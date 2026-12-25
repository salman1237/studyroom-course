import uuid
from collections.abc import Sequence
from datetime import datetime

from sqlalchemy import Boolean, func, literal_column, select, text, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased
from sqlalchemy.sql.dml import ReturningInsert

from app.modules.content.models import Question, QuestionSetRelease
from app.modules.learners.models import Learner
from app.modules.reports.models import QuestionReport


async def release_with_question(
    session: AsyncSession, note_code: str, release: str, question_id: str
) -> uuid.UUID | None:
    """The id of [note_code]'s release [release], if it has the question [question_id]."""
    found: uuid.UUID | None = await session.scalar(
        select(QuestionSetRelease.id)
        .join(Question, Question.release_id == QuestionSetRelease.id)
        .where(
            QuestionSetRelease.note_code == note_code,
            QuestionSetRelease.release == release,
            Question.id == question_id,
        )
    )
    return found


async def upsert_open(
    session: AsyncSession,
    *,
    uid: str,
    note_code: str,
    release_id: uuid.UUID,
    question_id: str,
    reason: str,
    note: str | None,
    at: datetime,
) -> tuple[uuid.UUID, datetime, bool]:
    """Adds [uid]'s open report on that question, or replaces the reason, note and release of the one already open
    (one statement, so two taps at once leave one report). Returns its id, when it was first made, and whether it is
    new."""
    statement: ReturningInsert[uuid.UUID, datetime, bool] = (
        insert(QuestionReport)
        .values(
            uid=uid,
            note_code=note_code,
            release_id=release_id,
            question_id=question_id,
            reason=reason,
            note=note,
            created_at=at,
            updated_at=at,
        )
        .on_conflict_do_update(
            index_elements=["uid", "note_code", "question_id"],
            index_where=text("status = 'open'"),
            set_={"reason": reason, "note": note, "release_id": release_id, "updated_at": at},
        )
        # PostgreSQL: a row the statement inserted has `xmax = 0`; one it updated has the updating transaction's id.
        # Not in the SQL standard, but stable in PostgreSQL for this use; the 201-then-200 test would catch a change.
        .returning(QuestionReport.id, QuestionReport.created_at, literal_column("xmax = 0", Boolean))
    )
    row = (await session.execute(statement)).one()
    report_id: uuid.UUID = row[0]
    created_at: datetime = row[1]
    inserted = bool(row[2])
    return report_id, created_at, inserted


async def mark_done(session: AsyncSession, report_id: uuid.UUID, by_uid: str, at: datetime) -> bool:
    """Closes the report if it is open; True if the report exists (closed now or before)."""
    await session.execute(
        update(QuestionReport)
        .where(QuestionReport.id == report_id, QuestionReport.status == "open")
        .values(status="done", done_by=by_uid, done_at=at)
    )
    return await session.scalar(select(QuestionReport.id).where(QuestionReport.id == report_id)) is not None


async def listed(
    session: AsyncSession, status: str | None, limit: int
) -> Sequence[tuple[QuestionReport, str, int, str, int, str | None]]:
    """Reports most recently made or replaced first, each with its release name, question number and subject, the
    number of open reports on that question, and the username of the staff member who closed it."""
    other = aliased(QuestionReport)
    reporters = (
        select(func.count())
        .where(
            other.note_code == QuestionReport.note_code,
            other.question_id == QuestionReport.question_id,
            other.status == "open",
        )
        .scalar_subquery()
    )
    query = (
        select(
            QuestionReport,
            QuestionSetRelease.release,
            Question.num,
            Question.subject_id,
            reporters,
            Learner.username,
        )
        .join(QuestionSetRelease, QuestionSetRelease.id == QuestionReport.release_id)
        .join(
            Question, (Question.release_id == QuestionReport.release_id) & (Question.id == QuestionReport.question_id)
        )
        .outerjoin(Learner, Learner.uid == QuestionReport.done_by)
        .order_by(QuestionReport.updated_at.desc(), QuestionReport.id.desc())
        .limit(limit)
    )
    if status is not None:
        query = query.where(QuestionReport.status == status)
    return [
        (r, release, num, subject, int(count), name)
        for r, release, num, subject, count, name in await session.execute(query)
    ]
