"""Question reports (FR-5.5, F061, Q-07). A student reports one question of the release they saw, with a reason and
an optional note; staff on the admin list read the reports and close them. Nothing here changes a question: a fix
comes only from the importer (Rule A1, docs/Content_Pipeline.md §8). Logged without uid, username, token or note."""

import uuid
from datetime import UTC, datetime
from typing import Annotated, Any, Literal

import structlog
from fastapi import Depends
from pydantic import ValidationError
from sqlalchemy.exc import IntegrityError, InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.importer.bundle import BundleQuestion, Rich
from app.modules.attempts import repo as attempts_repo
from app.modules.auth.service import CurrentLearner
from app.modules.reports import repo
from app.modules.reports.schemas import (
    AdminReport,
    AdminReportDetail,
    AdminReportList,
    AnswerCounts,
    ReportedField,
    ReportedOption,
    ReportedQuestion,
    ReportIn,
    ReportOut,
    Status,
)

log = structlog.get_logger()
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)
_LEARNER_FK = "fk_question_report_uid_learner"


class QuestionNotFoundError(AppError):
    status_code = 404
    code = "question_not_found"


class ReportNotFoundError(AppError):
    status_code = 404
    code = "report_not_found"


CHOICES: tuple[Literal["A", "B", "C", "D", "E"], ...] = ("A", "B", "C", "D", "E")  # E: a five-option question


class ReportedQuestionMissingError(AppError):
    """The report's question isn't in its release's bundle: the stored content is inconsistent (never expected)."""

    status_code = 500
    code = "reported_question_missing"


class ReportedQuestionInvalidError(AppError):
    """The stored question doesn't match the bundle schema: shown as an error, never filled in with guesses."""

    status_code = 500
    code = "reported_question_invalid"


def _field(rich: Rich) -> ReportedField:
    return ReportedField(html=rich.html, latex_ok=rich.latex_ok)


def _question(entry: dict[str, Any]) -> ReportedQuestion:
    """The stored question as the importer wrote it, checked against the bundle schema (app/importer/bundle.py) so
    nothing is ever made up: a question that doesn't match is an error. Held wins over bonus (Exam_Engine_Spec §2):
    a held question with a bonus reason is never scored, so it isn't shown as a bonus."""
    try:
        q = BundleQuestion.model_validate(entry)
    except ValidationError:
        raise ReportedQuestionInvalidError("The reported question doesn't match the bundle schema.") from None
    options = {"A": q.options.A, "B": q.options.B, "C": q.options.C, "D": q.options.D, "E": q.options.E}
    return ReportedQuestion(
        id=q.id,
        num=q.num,
        subject=q.subject,
        stem=_field(q.stem),
        svg=q.svg,
        options=[
            ReportedOption(letter=letter, field=_field(field))
            for letter in CHOICES
            if (field := options[letter]) is not None  # E only on a five-option question (F105)
        ],
        answer=q.answer,
        explanation=_field(q.explanation) if q.explanation is not None else None,
        held=q.held or q.not_scored is not None,  # F106: shown but never scored, as course-service grades it
        bonus=q.bonus_reason is not None and not q.held and q.not_scored is None,
        bonus_reason=q.bonus_reason,
    )


def _counts(rows: list[tuple[str | None, str, int]], letters: list[str]) -> AnswerCounts:
    picked = dict.fromkeys(letters, 0)  # the question's own options (E on a five-option one, F105)
    blank = right = wrong = total = 0
    for choice, outcome, n in rows:
        total += n
        if choice in picked:
            picked[choice] += n
        else:
            blank += n
        right += n if outcome == "right" else 0
        wrong += n if outcome == "wrong" else 0
    return AnswerCounts(attempts=total, picked=picked, blank=blank, right=right, wrong=wrong)


