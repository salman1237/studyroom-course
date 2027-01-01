"""Write one built set to the DB (docs/Content_Pipeline.md §4 step 7, FR-10.5).

One call = one set, inside the caller's transaction:
- the same release with the same `source_hash` is a no-op for content (`unchanged`);
- a new release adds a `question_set_release` row and its `question` rows and becomes current; earlier releases are
  kept for attempt history;
- the same release with a *different* hash is refused: the source changed questions or answers without a new
  `release_version`, and a release is immutable (attempts point at it).

A stored release is also compared with what the importer builds now: if the importer's output for the same source
changed (a converter or cleaner change), the set is refused, so the app's bundle file never differs from the server's
copy of the same release.

University and course rows are upserted from the catalogue and the set's course (`demo_sets.json`, or derived from
the set's target by `import --all`): insert-or-ignore, then compare, so two importers can't collide on a new row.
Rows are compared before they are written, text in NFC (the sets spell the same Bangla name with different code
points), so an unchanged re-run writes nothing. Content is copied from the bundle, never edited (Rule A1).
"""

import json
import unicodedata
from decimal import Decimal
from typing import Any, Literal

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.importer.bundle import Bundle
from app.importer.catalog import University
from app.importer.demo import CourseSpec
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course
from app.modules.courses.models import University as UniversityRow

Outcome = Literal["imported", "new_release", "unchanged", "made_current"]


class StoreError(ValueError):
    pass


def _same(current: Any, value: Any) -> bool:
    if isinstance(current, str) and isinstance(value, str):
        return unicodedata.normalize("NFC", current) == unicodedata.normalize("NFC", value)
    return bool(current == value)


def _set_if_changed(row: Any, **values: Any) -> None:
    for name, value in values.items():
        if not _same(getattr(row, name), value):
            setattr(row, name, value)


async def _upsert_university(session: AsyncSession, university: University, bundle: Bundle) -> None:
    values = {
        "name_en": university.name_en,
        "name_bn": bundle.university.bn,
        "negative_marking_default": university.negative_marking_default,
    }
    await session.execute(
        insert(UniversityRow).values(code=university.code, **values).on_conflict_do_nothing(index_elements=["code"])
    )
    row = await session.get_one(UniversityRow, university.code, with_for_update=True, populate_existing=True)
    _set_if_changed(row, **values)


async def _upsert_course(session: AsyncSession, course: CourseSpec) -> None:
    values = {
        "university_code": course.university_code,
        "unit_code": course.unit_code,
        "language": course.language,
        "title_en": course.title.en,
        "title_bn": course.title.bn,
        "is_demo": course.is_demo,
    }
    await session.execute(insert(Course).values(id=course.id, **values).on_conflict_do_nothing(index_elements=["id"]))
    row = await session.get_one(Course, course.id, with_for_update=True, populate_existing=True)
    _set_if_changed(row, **values)


async def lock_set(session: AsyncSession, note_code: str) -> None:
    """Two importers on one set must not interleave (released at the end of the transaction; taking it twice in one
    transaction is fine)."""
    await session.execute(select(func.pg_advisory_xact_lock(func.hashtext(f"import:{note_code}"))))


async def stored_twin(session: AsyncSession, note_code: str, release: str) -> tuple[bool, str | None]:
    """(is this release stored, the twin it was stored with). Call after `lock_set`, in the set's transaction."""
    row = (
        await session.execute(
            select(QuestionSetRelease.bundle["twin_note_code"].astext).where(
                QuestionSetRelease.note_code == note_code, QuestionSetRelease.release == release
            )
        )
    ).first()
    return (False, None) if row is None else (True, row[0])


def _questions(release_id: Any, bundle: Bundle) -> list[Question]:
    return [
        Question(
            release_id=release_id,
            id=q.id,
            num=q.num,
            subject_id=q.subject,
            answer=q.answer,
            held=q.held or q.not_scored is not None,  # F106: never scored either way
            bonus=q.bonus_reason is not None,
            accepted=q.accepted,
            option_count=5 if q.options.E is not None else 4,
            not_scored=q.not_scored,
        )
        for q in bundle.questions
    ]


async def store_set(
    session: AsyncSession,
    *,
    bundle: Bundle,
    academic_year: str,
    status: str,
    university: University,
    course: CourseSpec,
) -> Outcome:
    """Upsert one set. The caller owns the transaction (commit, or roll back on any error)."""
    code = bundle.note_code
    await lock_set(session, code)
    await _upsert_university(session, university, bundle)
    await _upsert_course(session, course)
    await session.flush()

    question_set = await session.get(QuestionSet, code, with_for_update=True)
    previous = question_set.current_release if question_set else None
    set_values = {
        "course_id": course.id,
        "academic_year": academic_year,
        "set_label": bundle.set_label,
        "twin_note_code": bundle.twin_note_code,
        "status": status,
        "current_release": bundle.release,
    }
    if question_set is None:
        session.add(QuestionSet(note_code=code, **set_values))
    else:
        _set_if_changed(question_set, **set_values)
    await session.flush()

    existing = await session.scalar(
        select(QuestionSetRelease).where(
            QuestionSetRelease.note_code == code, QuestionSetRelease.release == bundle.release
        )
    )
    if existing is not None:
        if existing.source_hash != bundle.source_hash:
            raise StoreError(
                f"ERROR  {code}: release {bundle.release} is already imported with different content\n"
                f"WHY    A release is immutable (attempts point at it); the source changed the set "
                f"({existing.source_hash[:19]}… → {bundle.source_hash[:19]}…) without a new release_version.\n"
                "FIX    Ask the question bank team to publish the change as a new release. Never overwrite a "
                "release or edit its questions by hand (Rule A1)."
            )
        built = json.loads(bundle.to_json())
        differing = sorted(k for k in built.keys() | existing.bundle.keys() if built.get(k) != existing.bundle.get(k))
        if differing:
            raise StoreError(
                f"ERROR  {code}: release {bundle.release} would now be built differently from the stored copy "
                f"(differs in: {', '.join(differing)})\n"
                "WHY    The source is unchanged, but the bundle is not: an importer change (converter, cleaner) or an "
                "edit to content/catalog/demo_sets.json (e.g. twin_note_code). A release is immutable: attempts and "
                "the app's bundle file point at the stored copy.\n"
                "FIX    Nothing was written for this set. Undo the demo_sets.json edit, or record in DECISIONS.md how "
                "to roll out the change (a new release from the source, or a reviewed replacement before any attempt "
                "exists); never overwrite a release silently."
            )
        return "unchanged" if previous == bundle.release else "made_current"

    release = QuestionSetRelease(
        note_code=code,
        release=bundle.release,
        source_hash=bundle.source_hash,
        duration_min=bundle.duration_min,
        negative_marking=Decimal(str(bundle.negative_marking)),
        mark_per_correct=None if bundle.mark_per_correct is None else Decimal(str(bundle.mark_per_correct)),
        total_questions=len(bundle.questions),
        bundle=json.loads(bundle.to_json()),
    )
    session.add(release)
    await session.flush()  # assigns release.id (gen_random_uuid)
    session.add_all(_questions(release.id, bundle))
    await session.flush()
    return "imported" if previous is None else "new_release"
