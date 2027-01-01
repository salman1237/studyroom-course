"""Requests to delete an account, in the console (F118, D-090): staff see who asked, have Campus365 delete the account,
and close the request.

Closing it as `deleted` also deletes any course data the student made since asking (they could still sign in until
Campus365 deleted the account) and records that like any deletion from the console. Closing it either way empties the
uid and username: only the uid's hash, the dates and who closed it stay."""

import contextlib
import uuid
from datetime import UTC, datetime
from typing import Annotated, Literal, NoReturn, cast

import structlog
from fastapi import Depends
from sqlalchemy.exc import IntegrityError, InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.modules.admin import students_repo
from app.modules.admin.schemas import AccountDeletionItem, AccountDeletionPage
from app.modules.admin.students import ConfirmationMismatchError, confirmation_for
from app.modules.auth.service import CurrentLearner, uid_hash
from app.modules.learners.models import AccountDeletionRequest
from app.modules.privacy import repo

log = structlog.get_logger()

_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)
_RETRYABLE = (*_DB_DOWN, IntegrityError)  # as in F085: rolled back, so trying again finishes it


class AccountDeletionNotFoundError(AppError):
    status_code = 404
    code = "account_deletion_not_found"


class AccountDeletionClosedError(AppError):
    status_code = 409
    code = "account_deletion_closed"


def _item(row: AccountDeletionRequest) -> AccountDeletionItem:
    return AccountDeletionItem(
        id=row.id,
        uid=row.uid,
        username=row.username,
        uid_hash=row.uid_hash,
        source=cast(Literal["app", "web"], row.source),
        status=cast(Literal["open", "deleted", "withdrawn"], row.status),
        requested_at=row.requested_at,
        closed_at=row.closed_at,
        closed_by_uid=row.closed_by_uid,
        closed_by_username=row.closed_by_username,
    )


class AccountDeletionsService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    async def page(self, *, opened: bool, page: int, per_page: int) -> AccountDeletionPage:
        try:
            rows, total = await repo.requests(
                self._session, opened=opened, offset=(page - 1) * per_page, limit=per_page
            )
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        return AccountDeletionPage(items=[_item(r) for r in rows], page=page, per_page=per_page, total=total)

    async def close(
        self, request_id: uuid.UUID, outcome: Literal["deleted", "withdrawn"], confirm: str, admin: CurrentLearner
    ) -> AccountDeletionItem:
        """404 `account_deletion_not_found`, 409 `account_deletion_closed`, 422 `confirmation_mismatch`: each changes
        nothing."""
        try:
            row = await repo.lock_request(self._session, request_id)
            if row is None:
                raise await self._refused(AccountDeletionNotFoundError("No such request."))
            uid = row.uid
            if uid is None:
                raise await self._refused(AccountDeletionClosedError("This request is closed already."))
            if confirm != confirmation_for(uid, row.username):
                raise await self._refused(
                    ConfirmationMismatchError("Type the username exactly as shown (the uid if there is no username).")
                )
            if outcome == "deleted":
                await self._delete_what_came_since(uid, admin)
            row.status = outcome
            row.uid = None
            row.username = None
            row.closed_at = datetime.now(UTC)
            row.closed_by_uid = admin.uid
            row.closed_by_username = admin.username
            await self._session.flush()
            out = _item(row)
            await self._session.commit()
        except _RETRYABLE as exc:
            await self._failed(exc)
        log.info("account_deletion_closed", uid_hash=out.uid_hash, by_uid_hash=uid_hash(admin.uid), outcome=out.status)
        return out

    async def _delete_what_came_since(self, uid: str, admin: CurrentLearner) -> None:
        await repo.lock_learner(self._session, uid)
        if await students_repo.learner(self._session, uid) is None:
            return  # nothing since the request
        counts = await students_repo.deletion_counts(self._session, uid)
        await repo.delete_attempts(self._session, uid)
        await repo.delete_learner(self._session, uid)
        students_repo.record_deletion(self._session, uid_hash(uid), admin.uid, admin.username, counts)

    async def _refused(self, error: AppError) -> AppError:
        await self._session.rollback()  # lets go of the row's lock
        return error

    async def _failed(self, exc: BaseException) -> NoReturn:
        with contextlib.suppress(*_DB_DOWN):
            await self._session.rollback()
        log.warning("account_deletion_close_failed", error=type(exc).__name__)
        raise DatabaseUnavailableError("The request could not be closed; try again shortly.") from None


def get_account_deletions_service(session: SessionDep) -> AccountDeletionsService:
    return AccountDeletionsService(session)


AccountDeletionsServiceDep = Annotated[AccountDeletionsService, Depends(get_account_deletions_service)]
