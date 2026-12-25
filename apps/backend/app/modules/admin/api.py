"""The admin console's session routes (F081): sign in with Campus365, who am I, sign out.

The console (apps/admin) is a separate static app served on its own domain; its nginx forwards `/api/` here, so it
calls these routes from the same origin. Every answer under `/api/v1/admin/` is `Cache-Control: no-store`
(`install_no_store`). Neither the email nor the password is stored or logged."""

from typing import Annotated

from fastapi import APIRouter, Request, Response, Security
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, ConfigDict

from app.clients.campus365 import Campus365Client
from app.core.errors import ErrorEnvelope
from app.modules.admin.deps import AdminDep, console_admins, refuse_admin
from app.modules.admin.overview import OverviewServiceDep
from app.modules.admin.schemas import AdminOverview
from app.modules.universities.admin import sign_in
from app.modules.universities.admin_api import end_session
from app.modules.universities.schemas import AdminSession, AdminSignIn

_bearer = HTTPBearer(auto_error=False, description="A Campus365 access token of an admin")
_ERRORS: dict[int | str, dict[str, object]] = {
    401: {"model": ErrorEnvelope},
    403: {"model": ErrorEnvelope},
    503: {"model": ErrorEnvelope},
}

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
