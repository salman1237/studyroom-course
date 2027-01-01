"""The console overview (F082): what students see and what needs a human, counted from stored rows."""

from collections.abc import Callable
from dataclasses import asdict
from datetime import UTC, date, datetime, time, timedelta, timezone
from typing import Annotated

from fastapi import Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.importer.schedule import next_run
from app.modules.admin import repo
from app.modules.admin.schemas import (
    AccountDeletionCounts,
    AdminOverview,
    AttemptDay,
    AttemptsByDay,
    CourseCounts,
    ImportRunSummary,
    ImportStatus,
    PaperCounts,
    ReportCounts,
    StudentCounts,
)

DAYS = 14
ACTIVE_WINDOW = timedelta(days=7)
_DHAKA_OFFSET = timezone(timedelta(hours=6))  # matches repo.DHAKA: Bangladesh has had no DST since 2009


SYNC_GRACE = timedelta(hours=3)  # a daily sync takes about 40 minutes; past this it is overdue


STUCK_AFTER = timedelta(hours=6)  # a run still "going" after this has died without finishing its row


def sync_overdue(now: datetime, sync_at: time, last_full: repo.RunRow | None, last_run: repo.RunRow | None) -> bool:
    """True when the last daily sync that should have finished by now (its time + SYNC_GRACE) left no finished
    `import --all` at or after its time: the catalogue fetch failed (no run row at all), or catalog-sync stopped.
    Not while an `import --all` that started since then is still going (the first one after a deploy, or a slow
    one), unless it has been going longer than STUCK_AFTER."""
    due = next_run(now - SYNC_GRACE, sync_at) - timedelta(days=1)  # the latest sync time <= now - grace
    if last_full is not None and last_full.finished_at is not None and last_full.finished_at >= due:
        return False
    running = (
        last_run is not None
        and last_run.mode == "all"
        and last_run.finished_at is None
        and last_run.started_at >= due
        and now - last_run.started_at < STUCK_AFTER
    )
    return not running


def _summary(row: repo.RunRow | None) -> ImportRunSummary | None:
    return None if row is None else ImportRunSummary(**asdict(row))


class OverviewService:
    def __init__(
        self,
        session: AsyncSession,
        sync_at: time,
        staff: frozenset[str] = frozenset(),
        clock: Callable[[], datetime] = lambda: datetime.now(UTC),
    ) -> None:
        self._session = session
        self._sync_at = sync_at
        self._staff = staff  # console admins and guide editors: learner rows too (they sign in), not students
        self._clock = clock

    async def overview(self) -> AdminOverview:
        now = self._clock()
        today: date = now.astimezone(_DHAKA_OFFSET).date()
        first = today - timedelta(days=DAYS - 1)
        since = datetime.combine(first, time(0), tzinfo=_DHAKA_OFFSET)
        until = datetime.combine(today + timedelta(days=1), time(0), tzinfo=_DHAKA_OFFSET)
        s = self._session
        total, active = await repo.students(s, now - ACTIVE_WINDOW, self._staff)
        per_day = await repo.attempts_per_day(s, since, until)
        last_full = await repo.last_full_run(s)
        latest = await repo.last_run(s)
        waiting, oldest = await repo.open_account_deletions(s)
        days = [first + timedelta(days=i) for i in range(DAYS)]
        return AdminOverview(
            generated_at=now,
            courses=CourseCounts(live=await repo.courses_live(s)),
            papers=PaperCounts(live=await repo.papers_live(s), hidden=await repo.papers_hidden(s)),
            students=StudentCounts(total=total, active_7d=active),
            reports=ReportCounts(open=await repo.open_reports(s)),
            account_deletions=AccountDeletionCounts(open=waiting, oldest_at=oldest),
            attempts=AttemptsByDay(
                timezone=repo.DHAKA,
                days=[
                    AttemptDay(
                        date=d,
                        mock=per_day.get((d, "mock"), 0),
                        practice=per_day.get((d, "practice"), 0),
                        drill=per_day.get((d, "drill"), 0),
                        ranked=per_day.get((d, "ranked"), 0),
                    )
                    for d in days
                ],
            ),
            imports=ImportStatus(
                last_run=_summary(latest),
                last_full_run=_summary(last_full),
                next_sync_at=next_run(now, self._sync_at),
                sync_overdue=sync_overdue(now, self._sync_at, last_full, latest),
            ),
        )


def get_overview_service(request: Request, session: SessionDep) -> OverviewService:
    sync_at: time = request.app.state.catalog_sync_at
    staff: frozenset[str] = request.app.state.guide_admin_uids  # GUIDE_ADMIN_UIDS with ADMIN_UIDS
    return OverviewService(session, sync_at=sync_at, staff=staff)


OverviewServiceDep = Annotated[OverviewService, Depends(get_overview_service)]
