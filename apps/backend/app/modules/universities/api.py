from typing import Annotated

from fastapi import APIRouter, Header, Query, Response
from fastapi.responses import JSONResponse

from app.core.errors import ErrorEnvelope
from app.modules.universities.document import Category, Division, Ownership, University
from app.modules.universities.schemas import Guide, UniversityPage
from app.modules.universities.service import CACHE_CONTROL, GuideServiceDep

router = APIRouter(tags=["guide"])

_ERRORS: dict[int | str, dict[str, object]] = {503: {"model": ErrorEnvelope}}


@router.get(
    "/guide",
    response_model=Guide,
    responses={**_ERRORS, 304: {"description": "The copy named in If-None-Match is current"}},
)
async def get_guide(service: GuideServiceDep, if_none_match: Annotated[str | None, Header()] = None) -> Response:
    """The whole university admission guide (public) with `ETag`; `If-None-Match` with that tag gives 304."""
    result = await service.guide(if_none_match)
    headers = {"ETag": result.etag, "Cache-Control": CACHE_CONTROL}
    if result.body is None:
        return Response(status_code=304, headers=headers)
    return JSONResponse(content=result.body, headers=headers)


@router.get("/universities", response_model=UniversityPage, responses=_ERRORS)
async def list_universities(
    service: GuideServiceDep,
    ownership: Ownership | None = None,
    category: Category | None = None,
    division: Division | None = None,
    q: Annotated[str | None, Query(min_length=1, max_length=64, description="Part of a name or code")] = None,
    page: Annotated[int, Query(ge=1)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> UniversityPage:
    """Universities of the guide (public), sorted by English name, filtered by ownership, category, division or a
    name; 422 for an unknown filter value."""
    return await service.list_universities(
        ownership=ownership, category=category, division=division, q=q, page=page, per_page=per_page
    )


@router.get(
    "/universities/{university_id}",
    response_model=University,
    responses={**_ERRORS, 404: {"model": ErrorEnvelope}},
)
async def get_university(university_id: str, service: GuideServiceDep) -> Response:
    """One university's guide page (public), as stored. 404 `university_not_found`."""
    return JSONResponse(content=await service.university(university_id))
