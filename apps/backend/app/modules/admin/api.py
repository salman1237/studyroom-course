"""The admin console's session routes (F081): sign in with Campus365, who am I, sign out.

The console (apps/admin) is a separate static app served on its own domain; its nginx forwards `/api/` here, so it
calls these routes from the same origin. Every answer under `/api/v1/admin/` is `Cache-Control: no-store`
(`install_no_store`). Neither the email nor the password is stored or logged."""

import uuid
from typing import Annotated, Literal

from fastapi import APIRouter, Path, Query, Request, Response, Security
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, ConfigDict

from app.clients.campus365 import Campus365Client
from app.core.errors import ErrorEnvelope
from app.modules.admin.account_deletions import AccountDeletionsServiceDep
from app.modules.admin.content import ContentServiceDep
from app.modules.admin.deps import AdminDep, console_admins, refuse_admin
from app.modules.admin.import_now import ImportNow, StartedBy
from app.modules.admin.overview import OverviewServiceDep
from app.modules.admin.schemas import (
    AccountDeletionItem,
    AccountDeletionPage,
    AdminCourseDetail,
    AdminCourseList,
    AdminOverview,
    CloseAccountDeletion,
    DeleteStudentData,
    DeletionPage,
    DeletionRecord,
    ImportRunDetail,
    ImportRunItem,
    ImportRunPage,
    PaperImportPage,
    RankedList,
    StudentDetail,
    StudentPage,
)
from app.modules.admin.students import StudentsServiceDep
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
_ERRORS_DELETE: dict[int | str, dict[str, object]] = {**_ERRORS_404, 422: {"model": ErrorEnvelope}}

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


@router.post(
    "/import-runs",
    response_model=ImportRunItem,
    status_code=201,
    responses={**_ERRORS, 409: {"model": ErrorEnvelope}},
)
async def import_now(admin: AdminDep, request: Request, service: ContentServiceDep) -> ImportRunItem:
    """Import now (F088): start an import of every published set (the same as the daily sync) and answer with its
    run, stored with who started it; follow it with GET /admin/import-runs/{run_id}. One import at a time: 409
    `import_running` while the daily sync or another Import now runs (nothing is started); 503 `db_unavailable`.
    It only reads the question bank: questions and answer keys still come only from there."""
    starter: ImportNow = request.app.state.import_now
    run_id = await starter.start(StartedBy(uid=admin.uid, username=admin.username))
    return await service.import_run_item(run_id)


@router.get("/import-runs/{run_id}", response_model=ImportRunDetail, responses=_ERRORS_404)
async def import_run(run_id: uuid.UUID, _admin: AdminDep, service: ContentServiceDep) -> ImportRunDetail:
    """One run: each set it tried with the outcome, and for a set not imported the importer's reason and its kind.
    404 `import_run_not_found`."""
    return await service.import_run(run_id)


# Looser than a valid note code (app/importer/bundle.py): a report also lists the catalogue entries it rejected. At
# least one letter, digit or `_`: a code of dots only (`..`) would be folded away by the browser.
NOTE_CODE_PATTERN = r"^[A-Za-z0-9_.\-]*[A-Za-z0-9_][A-Za-z0-9_.\-]*$"


@router.get("/papers/{note_code}/imports", response_model=PaperImportPage, responses=_ERRORS)
async def paper_imports(
    note_code: Annotated[str, Path(pattern=NOTE_CODE_PATTERN, max_length=64)],
    _admin: AdminDep,
    service: ContentServiceDep,
    page: Annotated[int, Query(ge=1)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> PaperImportPage:
    """A paper's import history (F089): every run that tried it or hid it as withdrawn, newest first, with what the
    importer did and printed for it. A note code no run ever named has an empty history (not 404): it may be a set
    the catalogue lists that no run has reached yet."""
    return await service.paper_imports(note_code, page, per_page)


@router.get("/ranked", response_model=RankedList, responses=_ERRORS)
async def ranked(_admin: AdminDep, service: ContentServiceDep) -> RankedList:
    """The ranked-only list as course-service loaded it at start-up (content/ranked/ranked_sets.json, D-060)."""
    return await service.ranked()


# --- F085: students. course-service knows a student by Campus365 uid and username only (Rule B2). --------------------


@router.get("/students", response_model=StudentPage, responses=_ERRORS)
async def students(
    _admin: AdminDep,
    service: StudentsServiceDep,
    q: Annotated[str | None, Query(max_length=100, description="Part of a username, or a whole uid")] = None,
    page: Annotated[int, Query(ge=1)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> StudentPage:
    """Students, most recently seen first, with their attempts per mode and their courses. Console admins and guide
    editors are left out (as in the overview's count)."""
    return await service.students(q, page, per_page)


@router.get("/students/{uid}", response_model=StudentDetail, responses=_ERRORS_404)
async def student(uid: str, _admin: AdminDep, service: StudentsServiceDep) -> StudentDetail:
    """One student: each course with the progress their app shows, their latest attempts (re-graded ones marked),
    and how many question reports and ranked mocks they have. 404 `student_not_found`."""
    return await service.student(uid)


@router.post("/students/{uid}/deletion", response_model=DeletionRecord, status_code=201, responses=_ERRORS_DELETE)
async def delete_student_data(
    uid: str, body: DeleteStudentData, admin: AdminDep, service: StudentsServiceDep
) -> DeletionRecord:
    """Delete this student's course data on a deletion request: the same as the app's DELETE /api/v1/me (attempts
    with their answers and corrections, question reports, ranked mocks and the learner row), in one go. `confirm`
    must be the username as stored (the uid if none). Recorded with who and when; the student is kept only as a uid
    hash. Can't be undone. 404 `student_not_found`, 422 `confirmation_mismatch`: nothing is deleted."""
    return await service.delete_data(uid, body.confirm, admin)


@router.get("/deletions", response_model=DeletionPage, responses=_ERRORS)
async def deletions(
    _admin: AdminDep,
    service: StudentsServiceDep,
    page: Annotated[int, Query(ge=1)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> DeletionPage:
    """Every deletion of a student's course data done from the console, newest first: who, when and how much."""
    return await service.deletions(page, per_page)


# --- F118: requests to delete an account. Campus365 deletes the account itself; course-service can't. ----------------


@router.get("/account-deletions", response_model=AccountDeletionPage, responses=_ERRORS)
async def account_deletions(
    _admin: AdminDep,
    service: AccountDeletionsServiceDep,
    status: Annotated[Literal["open", "closed"], Query()] = "open",
    page: Annotated[int, Query(ge=1)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> AccountDeletionPage:
    """Students' requests to delete their Campus365 account: the open ones, oldest first, or the closed ones, latest
    first (without the uid and username, which closing removes)."""
    return await service.page(opened=status == "open", page=page, per_page=per_page)


@router.post(
    "/account-deletions/{request_id}/close",
    response_model=AccountDeletionItem,
    responses={**_ERRORS_DELETE, 409: {"model": ErrorEnvelope}},
)
async def close_account_deletion(
    request_id: uuid.UUID, body: CloseAccountDeletion, admin: AdminDep, service: AccountDeletionsServiceDep
) -> AccountDeletionItem:
    """Close a request: `deleted` once Campus365 has deleted the account (course data made since the request goes too),
    or `withdrawn` when the student took it back. `confirm` must be the username as stored (the uid if none). The uid
    and username are emptied; who closed it and when stay. 404 `account_deletion_not_found`, 409
    `account_deletion_closed`, 422 `confirmation_mismatch`: nothing changes."""
    return await service.close(request_id, body.outcome, body.confirm, admin)
