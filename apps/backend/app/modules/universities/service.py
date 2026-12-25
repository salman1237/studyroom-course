"""The university admission guide (FR-21, F074, API_Design §2): read-only and public (public facts, no student
data), so the app can show it in the demo and before sign-in.

`GET /guide` sends every university at once with `ETag: "<sha256 prefix>"` over each university's id and content
hash; `If-None-Match` with that tag (or `*`) gives 304, so the app's offline copy costs one small request to check.

One policy for every read (D-053): a document is validated when it is written (the importer's loader; the admin
panel, F077, will do the same), and reads serve it as stored. So `/guide`, the list and a university's page always
agree, and a schema change means a reload, never a route that fails on old rows."""

import hashlib
from dataclasses import dataclass
from typing import Annotated, Any

from fastapi import Depends
from sqlalchemy.exc import InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.core.http_cache import matches
from app.modules.universities import repo
from app.modules.universities.models import GuideUniversity
from app.modules.universities.schemas import UniversityPage, UniversitySummary

CACHE_CONTROL = "public, max-age=0, must-revalidate"
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)


class UniversityNotFoundError(AppError):
    status_code = 404
    code = "university_not_found"


@dataclass(frozen=True)
class GuideResult:
    etag: str
    body: dict[str, Any] | None  # None: the client's copy is current (304)


def guide_etag(rows: list[GuideUniversity]) -> str:
    digest = hashlib.sha256("\n".join(f"{u.id} {u.content_hash}" for u in rows).encode("utf-8")).hexdigest()
    return f'"{digest[:20]}"'


def _summary(row: GuideUniversity) -> UniversitySummary:
    doc: dict[str, Any] = row.doc
    profile: dict[str, Any] = doc["profile"]
    return UniversitySummary.model_validate(
        {
            "id": row.id,
            "name": doc["name"],
            "short_name": doc.get("short_name"),
            "ownership": row.ownership,
            "category": row.category,
            "admission_test": profile.get("admission_test"),
            "division": row.division,
            "established": profile.get("established"),
            "unit_count": len(doc.get("units", [])),
        }
    )


class GuideService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    async def guide(self, if_none_match: str | None) -> GuideResult:
        try:
            rows = list(await repo.all_universities(self._session))
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        etag = guide_etag(rows)
        if matches(if_none_match, etag):
            return GuideResult(etag=etag, body=None)
        updated = max((u.updated_at for u in rows), default=None)
        body = {
            "universities": [u.doc for u in rows],
            "updated_at": updated.isoformat().replace("+00:00", "Z") if updated else None,
        }
        return GuideResult(etag=etag, body=body)

    async def list_universities(
        self,
        *,
        ownership: str | None,
        category: str | None,
        division: str | None,
        q: str | None,
        page: int,
        per_page: int,
    ) -> UniversityPage:
        try:
            rows, total = await repo.list_universities(
                self._session,
                ownership=ownership,
                category=category,
                division=division,
                q=q,
                offset=(page - 1) * per_page,
                limit=per_page,
            )
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        return UniversityPage(items=[_summary(r) for r in rows], page=page, per_page=per_page, total=total)

    async def university(self, university_id: str) -> dict[str, Any]:
        try:
            row = await repo.get_university(self._session, university_id)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        if row is None:
            raise UniversityNotFoundError(f"No university {university_id} in the guide.")
        return row.doc


def get_service(session: SessionDep) -> GuideService:
    return GuideService(session)


GuideServiceDep = Annotated[GuideService, Depends(get_service)]
