"""Courses, their sets and set bundles (FR-11.2, API_Design §2). Read-only.

Bundle caching (API_Design §1): `ETag: "<release>:<source_hash prefix>"` and `Cache-Control: private, max-age=0,
must-revalidate`. A release is immutable (D-021), so release + source hash identify the bytes; `If-None-Match` with a
matching tag (or `*`) → 304 with no body. Phase D bundles include answers and explanations (Q-06).
"""

from dataclasses import dataclass
from typing import Annotated, Any

from fastapi import Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError
from app.modules.courses import repo
from app.modules.courses.models import Course
from app.modules.courses.schemas import CourseDetail, CoursePage, CourseSummary, Label, SetSummary

HASH_PREFIX = 16  # hex characters of the sha256 after "sha256:"
CACHE_CONTROL = "private, max-age=0, must-revalidate"


class CourseNotFoundError(AppError):
    status_code = 404
    code = "course_not_found"


class SetNotFoundError(AppError):
    status_code = 404
    code = "set_not_found"


@dataclass(frozen=True)
class BundleResult:
    etag: str
    bundle: dict[str, Any] | None  # None: the client's copy is current (304)


def etag_for(release: str, source_hash: str) -> str:
    digest = source_hash.removeprefix("sha256:")[:HASH_PREFIX]
    return f'"{release}:{digest}"'


def matches(if_none_match: str | None, etag: str) -> bool:
    """RFC 9110 weak comparison: any listed tag (with or without `W/`) equal to ours, or `*`."""
    if not if_none_match:
        return False
    tags = (t.strip() for t in if_none_match.split(","))
    return any(tag == "*" or tag.removeprefix("W/") == etag for tag in tags)


def _summary(course: Course, set_count: int) -> dict[str, Any]:
    return {
        "id": course.id,
        "university_code": course.university_code,
        "unit_code": course.unit_code,
        "language": course.language,
        "title": Label(en=course.title_en, bn=course.title_bn),
        "set_count": set_count,
    }


class CourseService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    async def list_courses(self, *, page: int, per_page: int) -> CoursePage:
        rows, total = await repo.list_courses(self._session, offset=(page - 1) * per_page, limit=per_page)
        items = [CourseSummary(**_summary(course, n)) for course, n in rows]
        return CoursePage(items=items, page=page, per_page=per_page, total=total)

    async def course(self, course_id: str) -> CourseDetail:
        course = await repo.get_course(self._session, course_id)
        if course is None:
            raise CourseNotFoundError(f"No course {course_id}.")
        sets = await repo.sets_for_course(self._session, course_id)
        return CourseDetail(
            **_summary(course, len(sets)),
            sets=[
                SetSummary(
                    note_code=s.note_code,
                    academic_year=s.academic_year,
                    year_label=Label.model_validate(s.year_label),
                    set_label=s.set_label,
                    language=course.language,  # the importer checks each set's language against its course (D-021)
                    release=s.release,
                    question_count=s.question_count,
                    held_count=s.held_count,
                    bonus_count=s.bonus_count,
                    duration_min=s.duration_min,
                    negative_marking=format(s.negative_marking, "f"),
                    twin_note_code=s.twin_note_code,
                )
                for s in sets
            ],
        )

    async def bundle(self, note_code: str, if_none_match: str | None, release: str | None = None) -> BundleResult:
        """The current release's bundle, or the stored [release] of the set (F052). Hidden or unknown: 404."""
        found = await (
            repo.current_bundle(self._session, note_code)
            if release is None
            else repo.release_bundle(self._session, note_code, release)
        )
        if found is None:
            raise SetNotFoundError(f"No question set {note_code}.")
        etag = etag_for(found.release, found.source_hash)
        return BundleResult(etag=etag, bundle=None if matches(if_none_match, etag) else found.bundle)


def get_course_service(session: SessionDep) -> CourseService:
    return CourseService(session)


CourseServiceDep = Annotated[CourseService, Depends(get_course_service)]
