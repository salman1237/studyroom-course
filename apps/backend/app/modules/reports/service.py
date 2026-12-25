"""Question reports (FR-5.5, F061, Q-07). A student reports one question of the release they saw, with a reason and
an optional note; staff on the admin list read the reports and close them. Nothing here changes a question: a fix
comes only from the importer (Rule A1, docs/Content_Pipeline.md §8). Logged without uid, username, token or note."""

import uuid
from datetime import UTC, datetime
from typing import Annotated

import structlog
from fastapi import Depends
from sqlalchemy.exc import IntegrityError, InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.modules.attempts import repo as attempts_repo
from app.modules.auth.service import CurrentLearner
from app.modules.reports import repo
from app.modules.reports.schemas import AdminReport, AdminReportList, ReportIn, ReportOut, Status

log = structlog.get_logger()
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)
_LEARNER_FK = "fk_question_report_uid_learner"


class QuestionNotFoundError(AppError):
    status_code = 404
    code = "question_not_found"


class ReportNotFoundError(AppError):
    status_code = 404
    code = "report_not_found"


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
        return AdminReportList(
            items=[
                AdminReport(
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
                for r, release, num, subject, reporters, done_by in found
            ]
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
