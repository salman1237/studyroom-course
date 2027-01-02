"""Answers counted per question (F135). A paper's question is (note_code, question_id): its id stays over releases."""

import uuid
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import datetime
from typing import Any

from sqlalchemy import ColumnElement, Subquery, Text, and_, any_, cast, func, literal, select, tuple_
from sqlalchemy.dialects.postgresql import array, distinct_on
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.bank.models import BankAppearance, BankExam, BankQuestion
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course
from app.modules.xp.models import BankPractice, BankPracticeAnswer

_ANSWERED = ("right", "wrong")
Key = tuple[str, str]  # (note_code, or "" for the bank; question id)


@dataclass(frozen=True)
class Asked:
    """Which questions to look at."""

    source: str
    subject: str | None
    university: str | None
    at_least: int


@dataclass(frozen=True)
class Counted:
    key: Key
    students: int
    correct: int


@dataclass(frozen=True)
class Mine:
    key: Key
    wrong: int
    correct: int
    mastered: bool
    last_at: datetime


Changed = frozenset[tuple[uuid.UUID, str]]  # (release id, question id)


def _answers(source: str, staff: frozenset[str], changed: Changed, uid: str | None = None) -> Subquery:
    """Every right or wrong answer to a question shown now, as (uid, note_code, question_id, choice, is_right, at,
    sent, subject, university), marked by the key as it is now: a paper's attempts are re-graded when it is corrected, a
    bank answer is judged here. [changed]: answers to a question that read differently then are left out: their letters
    mean something else. One student's ([uid]) or everyone's but [staff]."""
    if source == "papers":
        query = (
            select(
                Attempt.uid.label("uid"),
                Attempt.note_code.label("note_code"),
                AttemptAnswer.question_id.label("question_id"),
                AttemptAnswer.choice.label("choice"),
                (AttemptAnswer.outcome == "right").label("is_right"),
                Attempt.created_at.label("at"),
                Attempt.submitted_at.label("sent"),
                Question.subject_id.label("subject"),
                Course.university_code.label("university"),
            )
            .join(AttemptAnswer, AttemptAnswer.attempt_id == Attempt.attempt_id)
            .join(QuestionSet, QuestionSet.note_code == Attempt.note_code)
            .join(Course, Course.id == QuestionSet.course_id)
            .join(
                QuestionSetRelease,
                and_(
                    QuestionSetRelease.note_code == QuestionSet.note_code,
                    QuestionSetRelease.release == QuestionSet.current_release,
                ),
            )
            .join(
                Question,
                and_(Question.release_id == QuestionSetRelease.id, Question.id == AttemptAnswer.question_id),
            )
            .where(AttemptAnswer.outcome.in_(_ANSWERED), AttemptAnswer.choice.is_not(None), Question.held.is_(False))
        )
        if changed:
            query = query.where(tuple_(Attempt.release_id, AttemptAnswer.question_id).not_in(list(changed)))
        who: ColumnElement[bool] = Attempt.uid == uid if uid is not None else Attempt.uid.not_in(staff)
        return query.where(who).subquery()
    key = func.coalesce(BankQuestion.accepted, array([cast(BankQuestion.answer, Text)]))
    bank = (
        select(
            BankPractice.uid.label("uid"),
            literal("").label("note_code"),
            BankPracticeAnswer.question_id.label("question_id"),
            BankPracticeAnswer.choice.label("choice"),
            (cast(BankPracticeAnswer.choice, Text) == any_(key)).label("is_right"),
            BankPractice.created_at.label("at"),
            BankPractice.created_at.label("sent"),
            BankQuestion.subject_id.label("subject"),
            literal("").label("university"),
        )
        .join(BankPracticeAnswer, BankPracticeAnswer.practice_id == BankPractice.id)
        .join(BankQuestion, BankQuestion.id == BankPracticeAnswer.question_id)
        .where(BankPracticeAnswer.choice.is_not(None), func.cardinality(BankQuestion.problems) == 0)
    )
    whose: ColumnElement[bool] = BankPractice.uid == uid if uid is not None else BankPractice.uid.not_in(staff)
    return bank.where(whose).subquery()


def _first(a: Subquery) -> Subquery:
    """Each student's first answer to each question: practising one again and again doesn't count it again."""
    return (
        select(a)
        .ext(distinct_on(a.c.uid, a.c.note_code, a.c.question_id))
        .order_by(a.c.uid, a.c.note_code, a.c.question_id, a.c.at, a.c.sent)
        .subquery()
    )


def _counted(asked: Asked, staff: frozenset[str], changed: Changed) -> Subquery:
    """(note_code, question_id, subject, university, students, correct)."""
    first = _first(_answers(asked.source, staff, changed))
    students = func.count()
    shown = (
        select(
            first.c.note_code,
            first.c.question_id,
            first.c.subject,
            first.c.university,
            students.label("students"),
            func.count().filter(first.c.is_right).label("correct"),
        )
        .group_by(first.c.note_code, first.c.question_id, first.c.subject, first.c.university)
        .having(students >= asked.at_least)
    )
    return shown.subquery()


async def older_releases(session: AsyncSession) -> list[tuple[uuid.UUID, uuid.UUID]]:
    """(release, its paper's current release) for each older one that still has attempts."""
    current = aliased(QuestionSetRelease)
    rows = await session.execute(
        select(Attempt.release_id, current.id)
        .join(QuestionSet, QuestionSet.note_code == Attempt.note_code)
        .join(current, and_(current.note_code == QuestionSet.note_code, current.release == QuestionSet.current_release))
        .where(Attempt.release_id != current.id)
        .distinct()
    )
    return [(old, now) for old, now in rows]


