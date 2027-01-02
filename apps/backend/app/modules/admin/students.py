"""Students in the console (F085): search by username, one student's courses, attempts and progress, and an admin's
deletion of a student's course data on a deletion request.

course-service knows a student only by Campus365 uid and username (Rule B2): no email, name or phone, here or in the
logs. Progress is the same `ProgressService` the student's app reads, so the console shows the numbers the student
sees. The deletion removes exactly what DELETE /api/v1/me removes (F060: attempts with their answers and corrections,
then the learner row, whose reports and ranked mocks go with it by cascade), in one transaction under the learner
row's lock, and records who did it, when and how much went (`learner_deletion`, keeping only the student's uid hash).
"""

import contextlib
from typing import Annotated, NoReturn

import structlog
from fastapi import Depends, Request
from sqlalchemy.exc import IntegrityError, InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.domain.readiness import ReadinessRules
from app.modules.admin import students_repo as repo
from app.modules.admin.schemas import (
    AdminLabel,
    AttemptCounts,
    AttemptsByMode,
    DeletionPage,
    DeletionRecord,
    StudentAttempt,
    StudentCourseProgress,
    StudentCourseRef,
    StudentDetail,
    StudentItem,
    StudentPage,
    StudentReports,
)
from app.modules.attempts.models import MODES
from app.modules.auth.service import CurrentLearner, uid_hash
from app.modules.courses.models import Course
from app.modules.learners.models import LearnerDeletion
from app.modules.performance.service import PerformanceService
from app.modules.privacy import repo as privacy_repo
from app.modules.progress.service import CourseNotFoundError, ProgressService

log = structlog.get_logger()

RECENT_ATTEMPTS = 20
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)
# A row written by a request racing the delete despite the lock: nothing was deleted (rolled back); trying again is
# safe and finishes it (as in F060).
_RETRYABLE = (*_DB_DOWN, IntegrityError)


class StudentNotFoundError(AppError):
    status_code = 404
    code = "student_not_found"


class ConfirmationMismatchError(AppError):
    status_code = 422
    code = "confirmation_mismatch"


def _by_mode(counts: dict[str, int]) -> AttemptsByMode:
    return AttemptsByMode(**{mode: counts.get(mode, 0) for mode in MODES})


def _ref(course_id: str, courses: dict[str, Course]) -> StudentCourseRef:
    course = courses.get(course_id)
    title = None if course is None else AdminLabel(en=course.title_en, bn=course.title_bn)
    return StudentCourseRef(id=course_id, title=title)


def _count(counts: dict[str, object], key: str) -> int:
    value = counts.get(key)
    return value if isinstance(value, int) and not isinstance(value, bool) else 0


def _attempt(row: repo.AttemptRow) -> StudentAttempt:
    return StudentAttempt(
        attempt_id=row.attempt_id,
        note_code=row.note_code,
        release=row.release,
        course_id=row.course_id,
        mode=row.mode,
        started_at=row.started_at,
        submitted_at=row.submitted_at,
        mark=None if row.mark is None else format(row.mark, "f"),
        percent=None if row.percent is None else format(row.percent, "f"),
        counts=AttemptCounts(**{k: _count(row.counts, k) for k in ("right", "wrong", "blank", "bonus", "held")}),
        corrected=row.corrected,
    )


def _record(row: LearnerDeletion) -> DeletionRecord:
    return DeletionRecord(
        id=row.id,
        uid_hash=row.uid_hash,
        by_uid=row.by_uid,
        by_username=row.by_username,
        at=row.at,
        attempts=row.attempts,
        reports=row.reports,
        ranked=row.ranked,
    )


def confirmation_for(uid: str, username: str | None) -> str:
    """What the admin must type: the username as stored, or the uid when the student has none."""
    return username if username else uid


