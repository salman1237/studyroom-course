"""The guide's admin panel (F077): the web page at `/admin/guide` and its JSON routes under `/api/v1/admin/guide`.

The page is three static files from `admin_page/`, served with a strict Content-Security-Policy (no inline script,
nothing from another origin), so a document's text can never run as code in an admin's browser. Every admin answer,
errors included, carries `Cache-Control: no-store` (`install_no_store`)."""

import contextlib
from collections.abc import Awaitable, Callable
from datetime import date
from functools import cache
from pathlib import Path
from typing import Annotated

from fastapi import APIRouter, FastAPI, Query, Request, Response, Security
from fastapi import Path as PathParam
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.clients.campus365 import AccessToken, Campus365Client, Campus365Error
from app.core.errors import ErrorEnvelope
from app.modules.auth.cache import IdentityCache, token_key
from app.modules.auth.service import bearer_token
from app.modules.universities.admin import GuideAdminServiceDep, sign_in
from app.modules.universities.deps import GuideAdminDep, guide_admins
from app.modules.universities.schemas import (
    AdminChange,
    AdminDocument,
    AdminSave,
    AdminSaved,
    AdminSession,
    AdminSignIn,
    AdminUniversityRow,
)

PAGE_DIR = Path(__file__).parent / "admin_page"
PAGE_FILES = {
    "": ("index.html", "text/html; charset=utf-8"),
    "admin.js": ("admin.js", "text/javascript; charset=utf-8"),
    "admin.css": ("admin.css", "text/css; charset=utf-8"),
}
PAGE_HEADERS = {
    "Content-Security-Policy": (
        "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self'; "
        "base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
    ),
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "no-referrer",
    "X-Frame-Options": "DENY",
    "Cache-Control": "no-store",
}
UniversityId = Annotated[str, PathParam(pattern=r"^[A-Z][A-Z0-9-]{1,15}$")]


ADMIN_API_PREFIX = "/api/v1/admin/"


def install_no_store(app: FastAPI) -> None:
    """`Cache-Control: no-store` on every admin answer, errors included: a sign-in returns a token, and no shared
    cache or browser history should keep any of it."""

    @app.middleware("http")
    async def no_store(request: Request, call_next: Callable[[Request], Awaitable[Response]]) -> Response:
        response = await call_next(request)
        if request.url.path.startswith(ADMIN_API_PREFIX):
            response.headers["Cache-Control"] = "no-store"
        return response


_bearer = HTTPBearer(auto_error=False, description="A Campus365 access token of a guide admin")
_ERRORS: dict[int | str, dict[str, object]] = {
    401: {"model": ErrorEnvelope},
    403: {"model": ErrorEnvelope},
    503: {"model": ErrorEnvelope},
}

router = APIRouter(prefix="/admin/guide", tags=["guide admin"])
page_router = APIRouter(include_in_schema=False)


def _client(request: Request) -> Campus365Client:
    client: Campus365Client = request.app.state.c365_client
    return client


@router.post("/session", response_model=AdminSession, responses=_ERRORS)
async def create_session(body: AdminSignIn, request: Request) -> AdminSession:
    """Sign in with a Campus365 account on the guide's admin list. 401 `credentials_invalid`; 403 `not_guide_admin`
    (the account is signed out again); 503 `identity_unavailable`. Neither the email nor the password is stored."""
    signed = await sign_in(_client(request), guide_admins(request), body.email, body.password)
    return AdminSession(token=signed.token, uid=signed.uid, username=signed.username)


@router.delete("/session", status_code=204, responses=_ERRORS)
async def delete_session(
    request: Request, _documented: Annotated[HTTPAuthorizationCredentials | None, Security(_bearer)]
) -> Response:
    """Sign out of Campus365 (the page also forgets the token). 401 `auth_required` without a token."""
    await end_session(request)
    return Response(status_code=204)


