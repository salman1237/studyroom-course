from typing import Annotated

from fastapi import APIRouter, Header, Query, Response
from fastapi.responses import JSONResponse

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.courses.schemas import CourseDetail, CoursePage
from app.modules.courses.service import CACHE_CONTROL, CourseServiceDep

router = APIRouter(tags=["courses"])

_LIST_ERRORS: dict[int | str, dict[str, object]] = {401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}}
_ERRORS: dict[int | str, dict[str, object]] = {**_LIST_ERRORS, 404: {"model": ErrorEnvelope}}


@router.get("/courses", response_model=CoursePage, responses=_LIST_ERRORS)
async def list_courses(
    _learner: CurrentLearnerDep,
    service: CourseServiceDep,
    page: Annotated[int, Query(ge=1)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 20,
) -> CoursePage:
    """Active courses (targets) with how many sets have an imported release."""
    return await service.list_courses(page=page, per_page=per_page)


@router.get("/courses/{course_id}", response_model=CourseDetail, responses=_ERRORS)
async def get_course(course_id: str, _learner: CurrentLearnerDep, service: CourseServiceDep) -> CourseDetail:
    """A course and its sets (current release, counts, duration, negative marking). 404 `course_not_found`."""
    return await service.course(course_id)


@router.get(
    "/sets/{note_code}/bundle",
    responses={
        **_ERRORS,
        200: {
            "description": "The current release's bundle, or the stored `release` asked for "
            "(content/catalog/bundle.schema.json)",
            "content": {"application/json": {"schema": {"type": "object"}}},
        },
        304: {"description": "The copy named in If-None-Match is current"},
    },
)
async def get_bundle(
    note_code: str,
    learner: CurrentLearnerDep,
    service: CourseServiceDep,
    if_none_match: Annotated[str | None, Header()] = None,
    release: Annotated[
        str | None,
        Query(
            max_length=64,
            pattern=r"^[A-Za-z0-9._-]+$",
            description="A stored release of the set instead of the current one (F052: a re-graded attempt's paper)",
        ),
    ] = None,
) -> Response:
    """The set's current bundle (or its stored `release`) with `ETag`; `If-None-Match` with that tag gives 304.
    404 `set_not_found` for a hidden or unknown set or release; a stored `release` of a set the question bank
    withdrew is still served to me if I have an attempt on that set (F079). A ranked-only set (F050) has its answers
    withheld (`answers_withheld: true`) until I have handed in my ranked attempt of it."""
    result = await service.bundle(learner.uid, note_code, if_none_match, release)
    headers = {"ETag": result.etag, "Cache-Control": CACHE_CONTROL}
    if result.bundle is None:
        return Response(status_code=304, headers=headers)
    return JSONResponse(content=result.bundle, headers=headers)
