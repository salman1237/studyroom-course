"""Which questions students do well and badly on (F135, D-106), worked out from the stored answers when asked. No AI,
and no student is named beside a question's figures."""

import uuid
from collections.abc import AsyncIterator, Sequence
from contextlib import asynccontextmanager
from fractions import Fraction
from typing import Annotated, Any

from fastapi import Depends, Request
from sqlalchemy.exc import InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import DatabaseUnavailableError
from app.domain.grading import half_up, round_half_up
from app.modules.insights import repo
from app.modules.insights.repo import Asked, Changed, Key
from app.modules.insights.schemas import (
    AskedQuestion,
    QuestionInsight,
    QuestionInsights,
    Source,
    StudentQuestion,
    StudentQuestions,
)
from app.modules.reports.schemas import ReportedField, ReportedOption


@asynccontextmanager
async def _database() -> AsyncIterator[None]:
    try:
        yield
    except (OperationalError, InterfaceError, OSError, TimeoutError):
        raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None


def _field(field: Any) -> ReportedField | None:
    return None if field is None else ReportedField.model_validate(field)


def _options(options: dict[str, Any]) -> list[ReportedOption]:
    return [
        ReportedOption.model_validate({"letter": letter, "field": ReportedField.model_validate(field)})
        for letter, field in sorted(options.items())
    ]


def _reads_as(question: dict[str, Any] | None) -> tuple[Any, ...] | None:
    """What a student saw and how it is marked: the same means an older answer still counts."""
    if question is None:
        return None
    names = ("passage", "stem", "svg", "options", "answer", "accepted")
    return tuple(question.get(name) for name in names)


# (release, current release) -> the ids that read differently; a stored release never changes
_differ: dict[tuple[uuid.UUID, uuid.UUID], frozenset[str]] = {}


class InsightsService:
    def __init__(self, session: AsyncSession, staff: frozenset[str] = frozenset()) -> None:
        self._session = session
        self._staff = staff

    async def _changed(self, source: Source) -> Changed:
        if source == "bank":
            return frozenset()
        out: set[tuple[uuid.UUID, str]] = set()
        for old, now in await repo.older_releases(self._session):
            if (old, now) not in _differ:
                before = await repo.release_questions(self._session, old)
                after = await repo.release_questions(self._session, now)
                _differ[(old, now)] = frozenset(
                    qid for qid, q in before.items() if _reads_as(q) != _reads_as(after.get(qid))
                )
            out.update((old, qid) for qid in _differ[(old, now)])
        return frozenset(out)

    async def _shown(self, source: Source, keys: Sequence[Key]) -> dict[Key, AskedQuestion]:
        """The questions themselves. One that can't be shown any more is left out."""
        out: dict[Key, AskedQuestion] = {}
        if source == "papers":
            for key, q in (await repo.paper_questions(self._session, keys)).items():
                out[key] = AskedQuestion(
                    source=source, id=q["id"], note_code=key[0], num=q["num"], subject=q["subject"], chapter=None,
                    passage=_field(q.get("passage")), svg=q.get("svg"),
                    stem=ReportedField.model_validate(q["stem"]), options=_options(q["options"]),
                    right=q.get("accepted") or ([q["answer"]] if q.get("answer") else []), verified=True,
                )  # fmt: skip
            return out
        for qid, row in (await repo.bank_questions(self._session, [question for _, question in keys])).items():
            content = row.content or {}
            if not content or row.answer is None:
                continue
            out[("", qid)] = AskedQuestion(
                source=source, id=qid, note_code=None, num=None, subject=row.subject_id, chapter=row.chapter,
                passage=_field(content.get("passage")), svg=None,
                stem=ReportedField.model_validate(content["stem"]), options=_options(content["options"]),
                right=row.accepted or [row.answer], verified=row.verified,
            )  # fmt: skip
        return out

    @_database()
    async def questions(
        self, *, source: Source, subject: str | None, university: str | None, at_least: int, hardest: bool,
        page: int, per_page: int,
    ) -> QuestionInsights:  # fmt: skip
        asked = Asked(source, subject, university, at_least)
        changed = await self._changed(source)
        found, total, subjects = await repo.questions(
            self._session, asked, self._staff, changed, hardest=hardest, offset=(page - 1) * per_page, limit=per_page
        )
        keys = [c.key for c in found]
        shown = await self._shown(source, keys)
        picked = await repo.picks(self._session, source, self._staff, changed, keys) if keys else {}
        items = []
        for c in found:
            question = shown.get(c.key)
            if question is None:
                continue
            chosen = picked[c.key]
            wrong = {letter: n for letter, n in chosen.items() if letter not in question.right}
            items.append(
                QuestionInsight(
                    question=question,
                    students=c.students,
                    correct=c.correct,
                    accuracy=round_half_up(half_up(Fraction(c.correct * 100, c.students), 1), 1),
                    picked=dict(sorted(chosen.items())),
                    top_wrong=min(wrong, key=lambda letter: (-wrong[letter], letter)) if wrong else None,
                )
            )
        return QuestionInsights(
            items=items, page=page, per_page=per_page, total=total, subjects=subjects,
            universities=await repo.universities(self._session, source),
        )  # fmt: skip

    @_database()
    async def of_student(self, uid: str, *, source: Source, page: int, per_page: int) -> StudentQuestions:
        found, total = await repo.of_student(
            self._session, source, uid, await self._changed(source), offset=(page - 1) * per_page, limit=per_page
        )
        shown = await self._shown(source, [m.key for m in found])
        return StudentQuestions(
            items=[
                StudentQuestion(
                    question=shown[m.key], wrong=m.wrong, correct=m.correct, mastered=m.mastered, last_at=m.last_at
                )
                for m in found
                if m.key in shown
            ],
            page=page,
            per_page=per_page,
            total=total,
        )


def get_insights_service(request: Request, session: SessionDep) -> InsightsService:
    return InsightsService(session, request.app.state.guide_admin_uids)  # with ADMIN_UIDS, as in the overview


InsightsServiceDep = Annotated[InsightsService, Depends(get_insights_service)]
