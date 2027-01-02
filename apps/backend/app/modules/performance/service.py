"""A student's performance over everything stored (F133, D-104): mocks, drills and question-bank practice, in every
course. It is a record, not a mark: readiness stays what `progress` says for one course."""

from collections.abc import Callable
from datetime import UTC, datetime, timedelta
from fractions import Fraction
from typing import Annotated

from fastapi import Depends
from sqlalchemy.exc import InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import DatabaseUnavailableError
from app.domain.grading import half_up, round_half_up
from app.domain.xp import day_of, day_start
from app.modules.performance import repo
from app.modules.performance.schemas import DayPerformance, MockPerformance, Performance, SubjectPerformance
from app.modules.progress.service import MAX_MINUTES_PER_ATTEMPT
from app.modules.xp import repo as xp_repo

DAYS = 30
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)


def _percent(value: Fraction) -> str:
    return round_half_up(half_up(value, 1), 1)


def _share(right: int, answered: int) -> str:
    return _percent(Fraction(right * 100, answered))


class PerformanceService:
    def __init__(self, session: AsyncSession, clock: Callable[[], datetime] = lambda: datetime.now(UTC)) -> None:
        self._session = session
        self._clock = clock

    async def of(self, uid: str) -> Performance:
        now = self._clock()
        since = day_start(day_of(now) - timedelta(days=DAYS - 1))
        try:
            subjects: dict[str | None, tuple[int, int]] = {}
            subjects.update(await repo.paper_subjects(self._session, uid))
            for subject, (answered, right) in (await repo.bank_subjects(self._session, uid)).items():
                before = subjects.get(subject, (0, 0))
                subjects[subject] = (before[0] + answered, before[1] + right)
            unverified = await repo.unverified(self._session, uid)
            seconds = await repo.seconds(self._session, uid, MAX_MINUTES_PER_ATTEMPT * 60)
            count, average, best = await repo.mocks(self._session, uid)
            drills, bank = await repo.practices(self._session, uid)
            days = await repo.days(self._session, uid, since, now)
            xp = await xp_repo.points(self._session, uid)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        answered = sum(a for a, _ in subjects.values())
        right = sum(r for _, r in subjects.values())
        named = sorted(((s, a, r) for s, (a, r) in subjects.items() if s is not None), key=lambda x: (-x[1], x[0]))
        return Performance(
            answered=answered,
            right=right,
            accuracy=_share(right, answered) if answered else None,
            unverified=unverified,
            minutes=seconds // 60,
            mocks=MockPerformance(
                count=count,
                average=None if average is None else _percent(Fraction(average)),
                best=None if best is None else _percent(Fraction(best)),
            ),
            drills=drills,
            bank_practices=bank,
            active_days=len(days),
            days=[DayPerformance(day=day, answered=n) for day, n in sorted(days.items())],
            by_subject=[SubjectPerformance(subject=s, answered=a, right=r, accuracy=_share(r, a)) for s, a, r in named],
            xp=xp,
        )


def get_performance_service(session: SessionDep) -> PerformanceService:
    return PerformanceService(session)


PerformanceServiceDep = Annotated[PerformanceService, Depends(get_performance_service)]
