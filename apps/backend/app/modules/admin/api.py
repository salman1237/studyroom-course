"""The admin console's session routes (F081): sign in with Campus365, who am I, sign out.

The console (apps/admin) is a separate static app served on its own domain; its nginx forwards `/api/` here, so it
calls these routes from the same origin. Every answer under `/api/v1/admin/` is `Cache-Control: no-store`
(`install_no_store`). Neither the email nor the password is stored or logged."""

import uuid
from typing import Annotated

from fastapi import APIRouter, Query, Request, Response, Security
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, ConfigDict

from app.clients.campus365 import Campus365Client
from app.core.errors import ErrorEnvelope
from app.modules.admin.content import ContentServiceDep
from app.modules.admin.deps import AdminDep, console_admins, refuse_admin
from app.modules.admin.overview import OverviewServiceDep
from app.modules.admin.schemas import (
    AdminCourseDetail,
    AdminCourseList,
    AdminOverview,
    ImportRunDetail,
    ImportRunPage,
    RankedList,
)
from app.modules.universities.admin import sign_in
from app.modules.universities.admin_api import end_session
from app.modules.universities.schemas import AdminSession, AdminSignIn

_bearer = HTTPBearer(auto_error=False, description="A Campus365 access token of an admin")
_ERRORS: dict[int | str, dict[str, object]] = {
    401: {"model": ErrorEnvelope},
    403: {"model": ErrorEnvelope},
    503: {"model": ErrorEnvelope},
}
_ERRORS_404: dict[int | str, dict[str, object]] = {**_ERRORS, 404: {"model": ErrorEnvelope}}

router = APIRouter(prefix="/admin", tags=["admin"])


class AdminMe(BaseModel):
    model_config = ConfigDict(extra="forbid")
    uid: str
    username: str | None


@router.post("/session", response_model=AdminSession, responses=_ERRORS)
async def create_session(body: AdminSignIn, request: Request) -> AdminSession:
    """Sign in with a Campus365 account in `ADMIN_UIDS`. 401 `credentials_invalid`; 403 `not_admin` with
    `details.uid` (the account is signed out again); 503 `identity_unavailable`."""
    client: Campus365Client = request.app.state.c365_client
    signed = await sign_in(client, console_admins(request), body.email, body.password, refuse_admin, "admin_refused")
    return AdminSession(token=signed.token, uid=signed.uid, username=signed.username)


@router.get("/me", response_model=AdminMe, responses=_ERRORS)
async def me(admin: AdminDep) -> AdminMe:
    """The signed-in admin, checked with Campus365 now: the console calls it when it opens with a saved session."""
    return AdminMe(uid=admin.uid, username=admin.username)


@router.delete("/session", status_code=204, responses=_ERRORS)
async def delete_session(
    request: Request, _documented: Annotated[HTTPAuthorizationCredentials | None, Security(_bearer)]
) -> Response:
    """Sign out of Campus365 (the console also forgets the token). 401 `auth_required` without a token."""
    await end_session(request)
    return Response(status_code=204)


@router.get("/overview", response_model=AdminOverview, responses=_ERRORS)
async def overview(_admin: AdminDep, service: OverviewServiceDep) -> AdminOverview:
    """The console's overview (F082): live courses and papers, hidden papers, students (total and seen in 7 days),
    open question reports, attempts handed in per Dhaka day for 14 days by mode, and the importer's last runs with
    the next daily sync. Counted from stored rows."""
    return await service.overview()


# --- F083: courses & papers, read-only. There is no route here that changes content (Rule A1, D-060). ---------------


@router.get("/courses", response_model=AdminCourseList, responses=_ERRORS)
async def courses(_admin: AdminDep, service: ContentServiceDep) -> AdminCourseList:
    """Every stored course with its live and hidden papers and the held questions in their current releases."""
    return await service.courses()


@router.get("/courses/{course_id}", response_model=AdminCourseDetail, responses=_ERRORS_404)
async def course(course_id: str, _admin: AdminDep, service: ContentServiceDep) -> AdminCourseDetail:
    """One course's papers, each with every stored release and its held question numbers: never the questions,
    options or answer keys. 404 `course_not_found`."""
    return await service.course(course_id)


@router.get("/import-runs", response_model=ImportRunPage, responses=_ERRORS)
async def import_runs(
    _admin: AdminDep,
    service: ContentServiceDep,
    page: Annotated[int, Query(ge=1)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> ImportRunPage:
    """Importer runs, newest first, with their counts (as in the overview)."""
    return await service.import_runs(page, per_page)


@router.get("/import-runs/{run_id}", response_model=ImportRunDetail, responses=_ERRORS_404)
async def import_run(run_id: uuid.UUID, _admin: AdminDep, service: ContentServiceDep) -> ImportRunDetail:
    """One run: each set it tried with the outcome, and for a set not imported the importer's reason and its kind.
    404 `import_run_not_found`."""
    return await service.import_run(run_id)


@router.get("/ranked", response_model=RankedList, responses=_ERRORS)
async def ranked(_admin: AdminDep, service: ContentServiceDep) -> RankedList:
    """The ranked-only list as course-service loaded it at start-up (content/ranked/ranked_sets.json, D-060)."""
    return await service.ranked()