async def release_questions(session: AsyncSession, release_id: uuid.UUID) -> dict[str, dict[str, Any]]:
    found = await session.scalar(
        select(QuestionSetRelease.bundle["questions"]).where(QuestionSetRelease.id == release_id)
    )
    return {q["id"]: q for q in found or []}


async def universities(session: AsyncSession, source: str) -> list[str]:
    if source == "papers":
        return list(await session.scalars(select(Course.university_code).distinct().order_by(Course.university_code)))
    return list(await session.scalars(select(BankExam.university).distinct().order_by(BankExam.university)))


async def questions(
    session: AsyncSession, asked: Asked, staff: frozenset[str], changed: Changed, *, hardest: bool,
    offset: int, limit: int,
) -> tuple[list[Counted], int, list[str]]:  # fmt: skip
    """A page of them, how many there are, and every subject they are in."""
    every = _counted(asked, staff, changed)
    query = select(every)
    if asked.university is not None and asked.source == "papers":
        query = query.where(every.c.university == asked.university)
    elif asked.university is not None:
        there = (
            select(BankAppearance.question_id)
            .join(BankExam, BankExam.id == BankAppearance.exam_id)
            .where(BankExam.university == asked.university, BankAppearance.same_question)
        )
        query = query.where(every.c.question_id.in_(there))
    here = query.subquery()
    subjects = list(await session.scalars(select(here.c.subject).distinct().order_by(here.c.subject)))
    page = select(here) if asked.subject is None else select(here).where(here.c.subject == asked.subject)
    total = await session.scalar(select(func.count()).select_from(page.subquery()))
    share = here.c.correct * 1.0 / here.c.students
    rows = await session.execute(
        page.order_by(
            share.asc() if hardest else share.desc(), here.c.students.desc(), here.c.note_code, here.c.question_id
        )
        .offset(offset)
        .limit(limit)
    )
    found = [Counted((r.note_code, r.question_id), int(r.students), int(r.correct)) for r in rows]
    return found, int(total or 0), subjects


async def picks(
    session: AsyncSession, source: str, staff: frozenset[str], changed: Changed, keys: Sequence[Key]
) -> dict[Key, dict[str, int]]:
    """For each question, how many students chose each option first."""
    a = _answers(source, staff, changed)
    asked = select(a).where(tuple_(a.c.note_code, a.c.question_id).in_(list(keys))).subquery()
    first = _first(asked)
    rows = await session.execute(
        select(first.c.note_code, first.c.question_id, first.c.choice, func.count()).group_by(
            first.c.note_code, first.c.question_id, first.c.choice
        )
    )
    out: dict[Key, dict[str, int]] = {key: {} for key in keys}
    for note_code, question, choice, n in rows:
        out[(note_code, question)][choice] = int(n)
    return out


async def of_student(
    session: AsyncSession, source: str, uid: str, changed: Changed, *, offset: int, limit: int
) -> tuple[list[Mine], int]:
    """The questions this student has answered wrong at least once: still wrong first, then the most often wrong."""
    a = _answers(source, frozenset(), changed, uid)
    wrong = func.count().filter(a.c.is_right.is_(False))
    newest = (
        select(a.c.note_code, a.c.question_id, a.c.is_right)
        .ext(distinct_on(a.c.note_code, a.c.question_id))
        .order_by(a.c.note_code, a.c.question_id, a.c.at.desc(), a.c.sent.desc())
        .subquery()
    )
    counted = (
        select(
            a.c.note_code,
            a.c.question_id,
            wrong.label("wrong"),
            func.count().filter(a.c.is_right).label("correct"),
            func.max(a.c.sent).label("last_at"),
        )
        .group_by(a.c.note_code, a.c.question_id)
        .having(wrong > 0)
        .subquery()
    )
    total = await session.scalar(select(func.count()).select_from(counted))
    rows = await session.execute(
        select(counted, newest.c.is_right.label("mastered"))
        .join(
            newest,
            and_(newest.c.note_code == counted.c.note_code, newest.c.question_id == counted.c.question_id),
        )
        .order_by(
            newest.c.is_right, counted.c.wrong.desc(), counted.c.last_at.desc(),
            counted.c.note_code, counted.c.question_id,
        )
        .offset(offset)
        .limit(limit)
    )  # fmt: skip
    return [
        Mine((r.note_code, r.question_id), int(r.wrong), int(r.correct), bool(r.mastered), r.last_at) for r in rows
    ], int(total or 0)


async def paper_questions(session: AsyncSession, keys: Sequence[Key]) -> dict[Key, dict[str, Any]]:
    """Each as its paper's current release has it: the bundle's own question."""
    wanted = {note for note, _ in keys}
    rows = await session.execute(
        select(QuestionSetRelease.note_code, QuestionSetRelease.bundle["questions"])
        .join(
            QuestionSet,
            and_(
                QuestionSet.note_code == QuestionSetRelease.note_code,
                QuestionSet.current_release == QuestionSetRelease.release,
            ),
        )
        .where(QuestionSetRelease.note_code.in_(wanted))
    )
    known = set(keys)
    return {(note, q["id"]): q for note, questions in rows for q in questions or [] if (note, q["id"]) in known}


async def bank_questions(session: AsyncSession, ids: Sequence[str]) -> dict[str, BankQuestion]:
    rows = await session.scalars(select(BankQuestion).where(BankQuestion.id.in_(ids)))
    return {q.id: q for q in rows}
