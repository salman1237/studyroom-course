from typing import Any

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import JSONB, insert
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.sql.expression import literal

from app.modules.attempts.repo import ensure_learner
from app.modules.preferences.models import LearnerPreferences


async def choices(session: AsyncSession, uid: str) -> dict[str, Any] | None:
    """None: this student never saved any."""
    found: dict[str, Any] | None = await session.scalar(
        select(LearnerPreferences.choices).where(LearnerPreferences.uid == uid)
    )
    return found


async def change(session: AsyncSession, uid: str, username: str | None, given: dict[str, Any]) -> None:
    """Puts [given] over what is kept, in one statement; a null takes its name off."""
    await ensure_learner(session, uid, username)
    changes = literal(given, JSONB)
    row = insert(LearnerPreferences).values(uid=uid, choices=func.jsonb_strip_nulls(changes))
    await session.execute(
        row.on_conflict_do_update(
            index_elements=["uid"],
            set_={
                "choices": func.jsonb_strip_nulls(LearnerPreferences.choices.op("||")(changes)),
                "updated_at": func.now(),
            },
        )
    )