def _admin_report(row: repo.ReportRow) -> AdminReport:
    r, release, num, subject, reporters, done_by = row
    return AdminReport(
        report_id=r.id,
        note_code=r.note_code,
        release=release,
        question_id=r.question_id,
        num=num,
        subject_id=subject,
        reason=r.reason,  # CHECK reason_known; pydantic validates
        note=r.note,
        status=r.status,  # CHECK status_known
        created_at=r.created_at,
        updated_at=r.updated_at,
        reporters=reporters,
        done_by_username=done_by,
        done_at=r.done_at,
    )


class ReportService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    async def report(self, learner: CurrentLearner, body: ReportIn) -> tuple[ReportOut, bool]:
        """The stored report and whether it is new (False: the learner's open report on it was replaced).

        A learner row deleted between `ensure_learner` and the insert (DELETE /api/v1/me at the same moment) fails the
        foreign key: rolled back and tried once more, which makes the row again; failing twice is 503."""
        try:
            return await self._report(learner, body)
        except IntegrityError as exc:
            await self._session.rollback()
            if _LEARNER_FK not in str(exc.orig):
                raise  # any other constraint is a bug: a 500, never hidden as "try again"
        try:
            return await self._report(learner, body)
        except IntegrityError:
            await self._session.rollback()
            raise DatabaseUnavailableError("The report could not be stored; try again shortly.") from None

    async def _report(self, learner: CurrentLearner, body: ReportIn) -> tuple[ReportOut, bool]:
        try:
            release_id = await repo.release_with_question(self._session, body.note_code, body.release, body.question_id)
            if release_id is None:
                raise QuestionNotFoundError(
                    f"No question {body.question_id} in release {body.release} of {body.note_code}."
                )
            await attempts_repo.ensure_learner(self._session, learner.uid, learner.username)
            report_id, created_at, new = await repo.upsert_open(
                self._session,
                uid=learner.uid,
                note_code=body.note_code,
                release_id=release_id,
                question_id=body.question_id,
                reason=body.reason,
                note=body.note,
                at=datetime.now(UTC),
            )
            await self._session.commit()
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        log.info(
            "question_reported", note_code=body.note_code, question_id=body.question_id, reason=body.reason, new=new
        )
        return ReportOut(report_id=report_id, status="open", created_at=created_at), new

    async def listed(self, status: Status | None, limit: int) -> AdminReportList:
        try:
            found = await repo.listed(self._session, status, limit)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        return AdminReportList(items=[_admin_report(row) for row in found])

    async def detail(self, report_id: uuid.UUID) -> AdminReportDetail:
        """One report with the question exactly as imported in the release the student saw (key included) and how
        the attempts of that release answered it. Never who reported."""
        try:
            row = await repo.one(self._session, report_id)
            if row is None:
                raise ReportNotFoundError(f"No report {report_id}.")
            report = row[0]
            bundle = await repo.release_bundle(self._session, report.release_id)
            current = await repo.current_release(self._session, report.note_code)
            counts = await repo.answer_counts(self._session, report.release_id, report.question_id)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        questions = bundle.get("questions") if isinstance(bundle, dict) else None
        entry = next(
            (q for q in questions or [] if isinstance(q, dict) and str(q.get("id")) == report.question_id), None
        )
        if entry is None:
            raise ReportedQuestionMissingError("The reported question is missing from its release.")
        question = _question(entry)
        return AdminReportDetail(
            report=_admin_report(row),
            current_release=current,
            question=question,
            answers=_counts(counts, [o.letter for o in question.options]),
        )

    async def done(self, staff: CurrentLearner, report_id: uuid.UUID) -> None:
        """Closes the report; closing it again changes nothing (the first who and when stay)."""
        try:
            found = await repo.mark_done(self._session, report_id, staff.uid, datetime.now(UTC))
            await self._session.commit()
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        if not found:
            raise ReportNotFoundError(f"No report {report_id}.")
        log.info("question_report_closed", report_id=str(report_id))


def get_report_service(session: SessionDep) -> ReportService:
    return ReportService(session)


ReportServiceDep = Annotated[ReportService, Depends(get_report_service)]