class StudentsService:
    def __init__(self, session: AsyncSession, rules: ReadinessRules, staff: frozenset[str] = frozenset()) -> None:
        self._session = session
        self._rules = rules
        self._staff = staff  # console admins and guide editors: left out of the list, as in the overview's count

    async def students(self, q: str | None, page: int, per_page: int) -> StudentPage:
        query = (q or "").strip() or None
        try:
            rows, total = await repo.students(self._session, query, self._staff, (page - 1) * per_page, per_page)
            courses = await repo.courses(self._session, sorted({c for row in rows for c in row.course_ids}))
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        return StudentPage(
            items=[
                StudentItem(
                    uid=row.uid,
                    username=row.username,
                    first_seen_at=row.first_seen_at,
                    last_seen_at=row.last_seen_at,
                    attempts=_by_mode(row.by_mode),
                    courses=[_ref(c, courses) for c in row.course_ids],
                )
                for row in rows
            ],
            page=page,
            per_page=per_page,
            total=total,
        )

    async def student(self, uid: str) -> StudentDetail:
        try:
            learner = await repo.learner(self._session, uid)
            if learner is None:
                raise StudentNotFoundError("No student with this uid.")
            row = await repo.student_row(self._session, learner)
            courses = await repo.courses(self._session, row.course_ids)
            recent = await repo.recent_attempts(self._session, uid, RECENT_ATTEMPTS)
            open_reports, all_reports = await repo.report_counts(self._session, uid)
            ranked = await repo.ranked_count(self._session, uid)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        progress = ProgressService(self._session, self._rules)
        who = CurrentLearner(uid=learner.uid, username=learner.username)
        by_course = []
        for course_id in row.course_ids:
            try:
                shown = await progress.progress(who, course_id)
            except CourseNotFoundError:  # no longer offered (inactive or gone): its attempts still list below
                shown = None
            by_course.append(StudentCourseProgress(course=_ref(course_id, courses), progress=shown))
        performance = await PerformanceService(self._session).of(learner.uid)
        return StudentDetail(
            uid=learner.uid,
            username=learner.username,
            first_seen_at=learner.first_seen_at,
            last_seen_at=learner.last_seen_at,
            staff=learner.uid in self._staff,
            attempts=_by_mode(row.by_mode),
            courses=by_course,
            recent_attempts=[_attempt(a) for a in recent],
            reports=StudentReports(open=open_reports, total=all_reports),
            ranked=ranked,
            performance=performance,
        )

    async def delete_data(self, uid: str, confirm: str, admin: CurrentLearner) -> DeletionRecord:
        """Deletes [uid]'s course data if [confirm] is their username (their uid if they have none), and records it.
        404 `student_not_found` (nothing to delete), 422 `confirmation_mismatch`; both change nothing."""
        try:
            await privacy_repo.lock_learner(self._session, uid)
            learner = await repo.learner(self._session, uid)
            if learner is None:
                await self._session.rollback()
                raise StudentNotFoundError("No student with this uid: nothing to delete.")
            if confirm != confirmation_for(learner.uid, learner.username):
                await self._session.rollback()
                raise ConfirmationMismatchError(
                    "Type the student's username exactly as shown (their uid if they have no username)."
                )
            counts = await repo.deletion_counts(self._session, uid)
            await privacy_repo.delete_attempts(self._session, uid)
            await privacy_repo.delete_learner(self._session, uid)  # reports and ranked mocks go by cascade
            record = repo.record_deletion(self._session, uid_hash(uid), admin.uid, admin.username, counts)
            await self._session.flush()
            await self._session.refresh(record)
            out = _record(record)
            await self._session.commit()
        except _RETRYABLE as exc:
            await self._failed(exc)
        log.info(
            "admin_course_data_deleted",
            uid_hash=out.uid_hash,
            by_uid_hash=uid_hash(admin.uid),
            attempts=out.attempts,
            reports=out.reports,
            ranked=out.ranked,
        )
        return out

    async def deletions(self, page: int, per_page: int) -> DeletionPage:
        try:
            rows, total = await repo.deletions(self._session, (page - 1) * per_page, per_page)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        return DeletionPage(items=[_record(r) for r in rows], page=page, per_page=per_page, total=total)

    async def _failed(self, exc: BaseException) -> NoReturn:
        """Nothing was deleted (the transaction is rolled back): the console says so and the admin can try again."""
        with contextlib.suppress(*_DB_DOWN):
            await self._session.rollback()
        log.warning("admin_course_data_delete_failed", error=type(exc).__name__)
        raise DatabaseUnavailableError("The student's course data could not be deleted; try again shortly.") from None


def get_students_service(request: Request, session: SessionDep) -> StudentsService:
    staff: frozenset[str] = request.app.state.guide_admin_uids  # GUIDE_ADMIN_UIDS with ADMIN_UIDS
    return StudentsService(session, request.app.state.readiness_rules, staff)


StudentsServiceDep = Annotated[StudentsService, Depends(get_students_service)]
