"""Queries for the university admission guide (F074)."""

from collections.abc import Sequence
from datetime import datetime
from typing import Any

from sqlalchemy import delete, func, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.universities.files import GuideEntry
from app.modules.universities.models import GuideUniversity


async def all_universities(session: AsyncSession) -> Sequence[GuideUniversity]:
    return (await session.scalars(select(GuideUniversity).order_by(GuideUniversity.id))).all()


async def get_university(session: AsyncSession, university_id: str) -> GuideUniversity | None:
    return await session.get(GuideUniversity, university_id)


async def list_universities(
    session: AsyncSession,
    *,
    ownership: str | None,
    category: str | None,
    division: str | None,
    q: str | None,
    offset: int,
    limit: int,
) -> tuple[Sequence[GuideUniversity], int]:
    query = select(GuideUniversity)
    if ownership:
        query = query.where(GuideUniversity.ownership == ownership)
    if category:
        query = query.where(GuideUniversity.category == category)
    if division:
        query = query.where(GuideUniversity.division == division)
    if q:
        pattern = f"%{q.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_')}%"
        short_en = GuideUniversity.doc["short_name"]["en"].astext
        short_bn = GuideUniversity.doc["short_name"]["bn"].astext
        query = query.where(
            or_(
                GuideUniversity.name_en.ilike(pattern, escape="\\"),
                GuideUniversity.name_bn.ilike(pattern, escape="\\"),
                GuideUniversity.id.ilike(pattern, escape="\\"),
                short_en.ilike(pattern, escape="\\"),
                short_bn.ilike(pattern, escape="\\"),
            )
        )
    total = await session.scalar(select(func.count()).select_from(query.subquery()))
    rows = (await session.scalars(query.order_by(GuideUniversity.name_en).offset(offset).limit(limit))).all()
    return rows, total or 0


async def replace_all(session: AsyncSession, entries: Sequence[GuideEntry], now: datetime) -> tuple[int, int, int]:
    """Makes the table hold exactly [entries]: inserts new, updates changed, deletes the rest. Returns (added, changed,
    removed). The caller commits."""
    existing = {u.id: u.content_hash for u in await all_universities(session)}
    added = changed = 0
    for e in entries:
        u = e.university
        values = {
            "id": u.id,
            "doc": e.doc,
            "name_en": u.name.en,
            "name_bn": u.name.bn,
            "ownership": u.profile.ownership,
            "category": u.profile.category,
            "division": u.location.division if u.location else None,
            "content_hash": e.content_hash,
            "loaded_at": now,
        }
        if u.id not in existing:
            added += 1
        elif existing[u.id] != e.content_hash:
            changed += 1
        else:
            continue
        statement = insert(GuideUniversity).values(**values)
        update: dict[str, Any] = {k: statement.excluded[k] for k in values if k != "id"}
        update["updated_at"] = func.now()
        await session.execute(statement.on_conflict_do_update(index_elements=["id"], set_=update))
    keep = {e.university.id for e in entries}
    gone = [i for i in existing if i not in keep]
    if gone:
        await session.execute(delete(GuideUniversity).where(GuideUniversity.id.in_(gone)))
    return added, changed, len(gone)
