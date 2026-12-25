import uuid
from collections.abc import Collection
from datetime import datetime

from sqlalchemy import or_, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.content.models import QuestionSet
from app.modules.learners.models import Learner
from app.modules.ranked.models import RankedAttempt


async def families(session: AsyncSession, codes: Collection[str]) -> dict[str, frozenset[str]]:
    """note_code → it and its language twin(s) as imported (Q-24), visible or not: one paper in two languages."""
    out = {c: {c} for c in codes}
    if not out:
        return {}
    rows = await session.execute(
        select(QuestionSet.note_code, QuestionSet.twin_note_code).where(
            or_(QuestionSet.note_code.in_(out), QuestionSet.twin_note_code.in_(out))
        )
    )
    for note_code, twin in rows:
        if twin is None:
            continue
        for a, b in ((note_code, twin), (twin, note_code)):
            if a in out:
                out[a].add(b)
    return {c: frozenset(v) for c, v in out.items()}


async def lock_learner(session: AsyncSession, uid: str) -> None:
    """Holds [uid]'s learner row until the transaction ends, so two ranked starts of one learner run one by one."""
    await session.execute(select(Learner.uid).where(Learner.uid == uid).with_for_update())


async def for_family(session: AsyncSession, uid: str, codes: Collection[str]) -> list[RankedAttempt]:
    """[uid]'s ranked attempts of any of [codes] (a paper and its twin)."""
    rows = await session.scalars(
        select(RankedAttempt)
        .where(RankedAttempt.uid == uid, RankedAttempt.note_code.in_(list(codes)))
        .execution_options(populate_existing=True)
    )
    return list(rows.all())


async def for_learner(session: AsyncSession, uid: str, note_code: str) -> RankedAttempt | None:
    found: RankedAttempt | None = await session.scalar(
        select(RankedAttempt)
        .where(RankedAttempt.uid == uid, RankedAttempt.note_code == note_code)
        .execution_options(populate_existing=True)
    )
    return found


async def get(session: AsyncSession, attempt_id: uuid.UUID) -> RankedAttempt | None:
    return await session.get(RankedAttempt, attempt_id, populate_existing=True)


async def insert_new(session: AsyncSession, values: dict[str, object]) -> bool:
    """Adds the learner's ranked attempt of that set; False when one already exists (a start racing this one)."""
    result = await session.execute(
        insert(RankedAttempt).values(**values).on_conflict_do_nothing(index_elements=["uid", "note_code"])
    )
    return bool(getattr(result, "rowcount", 0))


async def submitted(session: AsyncSession, uid: str, codes: Collection[str]) -> bool:
    """Whether [uid] has handed in a ranked attempt of any of [codes] (a paper and its twin: their answers are then
    theirs to see)."""
    found = await session.scalar(
        select(RankedAttempt.attempt_id).where(
            RankedAttempt.uid == uid,
            RankedAttempt.note_code.in_(list(codes)),
            RankedAttempt.submitted_at.is_not(None),
        )
    )
    return found is not None


async def mark_submitted(session: AsyncSession, attempt_id: uuid.UUID, received_at: datetime, on_time: bool) -> None:
    """Records the first receipt only: a retry never moves it."""
    await session.execute(
        update(RankedAttempt)
        .where(RankedAttempt.attempt_id == attempt_id, RankedAttempt.submitted_at.is_(None))
        .values(submitted_at=received_at, on_time=on_time)
    )
