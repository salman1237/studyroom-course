"""Practice from the question bank (F111, D-084). Read-only: nothing here is a mark, a mock or readiness, and nothing
about the student is stored. The file's own row (`raw`) never leaves the server: it calls unchecked answers verified."""

import json
from functools import cache
from pathlib import Path
from typing import Annotated

from fastapi import Depends, Request

from app.core.db import SessionDep
from app.core.errors import AppError
from app.domain.ranked import RankedSets
from app.modules.bank import repo
from app.modules.bank.policy import hidden_questions
from app.modules.bank.repo import Filters
from app.modules.bank.schemas import (
    BankChapter,
    BankQuestionOut,
    BankQuestions,
    BankSubject,
    BankSubjects,
    BankUniversities,
    BankUniversity,
)
from app.modules.courses.schemas import Label

NAMES = Path(__file__).resolve().parents[2] / "domain" / "bank_universities.json"


class BankUniversityNotFoundError(AppError):
    status_code = 404
    code = "bank_university_not_found"


@cache
def names() -> dict[str, Label]:
    data = json.loads(NAMES.read_text(encoding="utf-8"))["universities"]
    return {code: Label.model_validate(name) for code, name in data.items()}


class BankService:
    def __init__(self, session: SessionDep, ranked: RankedSets) -> None:
        self._session = session
        self._ranked = ranked

    async def _filters(self, **given: str | bool | None) -> Filters:
        university = given.get("university")
        if university is not None and university not in names():
            raise BankUniversityNotFoundError(f"No university {university} in the question bank.")
        return Filters(**given, hidden=await hidden_questions(self._session, self._ranked))  # type: ignore[arg-type]

    async def universities(self) -> BankUniversities:
        filters = await self._filters()
        rows = await repo.universities(self._session, filters)
        return BankUniversities(
            items=[
                BankUniversity(code=code, name=names().get(code, Label(en=code, bn=code)), questions=n, verified=v)
                for code, n, v in rows
            ],
            questions=await repo.total(self._session, filters),
        )

    async def subjects(self, university: str | None, asked: str | None) -> BankSubjects:
        found: dict[str, BankSubject] = {}
        filters = await self._filters(university=university, asked=asked)
        for subject, chapter, n, v in await repo.subjects(self._session, filters):
            item = found.setdefault(subject, BankSubject(id=subject, questions=0, verified=0, chapters=[]))
            item.questions += n
            item.verified += v
            if chapter:
                item.chapters.append(BankChapter(name=chapter, questions=n))
        return BankSubjects(items=sorted(found.values(), key=lambda s: (-s.questions, s.id)))

    async def questions(
        self, *, university: str | None, subject: str | None, chapter: str | None, language: str | None,
        verified_only: bool, asked: str | None, seed: str, page: int, per_page: int,
    ) -> BankQuestions:  # fmt: skip
        filters = await self._filters(
            university=university,
            subject=subject,
            chapter=chapter,
            language=language,
            verified_only=verified_only,
            asked=asked,
        )
        rows = await repo.questions(self._session, filters, seed=seed, offset=(page - 1) * per_page, limit=per_page)
        places = await repo.asked(self._session, [q.id for q in rows])
        return BankQuestions(
            items=[
                BankQuestionOut.model_validate({
                    "id": q.id, "subject": q.subject_id, "chapter": q.chapter, "language": q.language,
                    "stem": (q.content or {}).get("stem"), "options": (q.content or {}).get("options"),
                    "passage": (q.content or {}).get("passage"), "explanation": (q.content or {}).get("explanation"),
                    "answer": q.answer, "accepted": q.accepted, "verified": q.verified, "asked": places.get(q.id, []),
                    "times_asked": q.times_asked,
                })
                for q in rows
            ],
            page=page, per_page=per_page, total=await repo.total(self._session, filters),
        )  # fmt: skip


def get_bank_service(request: Request, session: SessionDep) -> BankService:
    return BankService(session, request.app.state.ranked_sets)


BankServiceDep = Annotated[BankService, Depends(get_bank_service)]
