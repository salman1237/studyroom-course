from typing import Annotated, Literal

from fastapi import APIRouter, Query

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.bank.schemas import BankQuestions, BankSubjects, BankUniversities
from app.modules.bank.service import BankServiceDep

router = APIRouter(prefix="/bank", tags=["bank"])

_LIST_ERRORS: dict[int | str, dict[str, object]] = {401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}}
_ERRORS: dict[int | str, dict[str, object]] = {**_LIST_ERRORS, 404: {"model": ErrorEnvelope}}

_PLAIN = r"^[^\x00-\x1f]*$"  # PostgreSQL text holds no NUL
AskedAgain = Annotated[
    Literal["repeated", "once"] | None,
    Query(description="repeated: came in two different tests or more; once: in one; left out: both"),
]
University = Annotated[str | None, Query(max_length=40, pattern=_PLAIN, examples=["DU"])]


@router.get("/universities", response_model=BankUniversities, responses=_LIST_ERRORS)
async def list_universities(_learner: CurrentLearnerDep, service: BankServiceDep) -> BankUniversities:
    """The universities and admission tests the question bank has ready questions of, the most questions first."""
    return await service.universities()


@router.get("/subjects", response_model=BankSubjects, responses=_ERRORS)
async def list_subjects(
    _learner: CurrentLearnerDep, service: BankServiceDep, university: University = None, asked: AskedAgain = None
) -> BankSubjects:
    """The subjects and chapters with ready questions, of one university or of all, repeated or not.
    404 `bank_university_not_found`."""
    return await service.subjects(university, asked)


@router.get("/questions", response_model=BankQuestions, responses=_ERRORS)
async def list_questions(
    _learner: CurrentLearnerDep,
    service: BankServiceDep,
    seed: Annotated[
        str, Query(min_length=1, max_length=40, pattern=_PLAIN, description="Any text; one per practice, for its order")
    ],
    university: University = None,
    subject: Annotated[str | None, Query(max_length=60, pattern=_PLAIN)] = None,
    chapter: Annotated[str | None, Query(max_length=200, pattern=_PLAIN)] = None,
    language: Literal["bn", "en"] | None = None,
    verified_only: bool = False,
    asked: AskedAgain = None,
    page: Annotated[int, Query(ge=1, le=100_000)] = 1,
    per_page: Annotated[int, Query(ge=1, le=50)] = 20,
) -> BankQuestions:
    """Practice questions with their answers, shuffled by `seed`: the pages of one seed never repeat a question. For
    practice only, never a mark. A question whose `verified` is false must be shown with the words that its answer is
    not verified yet. Nothing about the student is stored. 404 `bank_university_not_found`."""
    return await service.questions(
        university=university, subject=subject, chapter=chapter, language=language, verified_only=verified_only,
        asked=asked, seed=seed, page=page, per_page=per_page,
    )  # fmt: skip
