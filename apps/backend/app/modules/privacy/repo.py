from datetime import datetime

from sqlalchemy import delete, func, select, text
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import Attempt
from app.modules.learners.models import AccountDeletionRequest, Learner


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


async def put_request(
    session: AsyncSession, uid: str, username: str | None, uid_hash: str, source: str
) -> tuple[datetime, bool]:
    """[uid]'s open request: a new one, or the one there is, kept as it was. When it was asked for, and whether it is
    new. One statement, so staff closing the old one at the same moment can't leave the student without a request."""
    row = (
        await session.execute(
            insert(AccountDeletionRequest)
            .values(uid=uid, username=username, uid_hash=uid_hash, source=source)
            .on_conflict_do_update(
                index_elements=["uid"],
                index_where=text("status = 'open'"),
                set_={"uid_hash": uid_hash},  # the same value: only to get the row back
            )
            .returning(AccountDeletionRequest.requested_at, text("(xmax = 0)"))
        )
    ).one()
    return row[0], bool(row[1])


async def lock_request(session: AsyncSession, request_id: object) -> AccountDeletionRequest | None:
    return await session.scalar(
        select(AccountDeletionRequest).where(AccountDeletionRequest.id == request_id).with_for_update()
    )


async def requests(
    session: AsyncSession, *, opened: bool, offset: int, limit: int
) -> tuple[list[AccountDeletionRequest], int]:
    """Open requests, oldest first (the next to handle), or closed ones, latest first."""
    table = AccountDeletionRequest
    which = table.status == "open" if opened else table.status != "open"
    order = table.requested_at.asc() if opened else table.closed_at.desc()
    total = int(await session.scalar(select(func.count()).select_from(table).where(which)) or 0)
    rows = await session.scalars(select(table).where(which).order_by(order, table.id).offset(offset).limit(limit))
    return list(rows), total