async def end_session(request: Request) -> None:
    """Forget the bearer token here and sign it out of Campus365 (the guide panel and the console, F081). 401
    `auth_required` without a token."""
    token = bearer_token(request.headers.get("authorization"))
    cache: IdentityCache = request.app.state.identity_cache
    cache.evict(token_key(token))  # stops working here at once, not when the cached identity expires
    with contextlib.suppress(Campus365Error):  # the page forgets the token either way; it expires on its own
        await _client(request).logout(AccessToken.of(token))


@router.get("/universities", response_model=list[AdminUniversityRow], responses=_ERRORS)
async def admin_universities(_admin: GuideAdminDep, service: GuideAdminServiceDep) -> list[AdminUniversityRow]:
    """Every university with its version and who last saved it in the panel."""
    return [
        AdminUniversityRow(
            id=u.id,
            name=u.doc["name"],
            ownership=u.ownership,  # checked by the table's constraint
            category=u.category,  # stored from the validated document
            division=u.division,
            unit_count=len(u.doc.get("units") or []),
            oldest_check=_oldest_check(u.doc),
            version=u.content_hash,
            updated_at=u.updated_at,
            edited_by=u.edited_by,
            edited_at=u.edited_at,
        )
        for u in await service.universities()
    ]


def _oldest_check(doc: dict[str, object]) -> date | None:
    """The earliest source `checked` date of a stored (validated) document; None if it has none readable."""
    sources = doc.get("sources")
    found: list[date] = []
    for source in sources if isinstance(sources, list) else []:
        checked = source.get("checked") if isinstance(source, dict) else None
        if isinstance(checked, str):
            with contextlib.suppress(ValueError):
                found.append(date.fromisoformat(checked))
    return min(found) if found else None


@router.get(
    "/universities/{university_id}",
    response_model=AdminDocument,
    responses={**_ERRORS, 404: {"model": ErrorEnvelope}},
)
async def admin_university(
    university_id: UniversityId, _admin: GuideAdminDep, service: GuideAdminServiceDep
) -> AdminDocument:
    """One university's stored document and its version, to edit."""
    row = await service.university(university_id)
    return AdminDocument(doc=row.doc, version=row.content_hash, edited_by=row.edited_by, edited_at=row.edited_at)


@router.put(
    "/universities/{university_id}",
    response_model=AdminSaved,
    responses={**_ERRORS, 409: {"model": ErrorEnvelope}, 422: {"model": ErrorEnvelope}},
)
async def save_university(
    university_id: UniversityId, body: AdminSave, admin: GuideAdminDep, service: GuideAdminServiceDep
) -> AdminSaved:
    """Add (`version` null) or edit a university with its whole document. 422 `document_invalid` with
    `details.problems`; 409 `edit_conflict` when it was saved since `version` (or already exists, for an add)."""
    saved = await service.save(admin, university_id, body.doc, body.version)
    return AdminSaved(version=saved.version, changed=saved.changed)


@router.get("/changes", response_model=list[AdminChange], responses=_ERRORS)
async def admin_changes(
    _admin: GuideAdminDep,
    service: GuideAdminServiceDep,
    university_id: Annotated[str | None, Query(pattern=r"^[A-Z][A-Z0-9-]{1,15}$")] = None,
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
) -> list[AdminChange]:
    """Saves made in the panel, newest first: who (uid and Campus365 username) and when."""
    return [
        AdminChange(
            id=c.id,
            university_id=c.university_id,
            action=c.action,  # checked by the table's constraint
            by_uid=c.by_uid,
            by_username=username,
            at=c.at,
            before_hash=c.before_hash,
            after_hash=c.after_hash,
        )
        for c, username in await service.changes(university_id, limit)
    ]


@cache
def _page_file(name: str) -> bytes:
    return (PAGE_DIR / name).read_bytes()


@page_router.get("/admin/guide")
@page_router.get("/admin/guide/{name}")
async def admin_page(name: str = "") -> Response:
    """The panel's page and its script and style. Anything else under /admin/guide is 404."""
    found = PAGE_FILES.get(name)
    if found is None:
        return Response(status_code=404, headers=PAGE_HEADERS)
    file_name, media_type = found
    return Response(content=_page_file(file_name), media_type=media_type, headers=PAGE_HEADERS)
