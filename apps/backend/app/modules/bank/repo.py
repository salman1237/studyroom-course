"""Read-only queries over the question bank. Only a ready question (no `problems`) ever leaves it."""

from collections.abc import Sequence
from dataclasses import dataclass
from typing import Any

from sqlalchemy import ARRAY, ColumnElement, Integer, Text, all_, cast, func, select, tuple_
from sqlalchemy.dialects.postgresql import array
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import load_only

from app.modules.bank.models import BankAppearance, BankExam, BankQuestion
from app.modules.content.models import QuestionSet, QuestionSetRelease


@dataclass(frozen=True)
class Filters:
    university: str | None = None
    subject: str | None = None
    chapter: str | None = None
    language: str | None = None
    verified_only: bool = False
    # "repeated": came in two different tests or more; "once": in one (app/domain/sittings.py); unknown is neither
    asked: str | None = None
    # a ranked-only paper keeps its answers on the server (policy.py)
    hidden: frozenset[str] = frozenset()


def _ready(filters: Filters) -> list[ColumnElement[bool]]:
    where: list[ColumnElement[bool]] = [func.cardinality(BankQuestion.problems) == 0]
    if filters.university is not None:
        asked_there = (
            select(BankAppearance.question_id)
            .join(BankExam, BankExam.id == BankAppearance.exam_id)
            .where(BankExam.university == filters.university, BankAppearance.same_question)
        )
        where.append(BankQuestion.id.in_(asked_there))
    if filters.subject is not None:
        where.append(BankQuestion.subject_id == filters.subject)
    if filters.chapter is not None:
        where.append(BankQuestion.chapter == filters.chapter)
    if filters.language is not None:
        where.append(BankQuestion.language == filters.language)
    if filters.verified_only:
        where.append(BankQuestion.verified.is_(True))
    if filters.asked is not None:
        again = BankQuestion.times_asked >= 2
        where.append(again if filters.asked == "repeated" else BankQuestion.times_asked == 1)
    if filters.hidden:
        where.append(BankQuestion.id != all_(cast(array(sorted(filters.hidden)), ARRAY(Text))))
    return where


# Only what is served is read: the file's own row never even leaves the database.
_SERVED = (
    BankQuestion.id, BankQuestion.subject_id, BankQuestion.chapter, BankQuestion.language, BankQuestion.content,
    BankQuestion.answer, BankQuestion.accepted, BankQuestion.verified, BankQuestion.times_asked,
)  # fmt: skip

_VERIFIED = func.coalesce(func.sum(cast(BankQuestion.verified, Integer)), 0)


async def total(session: AsyncSession, filters: Filters) -> int:
    return await session.scalar(select(func.count()).select_from(BankQuestion).where(*_ready(filters))) or 0


async def universities(session: AsyncSession, filters: Filters) -> list[tuple[str, int, int]]:
    asked = (
        select(BankExam.university, BankAppearance.question_id)
        .join(BankExam, BankExam.id == BankAppearance.exam_id)
        .where(BankAppearance.same_question)
        .distinct()
        .subquery()
    )
    count = func.count()
    rows = await session.execute(
        select(asked.c.university, count, _VERIFIED)
        .join(BankQuestion, BankQuestion.id == asked.c.question_id)
        .where(*_ready(filters))
        .group_by(asked.c.university)
        .order_by(count.desc(), asked.c.university)
    )
    return [(code, int(n), int(v)) for code, n, v in rows]


async def subjects(session: AsyncSession, filters: Filters) -> list[tuple[str, str | None, int, int]]:
    count = func.count()
    rows = await session.execute(
        select(BankQuestion.subject_id, BankQuestion.chapter, count, _VERIFIED)
        .where(*_ready(filters))
        .group_by(BankQuestion.subject_id, BankQuestion.chapter)
        .order_by(count.desc(), BankQuestion.chapter)
    )
    return [(subject, chapter, int(n), int(v)) for subject, chapter, n, v in rows]


async def questions(
    session: AsyncSession, filters: Filters, *, seed: str, offset: int, limit: int
) -> Sequence[BankQuestion]:
    """The questions in an order of their own for each [seed], so pages of one practice never repeat a question."""
    rows = await session.scalars(
        select(BankQuestion)
        .options(load_only(*_SERVED, raiseload=True))
        .where(*_ready(filters))
        .order_by(func.md5(BankQuestion.id + seed), BankQuestion.id)
        .offset(offset)
        .limit(limit)
    )
    return rows.all()


async def asked(session: AsyncSession, ids: Sequence[str]) -> dict[str, list[dict[str, Any]]]:
    """The different tests each question came in, newest first."""
    rows = await session.execute(
        select(BankAppearance.question_id, BankExam.university, BankExam.unit, BankExam.session)
        .join(BankExam, BankExam.id == BankAppearance.exam_id)
        .where(BankAppearance.question_id.in_(ids), BankAppearance.tagged)
        .distinct()
        .order_by(BankExam.session.desc(), BankExam.university, BankExam.unit)
    )
    found: dict[str, list[dict[str, Any]]] = {}
    for question, university, unit, session_name in rows:
        found.setdefault(question, []).append({"university": university, "unit": unit, "session": session_name})
    return found


# --- for the ranked-only papers (policy.py)


async def loaded_at(session: AsyncSession) -> object:
    return await session.scalar(select(func.max(BankQuestion.imported_at)))


async def releases(session: AsyncSession, codes: frozenset[str]) -> frozenset[tuple[str, str | None]]:
    rows = await session.execute(
        select(QuestionSet.note_code, QuestionSet.current_release).where(QuestionSet.note_code.in_(codes))
    )
    return frozenset((code, release) for code, release in rows)


async def paper_stems(session: AsyncSession, codes: frozenset[str]) -> list[str]:
    """The stems of every stored release of these papers."""
    bundles = await session.scalars(
        select(QuestionSetRelease.bundle["questions"]).where(QuestionSetRelease.note_code.in_(codes))
    )
    return [q["stem"]["html"] for questions in bundles for q in questions or []]


async def ready_stems(session: AsyncSession) -> list[tuple[str, str]]:
    rows = await session.execute(select(BankQuestion.id, BankQuestion.stem).where(*_ready(Filters())))
    return [(qid, stem) for qid, stem in rows]


async def asked_at(session: AsyncSession, places: frozenset[tuple[str, str]]) -> set[str]:
    rows = await session.scalars(
        select(BankAppearance.question_id)
        .join(BankExam, BankExam.id == BankAppearance.exam_id)
        .where(tuple_(BankExam.university, BankExam.session).in_(sorted(places)))
    )
    return set(rows)
