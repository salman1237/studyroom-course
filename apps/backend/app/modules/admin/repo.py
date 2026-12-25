"""Read-only counts for the admin console (F082). Every figure is a count of stored rows; nothing is estimated."""

from dataclasses import dataclass
from datetime import date, datetime
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.importer.models import ImportRun
from app.modules.attempts.models import Attempt
from app.modules.content.models import QuestionSet
from app.modules.courses.repo import PUBLISHED, visible_sets
from app.modules.learners.models import Learner
from app.modules.reports.models import QuestionReport

DHAKA = "Asia/Dhaka"  # Bangladesh keeps one offset all year (UTC+6); PostgreSQL's tz database names it


@dataclass(frozen=True)
class RunRow:
    mode: str
    started_at: datetime
    finished_at: datetime | None
    sets_ok: int
    sets_failed: int
    sets_refused: int | None  # of sets_failed, refused by the checks; None when the report predates error_kind
    sets_errored: int | None  # of sets_failed, a fetch, storage or file failure (or a bug)
    aborted: str | None
    withdrawal_refused: bool


async def _count(session: AsyncSession, statement: Any) -> int:
    return int(await session.scalar(statement) or 0)


async def courses_live(session: AsyncSession) -> int:
    """Courses with at least one paper a student can open (D-024)."""
    visible = visible_sets().subquery()
    return await _count(session, select(func.count(func.distinct(visible.c.course_id))))


async def papers_live(session: AsyncSession) -> int:
    visible = visible_sets().subquery()
    return await _count(session, select(func.count()).select_from(visible))


async def papers_hidden(session: AsyncSession) -> int:
    """Stored papers the question bank no longer publishes (withdrawn, F079): hidden from students."""
    return await _count(session, select(func.count()).select_from(QuestionSet).where(QuestionSet.status != PUBLISHED))


async def students(session: AsyncSession, seen_since: datetime, staff: frozenset[str]) -> tuple[int, int]:
    """Learners, and those seen since `seen_since`; the `staff` uids (console admins) are not counted."""
    learners = select(func.count()).select_from(Learner)
    if staff:
        learners = learners.where(Learner.uid.not_in(staff))
    total = await _count(session, learners)
    active = await _count(session, learners.where(Learner.last_seen_at >= seen_since))
    return total, active


async def open_reports(session: AsyncSession) -> int:
    return await _count(
        session, select(func.count()).select_from(QuestionReport).where(QuestionReport.status == "open")
    )


async def attempts_per_day(session: AsyncSession, since: datetime, until: datetime) -> dict[tuple[date, str], int]:
    """Attempts handed in (`submitted_at`) in [since, until), per Dhaka calendar day and mode. The range is on the
    column itself, so `ix_attempt_submitted_at` serves it; only the grouping converts the time zone."""
    day = func.date(func.timezone(DHAKA, Attempt.submitted_at)).label("day")
    rows = await session.execute(
        select(day, Attempt.mode, func.count())
        .where(Attempt.submitted_at >= since, Attempt.submitted_at < until)
        .group_by(day, Attempt.mode)
    )
    return {(d, mode): int(n) for d, mode, n in rows.all()}


def _run_row(run: ImportRun | None) -> RunRow | None:
    if run is None:
        return None
    report: dict[str, Any] = run.report if isinstance(run.report, dict) else {}
    aborted = report.get("aborted")
    sets = [s for s in report.get("sets") or [] if isinstance(s, dict)]
    kinds = [s.get("error_kind") for s in sets if s.get("error") is not None or s.get("outcome") == "failed"]
    known = run.finished_at is not None and len(kinds) == run.sets_failed and all(isinstance(k, str) for k in kinds)
    refused = sum(1 for k in kinds if k == "content") if known else None
    return RunRow(
        mode=run.mode,
        started_at=run.started_at,
        finished_at=run.finished_at,
        sets_ok=run.sets_ok,
        sets_failed=run.sets_failed,
        sets_refused=refused,
        sets_errored=None if refused is None else run.sets_failed - refused,
        aborted=aborted if isinstance(aborted, str) else None,
        withdrawal_refused=bool(report.get("withdrawal_refused")),
    )


async def last_run(session: AsyncSession) -> RunRow | None:
    """The newest importer run, finished or not."""
    run = await session.scalar(select(ImportRun).order_by(ImportRun.started_at.desc()).limit(1))
    return _run_row(run)


async def last_full_run(session: AsyncSession) -> RunRow | None:
    """The newest finished `import --all` (the daily sync): its counts are the whole catalogue's."""
    run = await session.scalar(
        select(ImportRun)
        .where(ImportRun.mode == "all", ImportRun.finished_at.is_not(None))
        .order_by(ImportRun.started_at.desc())
        .limit(1)
    )
    return _run_row(run)
