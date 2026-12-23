"""My progress in one course (FR-7.1, FR-7.2, Exam_Engine_Spec §6). Read-only; every number from stored attempts.

Readiness uses the same engine and rules.json as the app (`app/domain/readiness.py`). Minutes studied: each attempt
counts its `time_taken_seconds` (a mock's is already capped at the paper's duration), at most
`MAX_MINUTES_PER_ATTEMPT` for an untimed practice/drill left open (Q-15, ASSUMED; D-027).
"""

from collections.abc import Callable
from datetime import UTC, datetime, timedelta
from decimal import Decimal
from fractions import Fraction
from typing import Annotated

from fastapi import Depends, Request
from sqlalchemy.exc import InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.domain.grading import half_up, round_half_up
from app.domain.readiness import ReadinessRules, readiness
from app.modules.auth.service import CurrentLearner
from app.modules.courses import repo as courses_repo
from app.modules.progress import repo
from app.modules.progress.schemas import MockMark, Progress, ReadinessInputs, SetProgress, SubjectProgress

MAX_MINUTES_PER_ATTEMPT = 180
WINDOW = timedelta(days=7)
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)


class CourseNotFoundError(AppError):
    status_code = 404
    code = "course_not_found"


def percent_text(value: Fraction) -> str:
    """1 decimal, half-up, exact (the same rounding as the grading engine)."""
    return round_half_up(half_up(value, 1), 1)


def _mark(row: repo.MockRow) -> MockMark:
    return MockMark(
        attempt_id=row.attempt_id,
        release=row.release,
        mark=format(row.mark, "f"),
        percent=format(row.percent, "f"),
        submitted_at=row.submitted_at,
    )


def _sets(mocks: list[repo.MockRow]) -> list[SetProgress]:
    by_set: dict[str, list[repo.MockRow]] = {}
    for row in mocks:  # oldest first
        by_set.setdefault(row.note_code, []).append(row)
    out = []
    for note_code, rows in by_set.items():
        best = max(reversed(rows), key=lambda r: r.mark)  # max keeps the first maximum: the latest on a tie
        out.append(SetProgress(note_code=note_code, mock_count=len(rows), best=_mark(best), last=_mark(rows[-1])))
    return sorted(out, key=lambda s: (s.last.submitted_at, s.note_code), reverse=True)


class ProgressService:
    def __init__(
        self, session: AsyncSession, rules: ReadinessRules, clock: Callable[[], datetime] = lambda: datetime.now(UTC)
    ) -> None:
        self._session = session
        self._rules = rules
        self._clock = clock

    async def progress(self, learner: CurrentLearner, course_id: str) -> Progress:
        try:
            course = await courses_repo.get_course(self._session, course_id)
            if course is None:
                raise CourseNotFoundError(f"No course {course_id}.")
            mocks = await repo.mocks(self._session, learner.uid, course_id)
            subjects = await repo.subject_counts(self._session, learner.uid, course_id)
            covered, scorable = await repo.coverage(self._session, learner.uid, course_id)
            now = self._clock()
            seconds = await repo.seconds_between(
                self._session, learner.uid, course_id, now - WINDOW, now, MAX_MINUTES_PER_ATTEMPT * 60
            )
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        minutes = seconds // 60
        coverage = Fraction(covered * 100, scorable) if scorable else Fraction(0)
        last = mocks[-self._rules.last_mocks :]
        accuracy = sum((Fraction(m.percent) for m in last), Fraction(0)) / len(last) if last else None
        return Progress(
            course_id=course_id,
            mock_count=len(mocks),
            # None until the first mock when the rules say so (the engine applies null_until_first_mock).
            # C enters readiness as shown: rounded half-up to 1 decimal (Exam_Engine_Spec §6), so the app agrees.
            readiness=readiness([m.percent for m in mocks], Decimal(percent_text(coverage)), minutes, self._rules),
            readiness_inputs=ReadinessInputs(
                accuracy=None if accuracy is None else percent_text(accuracy),
                coverage=percent_text(coverage),
                minutes_last_7_days=minutes,
            ),
            by_subject=[
                SubjectProgress(
                    subject=subject,
                    right=right,
                    wrong=wrong,
                    answered=right + wrong,
                    accuracy=percent_text(Fraction(right * 100, right + wrong)) if right + wrong else None,
                )
                for subject, right, wrong in subjects
            ],
            sets=_sets(mocks),
        )


def get_progress_service(request: Request, session: SessionDep) -> ProgressService:
    return ProgressService(session, request.app.state.readiness_rules)


ProgressServiceDep = Annotated[ProgressService, Depends(get_progress_service)]
