from typing import Annotated, Literal

from fastapi import APIRouter, Path, Query

from app.core.errors import ErrorEnvelope
from app.modules.admin.deps import AdminDep
from app.modules.insights.schemas import QuestionInsights, Source, StudentQuestions
from app.modules.insights.service import InsightsServiceDep

router = APIRouter(prefix="/admin", tags=["admin"])

_ERRORS: dict[int | str, dict[str, object]] = {
    401: {"model": ErrorEnvelope},
    403: {"model": ErrorEnvelope},
    503: {"model": ErrorEnvelope},
}
_Name = Annotated[str | None, Query(max_length=60, pattern=r"^[A-Za-z0-9_\-]+$")]
_Page = Annotated[int, Query(ge=1, le=10_000)]
_PerPage = Annotated[int, Query(ge=1, le=50)]


@router.get("/insights/questions", response_model=QuestionInsights, responses=_ERRORS)
async def question_insights(
    _admin: AdminDep,
    service: InsightsServiceDep,
    source: Source = "papers",
    order: Literal["hardest", "easiest"] = "hardest",
    subject: _Name = None,
    university: _Name = None,
    at_least: Annotated[int, Query(ge=1, le=100_000, description="Answered by at least this many students")] = 1,
    page: _Page = 1,
    per_page: _PerPage = 20,
) -> QuestionInsights:
    """The questions students get wrong, or right, the most. Each student counts once per question, with their first
    answer. Questions under review, or no longer in the current paper or bank, are left out."""
    return await service.questions(
        source=source, subject=subject, university=university, at_least=at_least, hardest=order == "hardest",
        page=page, per_page=per_page,
    )  # fmt: skip


@router.get("/insights/students/{uid}/questions", response_model=StudentQuestions, responses=_ERRORS)
async def student_questions(
    _admin: AdminDep,
    service: InsightsServiceDep,
    uid: Annotated[str, Path(min_length=1, max_length=100)],
    source: Source = "papers",
    page: _Page = 1,
    per_page: _PerPage = 20,
) -> StudentQuestions:
    """The questions one student has answered wrong, those still wrong first. An unknown student has none."""
    return await service.of_student(uid, source=source, page=page, per_page=per_page)
