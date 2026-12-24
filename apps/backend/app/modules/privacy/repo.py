from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import Attempt
from app.modules.learners.models import Learner


async def lock_learner(session: AsyncSession, uid: str) -> None:
    """Locks [uid]'s learner row until the transaction ends, so an attempt stored at the same moment (its foreign key
    takes a share lock on the row) waits for the delete and then starts over, instead of landing between the deletes."""
    await session.execute(select(Learner.uid).where(Learner.uid == uid).with_for_update())


async def delete_attempts(session: AsyncSession, uid: str) -> int:
    """Deletes every attempt of [uid]; their answers and corrections go with them (FK `ON DELETE CASCADE`)."""
    result = await session.execute(delete(Attempt).where(Attempt.uid == uid))
    return int(getattr(result, "rowcount", 0) or 0)


async def delete_learner(session: AsyncSession, uid: str) -> None:
    await session.execute(delete(Learner).where(Learner.uid == uid))
