"""Read-only queries for courses, sets and bundles.

Visible (D-024): an active course, and a set of it that is PUBLISHED and whose `current_release` names a stored
release (the importer only imports PUBLISHED notes; the filter keeps a set hidden if that ever changes). Every query
uses the same rule, so the list's `set_count`, the detail's `sets` and the bundle route always agree."""

from dataclasses import dataclass
from decimal import Decimal
from typing import Any

from sqlalchemy import Integer, and_, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.attempts.models import Attempt
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course

PUBLISHED = "PUBLISHED"


@dataclass(frozen=True)
class SetRow:
    note_code: str
    academic_year: str
    year_label: dict[str, str]
    set_label: str | None
    twin_note_code: str | None
    release: str
    question_count: int
    held_count: int
    bonus_count: int
    bonus_only_count: int
    duration_min: int
    negative_marking: Decimal
    mark_per_correct: Decimal | None


@dataclass(frozen=True)
class BundleRow:
    release: str
    source_hash: str
    bundle: dict[str, Any]


def visible_sets() -> Any:
    """(note_code, course_id, release id) of every visible set, joined to its current release and active course."""
    return (
        select(
            QuestionSet.note_code,
            QuestionSet.course_id,
            QuestionSetRelease.id.label("release_id"),
        )
        .join(
            QuestionSetRelease,
            and_(
                QuestionSetRelease.note_code == QuestionSet.note_code,
                QuestionSetRelease.release == QuestionSet.current_release,
            ),
        )
        .join(Course, Course.id == QuestionSet.course_id)
        .where(QuestionSet.status == PUBLISHED, Course.is_active)
    )


async def list_courses(session: AsyncSession, *, offset: int, limit: int) -> tuple[list[tuple[Course, int]], int]:
    visible = visible_sets().subquery()
    released = select(visible.c.course_id, func.count().label("n")).group_by(visible.c.course_id).subquery()
    total = await session.scalar(select(func.count()).select_from(Course).where(Course.is_active))
    rows = await session.execute(
        select(Course, func.coalesce(released.c.n, 0))
        .outerjoin(released, released.c.course_id == Course.id)
        .where(Course.is_active)
        .order_by(Course.university_code, Course.unit_code, Course.language, Course.id)
        .offset(offset)
        .limit(limit)
    )
    return [(course, int(n)) for course, n in rows], int(total or 0)


async def get_course(session: AsyncSession, course_id: str) -> Course | None:
    return await session.scalar(select(Course).where(Course.id == course_id, Course.is_active))


async def sets_for_course(session: AsyncSession, course_id: str) -> list[SetRow]:
    visible = visible_sets().where(QuestionSet.course_id == course_id).subquery()
    counts = (
        select(
            Question.release_id,
            func.count().label("total"),
            func.sum(Question.held.cast(Integer)).label("held"),
            func.sum(Question.bonus.cast(Integer)).label("bonus"),
            # bonus only (Q-14, F078): a bonus question without an answer key, not held
            func.sum(and_(Question.bonus, ~Question.held, Question.answer.is_(None)).cast(Integer)).label("bonus_only"),
        )
        .where(Question.release_id.in_(select(visible.c.release_id)))  # only this course's current releases
        .group_by(Question.release_id)
        .subquery()
    )
    twins = visible_sets().subquery()  # a twin that is not served is reported as none (D-024)
    rows = await session.execute(
        select(
            QuestionSet,
            QuestionSetRelease.release,
            QuestionSetRelease.duration_min,
            QuestionSetRelease.negative_marking,
            QuestionSetRelease.mark_per_correct,
            QuestionSetRelease.bundle["academic_year"],  # only this key leaves the DB, not the whole bundle
            twins.c.note_code,
            counts.c.total,
            counts.c.held,
            counts.c.bonus,
            counts.c.bonus_only,
        )
        .join(visible, visible.c.note_code == QuestionSet.note_code)
        .join(QuestionSetRelease, QuestionSetRelease.id == visible.c.release_id)
        .outerjoin(twins, twins.c.note_code == QuestionSet.twin_note_code)
        .outerjoin(counts, counts.c.release_id == QuestionSetRelease.id)
        .order_by(QuestionSet.academic_year.desc(), QuestionSet.note_code)
    )
    return [
        SetRow(
            note_code=qs.note_code,
            academic_year=qs.academic_year,
            year_label=year_label,
            set_label=qs.set_label,
            twin_note_code=twin,
            release=release,
            question_count=int(total or 0),
            held_count=int(held or 0),
            bonus_count=int(bonus or 0),
            bonus_only_count=int(bonus_only or 0),
            duration_min=duration_min,
            negative_marking=negative_marking,
            mark_per_correct=mark_per_correct,
        )
        for (
            qs,
            release,
            duration_min,
            negative_marking,
            mark_per_correct,
            year_label,
            twin,
            total,
            held,
            bonus,
            bonus_only,
        ) in rows
    ]


async def release_bundle(session: AsyncSession, note_code: str, release: str) -> BundleRow | None:
    """A stored release of a visible set, current or not (F052: the phone takes a re-graded attempt's own paper)."""
    visible = visible_sets().where(QuestionSet.note_code == note_code).subquery()
    row = await session.execute(
        select(QuestionSetRelease.release, QuestionSetRelease.source_hash, QuestionSetRelease.bundle).where(
            QuestionSetRelease.note_code == note_code,
            QuestionSetRelease.release == release,
            QuestionSetRelease.note_code.in_(select(visible.c.note_code)),
        )
    )
    found = row.first()
    return BundleRow(release=found[0], source_hash=found[1], bundle=found[2]) if found else None


async def stored_release_bundle(session: AsyncSession, note_code: str, release: str) -> BundleRow | None:
    """A stored release of the set, visible or not: a ranked mock's paper, released with its result (F050) even when
    the set was withdrawn or hidden since it started (Q-25: its result and review still open)."""
    row = await session.execute(
        select(QuestionSetRelease.release, QuestionSetRelease.source_hash, QuestionSetRelease.bundle).where(
            QuestionSetRelease.note_code == note_code, QuestionSetRelease.release == release
        )
    )
    found = row.first()
    return BundleRow(release=found[0], source_hash=found[1], bundle=found[2]) if found else None


async def attempted(session: AsyncSession, uid: str, note_code: str) -> bool:
    """Learner [uid] has a stored attempt on the set (any mode or release)."""
    found = await session.scalar(
        select(Attempt.attempt_id).where(Attempt.uid == uid, Attempt.note_code == note_code).limit(1)
    )
    return found is not None


async def current_bundle(session: AsyncSession, note_code: str) -> BundleRow | None:
    visible = visible_sets().where(QuestionSet.note_code == note_code).subquery()
    row = await session.execute(
        select(QuestionSetRelease.release, QuestionSetRelease.source_hash, QuestionSetRelease.bundle).join(
            visible, visible.c.release_id == QuestionSetRelease.id
        )
    )
    found = row.first()
    return BundleRow(release=found[0], source_hash=found[1], bundle=found[2]) if found else None
