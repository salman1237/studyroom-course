"""Read-only counts for the admin console (F082). Every figure is a count of stored rows; nothing is estimated."""

import uuid
from collections.abc import Collection
from dataclasses import dataclass
from datetime import date, datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import and_, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.importer.models import ImportRun
from app.importer.now import import_lock_held
from app.modules.attempts.models import Attempt
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course
from app.modules.courses.repo import PUBLISHED, visible_sets
from app.modules.learners.models import AccountDeletionRequest, Learner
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


async def open_account_deletions(session: AsyncSession) -> tuple[int, datetime | None]:
    """How many requests to delete an account wait, and since when the oldest does."""
    table = AccountDeletionRequest
    count, oldest = (
        await session.execute(select(func.count(), func.min(table.requested_at)).where(table.status == "open"))
    ).one()
    return int(count), oldest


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


def run_row(run: ImportRun) -> RunRow:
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
    return None if run is None else run_row(run)


async def last_full_run(session: AsyncSession) -> RunRow | None:
    """The newest finished `import --all` (the daily sync): its counts are the whole catalogue's."""
    run = await session.scalar(
        select(ImportRun)
        .where(ImportRun.mode == "all", ImportRun.finished_at.is_not(None))
        .order_by(ImportRun.started_at.desc())
        .limit(1)
    )
    return None if run is None else run_row(run)


# --- F083: courses & papers, import runs (read-only; a release's bundle is never loaded here) ----------------------


async def all_courses(session: AsyncSession) -> list[Course]:
    return list((await session.scalars(select(Course).order_by(Course.id))).all())


async def course(session: AsyncSession, course_id: str) -> Course | None:
    return await session.get(Course, course_id)


async def papers_by_course(
    session: AsyncSession, course_id: str | None = None
) -> tuple[dict[str, int], dict[str, int]]:
    """course_id → papers a student can open, and → stored papers the question bank withdrew (one course only
    when [course_id] is given)."""
    visible = visible_sets().subquery()
    live_q = select(visible.c.course_id, func.count()).group_by(visible.c.course_id)
    hidden_q = (
        select(QuestionSet.course_id, func.count())
        .where(QuestionSet.status != PUBLISHED)
        .group_by(QuestionSet.course_id)
    )
    if course_id is not None:
        live_q = live_q.where(visible.c.course_id == course_id)
        hidden_q = hidden_q.where(QuestionSet.course_id == course_id)
    live = await session.execute(live_q)
    hidden = await session.execute(hidden_q)
    return {c: int(n) for c, n in live.all()}, {c: int(n) for c, n in hidden.all()}


async def held_by_course(session: AsyncSession, course_id: str | None = None) -> dict[str, int]:
    """course_id → held questions in the current releases of its stored papers (one course with [course_id])."""
    statement = (
        select(QuestionSet.course_id, func.count())
        .select_from(Question)
        .join(QuestionSetRelease, QuestionSetRelease.id == Question.release_id)
        .join(
            QuestionSet,
            and_(
                QuestionSet.note_code == QuestionSetRelease.note_code,
                QuestionSet.current_release == QuestionSetRelease.release,
            ),
        )
        .where(Question.held)
        .group_by(QuestionSet.course_id)
    )
    if course_id is not None:
        statement = statement.where(QuestionSet.course_id == course_id)
    rows = await session.execute(statement)
    return {c: int(n) for c, n in rows.all()}


async def course_papers(session: AsyncSession, course_id: str) -> list[QuestionSet]:
    rows = await session.scalars(
        select(QuestionSet)
        .where(QuestionSet.course_id == course_id)
        .order_by(QuestionSet.academic_year.desc(), QuestionSet.note_code)
    )
    return list(rows.all())


async def visible_codes(session: AsyncSession, course_id: str) -> set[str]:
    visible = visible_sets().subquery()
    rows = await session.scalars(select(visible.c.note_code).where(visible.c.course_id == course_id))
    return set(rows.all())


@dataclass(frozen=True)
class ReleaseRow:
    id: uuid.UUID
    note_code: str
    release: str
    imported_at: datetime
    total_questions: int
    duration_min: int
    negative_marking: Decimal


async def releases(session: AsyncSession, note_codes: Collection[str]) -> list[ReleaseRow]:
    """Every stored release of [note_codes], newest first: its columns only, never the bundle."""
    if not note_codes:
        return []
    r = QuestionSetRelease
    rows = await session.execute(
        select(r.id, r.note_code, r.release, r.imported_at, r.total_questions, r.duration_min, r.negative_marking)
        .where(r.note_code.in_(note_codes))
        .order_by(r.imported_at.desc(), r.release.desc())
    )
    return [ReleaseRow(*row) for row in rows.all()]


async def held_and_bonus(
    session: AsyncSession, release_ids: Collection[uuid.UUID]
) -> dict[uuid.UUID, tuple[list[int], int]]:
    """release id → (held question numbers in order, bonus count)."""
    out: dict[uuid.UUID, tuple[list[int], int]] = {}
    if not release_ids:
        return out
    rows = await session.execute(
        select(Question.release_id, Question.num, Question.held, Question.bonus)
        .where(Question.release_id.in_(release_ids), or_(Question.held, Question.bonus))
        .order_by(Question.release_id, Question.num)
    )
    for release_id, num, held, bonus in rows.all():
        nums, n_bonus = out.get(release_id, ([], 0))
        out[release_id] = ([*nums, num] if held else nums, n_bonus + (1 if bonus else 0))
    return out


async def import_runs(session: AsyncSession, *, offset: int, limit: int) -> tuple[list[ImportRun], int]:
    total = await _count(session, select(func.count()).select_from(ImportRun))
    rows = await session.scalars(
        select(ImportRun).order_by(ImportRun.started_at.desc(), ImportRun.id).offset(offset).limit(limit)
    )
    return list(rows.all()), total


async def runs_with_set(
    session: AsyncSession, note_code: str, *, offset: int, limit: int
) -> tuple[list[ImportRun], int]:
    """Runs whose report lists this set (tried, or hidden as withdrawn), newest first (F089)."""
    where = or_(
        ImportRun.report["sets"].contains([{"note_code": note_code}]),
        ImportRun.report["withdrawn"].contains([{"note_code": note_code}]),
    )
    total = await _count(session, select(func.count()).select_from(ImportRun).where(where))
    rows = await session.scalars(
        select(ImportRun).where(where).order_by(ImportRun.started_at.desc(), ImportRun.id).offset(offset).limit(limit)
    )
    return list(rows.all()), total


async def import_running(session: AsyncSession) -> bool:
    return await import_lock_held(session)


async def import_run(session: AsyncSession, run_id: uuid.UUID) -> ImportRun | None:
    return await session.get(ImportRun, run_id)


async def sets_named(session: AsyncSession, note_codes: Collection[str]) -> dict[str, QuestionSet]:
    if not note_codes:
        return {}
    rows = await session.scalars(select(QuestionSet).where(QuestionSet.note_code.in_(note_codes)))
    return {s.note_code: s for s in rows.all()}


async def sets_twinned_to(session: AsyncSession, note_codes: Collection[str]) -> dict[str, QuestionSet]:
    """note code → a stored set that names it as its language twin (the twin link may be stored on one side only)."""
    if not note_codes:
        return {}
    rows = await session.scalars(
        select(QuestionSet).where(QuestionSet.twin_note_code.in_(note_codes)).order_by(QuestionSet.note_code)
    )
    out: dict[str, QuestionSet] = {}
    for s in rows.all():
        if s.twin_note_code is not None:
            out.setdefault(s.twin_note_code, s)
    return out
