import uuid
from collections.abc import Sequence
from datetime import datetime
from typing import Any

from sqlalchemy import Boolean, Result, Select, func, literal_column, select, text, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased
from sqlalchemy.sql.dml import ReturningInsert

from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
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


ReportRow = tuple[QuestionReport, str, int, str, int, str | None]


# The open-reports count is a scalar subquery (typed Any); `_rows` turns it into an int.
def _reports() -> Select[QuestionReport, str, int, str, Any, str | None]:
    """Reports, each with its release name, question number and subject, the number of open reports on that
    question, and the username of the staff member who closed it."""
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
    )
    return query


def _rows(rows: Result[QuestionReport, str, int, str, Any, str | None]) -> list[ReportRow]:
    return [(r, release, num, subject, int(count), name) for r, release, num, subject, count, name in rows]


async def listed(session: AsyncSession, status: str | None, limit: int) -> Sequence[ReportRow]:
    """Reports most recently made or replaced first (see `_reports`)."""
    query = _reports().order_by(QuestionReport.updated_at.desc(), QuestionReport.id.desc()).limit(limit)
    if status is not None:
        query = query.where(QuestionReport.status == status)
    return _rows(await session.execute(query))


async def one(session: AsyncSession, report_id: uuid.UUID) -> ReportRow | None:
    rows = _rows(await session.execute(_reports().where(QuestionReport.id == report_id)))
    return rows[0] if rows else None


async def release_bundle(session: AsyncSession, release_id: uuid.UUID) -> dict[str, Any] | None:
    """The bundle of the release the student reported on, as the importer stored it (never edited, Rule A1)."""
    bundle: dict[str, Any] | None = await session.scalar(
        select(QuestionSetRelease.bundle).where(QuestionSetRelease.id == release_id)
    )
    return bundle


async def current_release(session: AsyncSession, note_code: str) -> str | None:
    found: str | None = await session.scalar(
        select(QuestionSet.current_release).where(QuestionSet.note_code == note_code)
    )
    return found


async def answer_counts(
    session: AsyncSession, release_id: uuid.UUID, question_id: str
) -> list[tuple[str | None, str, int]]:
    """(choice, outcome, how many) over every attempt of that release that holds the question."""
    rows = await session.execute(
        select(AttemptAnswer.choice, AttemptAnswer.outcome, func.count())
        .join(Attempt, Attempt.attempt_id == AttemptAnswer.attempt_id)
        .where(Attempt.release_id == release_id, AttemptAnswer.question_id == question_id)
        .group_by(AttemptAnswer.choice, AttemptAnswer.outcome)
    )
    return [(choice, outcome, int(n)) for choice, outcome, n in rows.all()]
