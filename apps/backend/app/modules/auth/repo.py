from sqlalchemy import func
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.learners.models import Learner


async def upsert_learner(session: AsyncSession, uid: str, username: str | None) -> None:
    """Insert the learner on first sight; afterwards keep `username` current and move `last_seen_at`."""
    stmt = insert(Learner).values(uid=uid, username=username)
    stmt = stmt.on_conflict_do_update(
        index_elements=[Learner.uid], set_={"username": stmt.excluded.username, "last_seen_at": func.now()}
    )
    await session.execute(stmt)
