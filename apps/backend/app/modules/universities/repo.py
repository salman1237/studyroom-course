"""Queries for the university admission guide (F074)."""

from collections.abc import Sequence
from datetime import datetime
from typing import Any

from sqlalchemy import delete, func, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.learners.models import Learner
from app.modules.universities.files import GuideEntry
from app.modules.universities.models import GuideChange, GuideUniversity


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


async def replace_all(
    session: AsyncSession, entries: Sequence[GuideEntry], now: datetime, *, replace_panel_edits: bool = False
) -> tuple[int, int, int, int]:
    """Makes the table hold [entries]: inserts new, updates changed, deletes the rest. A university last saved in the
    admin panel (`edited_at` set, F077) is left as it is, neither updated nor deleted, unless [replace_panel_edits],
    which writes the file's version, clears the mark and deletes panel-made universities the files lack.
    Returns (added, changed, removed, kept). The caller commits."""
    rows = await all_universities(session)
    existing = {u.id: u.content_hash for u in rows}
    panel = {u.id for u in rows if u.edited_at is not None}
    edited = set() if replace_panel_edits else panel
    added = changed = 0
    for e in entries:
        u = e.university
        if u.id in edited:
            continue
        values = {
            **columns(e),
            "loaded_at": now,
            "edited_by": None,
            "edited_at": None,
        }
        if u.id not in existing:
            added += 1
        elif existing[u.id] != e.content_hash or u.id in panel:  # in panel only with replace_panel_edits
            changed += 1
        else:
            continue
        statement = insert(GuideUniversity).values(**values)
        update: dict[str, Any] = {k: statement.excluded[k] for k in values if k != "id"}
        update["updated_at"] = func.now()
        await session.execute(statement.on_conflict_do_update(index_elements=["id"], set_=update))
    keep = {e.university.id for e in entries} | edited
    gone = [i for i in existing if i not in keep]
    if gone:
        await session.execute(delete(GuideUniversity).where(GuideUniversity.id.in_(gone)))
    return added, changed, len(gone), len(edited)


def columns(e: GuideEntry) -> dict[str, Any]:
    """The row's values from its document: the doc, its hash and the list's filter columns."""
    u = e.university
    return {
        "id": u.id,
        "doc": e.doc,
        "name_en": u.name.en,
        "name_bn": u.name.bn,
        "ownership": u.profile.ownership,
        "category": u.profile.category,
        "division": u.location.division if u.location else None,
        "content_hash": e.content_hash,
    }


# --- the admin panel (F077) ----------------------------------------------------------------------------------------


async def get_for_update(session: AsyncSession, university_id: str) -> GuideUniversity | None:
    """The row, locked until the transaction ends, so two saves of one university run one after the other."""
    return await session.get(GuideUniversity, university_id, with_for_update=True)


def insert_university(session: AsyncSession, e: GuideEntry, by_uid: str, now: datetime) -> None:
    """A university added in the panel: not from the files (`loaded_at` null), marked as edited there."""
    session.add(GuideUniversity(**columns(e), loaded_at=None, edited_by=by_uid, edited_at=now, updated_at=now))


def update_university(row: GuideUniversity, e: GuideEntry, by_uid: str, now: datetime) -> None:
    for key, value in columns(e).items():
        setattr(row, key, value)
    row.edited_by, row.edited_at, row.updated_at = by_uid, now, now


def add_change(session: AsyncSession, e: GuideEntry, *, by_uid: str, now: datetime, before_hash: str | None) -> None:
    session.add(
        GuideChange(
            university_id=e.university.id,
            action="create" if before_hash is None else "update",
            by_uid=by_uid,
            at=now,
            before_hash=before_hash,
            after_hash=e.content_hash,
            doc=e.doc,
        )
    )


async def list_changes(
    session: AsyncSession, university_id: str | None, limit: int
) -> list[tuple[GuideChange, str | None]]:
    """The latest panel saves, newest first, with each admin's Campus365 username as last seen."""
    query = (
        select(GuideChange, Learner.username)
        .outerjoin(Learner, Learner.uid == GuideChange.by_uid)
        .order_by(GuideChange.at.desc(), GuideChange.id.desc())
        .limit(limit)
    )
    if university_id is not None:
        query = query.where(GuideChange.university_id == university_id)
    return [(change, username) for change, username in (await session.execute(query)).all()]
