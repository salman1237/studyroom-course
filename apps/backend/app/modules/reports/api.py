"""POST /api/v1/reports (a student) and /api/v1/admin/reports (staff: the guide admin list, Q-39). Admin answers
carry `Cache-Control: no-store` (universities.admin_api.install_no_store covers /api/v1/admin/)."""

import uuid
from typing import Annotated, Literal

from fastapi import APIRouter, Query, Response

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.reports.schemas import AdminReportDetail, AdminReportList, ReportIn, ReportOut
from app.modules.reports.service import ReportServiceDep
from app.modules.universities.deps import GuideAdminDep

router = APIRouter(tags=["reports"])
admin_router = APIRouter(prefix="/admin/reports", tags=["reports admin"])

_AUTH: dict[int | str, dict[str, object]] = {401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}}
_STAFF: dict[int | str, dict[str, object]] = {**_AUTH, 403: {"model": ErrorEnvelope}}


@router.post(
    "/reports",
    status_code=201,
    response_model=ReportOut,
    responses={**_AUTH, 200: {"model": ReportOut}, 404: {"model": ErrorEnvelope}, 422: {"model": ErrorEnvelope}},
)
async def report_question(
    body: ReportIn, learner: CurrentLearnerDep, service: ReportServiceDep, response: Response
) -> ReportOut:
    """Report one question of the release I saw: 201 a new report; 200 when my open report on that question was
    replaced by this one. 404 `question_not_found` when the release has no such question."""
    stored, new = await service.report(learner, body)
    if not new:
        response.status_code = 200
    return stored


@admin_router.get("", response_model=AdminReportList, responses=_STAFF)
async def admin_reports(
    _staff: GuideAdminDep,
    service: ReportServiceDep,
    status: Annotated[Literal["open", "done", "all"], Query()] = "open",
    limit: Annotated[int, Query(ge=1, le=500)] = 200,
) -> AdminReportList:
    """Reports newest first, open ones by default (`?status=done`, `?status=all`); never who reported."""
    return await service.listed(None if status == "all" else status, limit)


@admin_router.get("/{report_id}", response_model=AdminReportDetail, responses={**_STAFF, 404: {"model": ErrorEnvelope}})
async def admin_report(report_id: uuid.UUID, _staff: GuideAdminDep, service: ReportServiceDep) -> AdminReportDetail:
    """One report (F084): the question exactly as imported in the release the student saw, with its key, and how the
    attempts of that release answered it; never who reported. 404 `report_not_found`."""
    return await service.detail(report_id)


@admin_router.post("/{report_id}/done", status_code=204, responses={**_STAFF, 404: {"model": ErrorEnvelope}})
async def close_report(report_id: uuid.UUID, staff: GuideAdminDep, service: ReportServiceDep) -> Response:
    """Mark a report done (who and when are kept). Again is fine; an unknown id is 404 `report_not_found`."""
    await service.done(staff, report_id)
    return Response(status_code=204)
