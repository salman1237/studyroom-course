"""The university guide's admin panel (F077, Q-32, D-057): admins add and edit universities from `/admin/guide`.

Who is an admin: a Campus365 account whose uid is in `GUIDE_ADMIN_UIDS`. Campus365 owns identity, so course-service
never stores a password or issues an account: the panel's sign-in passes the email and password to Campus365 once and
hands the Campus365 token back to the page, which sends it as a bearer token like the app does.

A save validates the whole document exactly as the file importer does (`parse_document`), so the app can never get a
document the files could not hold. Each save names the version it edited (`content_hash`): if someone saved in the
meantime it is refused (409), never merged. Every save is recorded in `guide_change` (who, when, the document after
it), and the university is marked as edited in the panel, which the file importer then leaves alone (D-057). The app
sees a save on its next refresh: `/guide`'s ETag is built from the content hashes."""

import contextlib
from collections.abc import Callable
from dataclasses import dataclass
from datetime import UTC, datetime
from types import MappingProxyType
from typing import Annotated, Any

import structlog
from fastapi import Depends
from pydantic import SecretStr
from sqlalchemy.exc import IntegrityError, InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.clients.campus365 import (
    Campus365Client,
    Campus365Error,
    Campus365InvalidCredentials,
)
from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.modules.auth.service import RETRY_AFTER_SECONDS, CurrentLearner, uid_hash
from app.modules.universities import repo
from app.modules.universities.deps import NotGuideAdminError
from app.modules.universities.files import entry, parse_document
from app.modules.universities.models import GuideChange, GuideUniversity

log = structlog.get_logger()

_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)


class CredentialsInvalidError(AppError):
    status_code = 401
    code = "credentials_invalid"


class SignInUnavailableError(AppError):
    status_code = 503
    code = "identity_unavailable"
    headers = MappingProxyType({"Retry-After": str(RETRY_AFTER_SECONDS)})


class DocumentInvalidError(AppError):
    status_code = 422
    code = "document_invalid"


class EditConflictError(AppError):
    status_code = 409
    code = "edit_conflict"


class AdminUniversityNotFoundError(AppError):
    status_code = 404
    code = "university_not_found"


@dataclass(frozen=True)
class SignedIn:
    token: str
    uid: str
    username: str | None


@dataclass(frozen=True)
class Saved:
    version: str
    changed: bool


def refuse_guide_admin(_uid: str) -> AppError:
    return NotGuideAdminError("This Campus365 account can't edit the university guide.")


async def sign_in(
    client: Campus365Client,
    admins: frozenset[str],
    email: str,
    password: SecretStr,
    refuse: Callable[[str], AppError] = refuse_guide_admin,
    refused_event: str = "guide_admin_refused",
) -> SignedIn:
    """Campus365 login, then `me`. A valid account that isn't an admin is signed out again, logged as
    `refused_event` (uid hash only) and refused with `refuse(uid)`, so the page never holds a token it can't use."""
    try:
        token = await client.login(email, password)
    except Campus365InvalidCredentials:
        failure: AppError = CredentialsInvalidError("The email or password is not correct.")
    except Campus365Error as exc:
        failure = _unavailable(exc)
    else:
        try:
            user = await client.me(token)
        except Campus365Error as exc:
            failure = _unavailable(exc)
            with contextlib.suppress(Campus365Error):  # signed in, but `me` failed: don't leave that session open
                await client.logout(token)
        else:
            if user.uid in admins:
                log.info("guide_admin_signed_in", uid_hash=uid_hash(user.uid))
                return SignedIn(token=token.value.get_secret_value(), uid=user.uid, username=user.username)
            with contextlib.suppress(Campus365Error):
                await client.logout(token)
            log.info(refused_event, uid_hash=uid_hash(user.uid))
            failure = refuse(user.uid)
    raise failure  # outside the except blocks: no chain to the client error


def _unavailable(exc: Campus365Error) -> AppError:
    log.warning("guide_admin_sign_in_unavailable", endpoint=exc.endpoint, detail=exc.detail)
    return SignInUnavailableError("Campus365 can't check the sign-in right now. Please try again.")


class GuideAdminService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    async def universities(self) -> list[GuideUniversity]:
        try:
            return list(await repo.all_universities(self._session))
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None

    async def university(self, university_id: str) -> GuideUniversity:
        try:
            row = await repo.get_university(self._session, university_id)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        if row is None:
            raise AdminUniversityNotFoundError(f"No university {university_id} in the guide.")
        return row

    async def save(self, admin: CurrentLearner, university_id: str, raw: Any, version: str | None) -> Saved:
        """Creates ([version] None) or updates the university at [university_id] with the document [raw]."""
        university, problems = parse_document(raw)
        if university is not None and university.id != university_id:
            problems = [f"id: {university.id!r} differs from the university being saved"]
            university = None
        if university is None:
            raise DocumentInvalidError("The document is not valid.", {"problems": problems})
        new = entry(university)
        now = datetime.now(UTC)
        try:
            row = await repo.get_for_update(self._session, university_id)
            if row is None:
                if version is not None:
                    raise EditConflictError("This university is no longer in the guide.", {"version": None})
                repo.insert_university(self._session, new, admin.uid, now)
                before = None
            else:
                if version != row.content_hash:
                    raise EditConflictError(
                        "Someone saved this university after you opened it. Reload it, then make your change again.",
                        {"version": row.content_hash},
                    )
                if new.content_hash == row.content_hash:
                    return Saved(version=row.content_hash, changed=False)
                before = row.content_hash
                repo.update_university(row, new, admin.uid, now)
            repo.add_change(self._session, new, by_uid=admin.uid, now=now, before_hash=before)
            await self._session.commit()
        except IntegrityError:
            await self._session.rollback()
            raise EditConflictError(
                "Someone added this university at the same time. Reload it.", {"version": None}
            ) from None
        except _DB_DOWN:
            with contextlib.suppress(*_DB_DOWN):
                await self._session.rollback()
            raise DatabaseUnavailableError("The database is unavailable; nothing was saved.") from None
        log.info("guide_saved", university_id=university_id, uid_hash=uid_hash(admin.uid), created=before is None)
        return Saved(version=new.content_hash, changed=True)

    async def changes(self, university_id: str | None, limit: int) -> list[tuple[GuideChange, str | None]]:
        """The latest saves, newest first, with each admin's Campus365 username as last seen."""
        try:
            return await repo.list_changes(self._session, university_id, limit)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None


def get_admin_service(session: SessionDep) -> GuideAdminService:
    return GuideAdminService(session)


GuideAdminServiceDep = Annotated[GuideAdminService, Depends(get_admin_service)]
