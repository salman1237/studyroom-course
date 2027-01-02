"""F004: the schema behaves as docs/Data_Model.md §1 says, and each test runs in a rolled-back transaction."""

import uuid
from datetime import UTC, datetime
from decimal import Decimal
from typing import Any

import pytest
from sqlalchemy import inspect, select
from sqlalchemy.engine import Connection
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.importer.models import ImportRun
from app.modules.attempts.models import MODES, OUTCOMES, Attempt, AttemptAnswer
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course, University
from app.modules.learners.models import Learner

ROLLBACK_PROBE_UID = "uid-rollback-probe"


async def columns(session: AsyncSession, table: str) -> dict[str, Any]:
    def get(conn: Connection) -> dict[str, Any]:
        return {c["name"]: c for c in inspect(conn).get_columns(table)}

    conn = await session.connection()
    return await conn.run_sync(get)


async def seed_release(session: AsyncSession) -> QuestionSetRelease:
    """Synthetic rows for schema tests only (not question content: Testing_Standards §6)."""
    session.add(
        University(code="TU", name_en="Test University", name_bn="টেস্ট", negative_marking_default=Decimal("0.25"))
    )
    await session.flush()  # no ORM relationships, so parents are flushed before children
    session.add(Course(id="TU-A-bn", university_code="TU", unit_code="A", language="bn", title_en="t", title_bn="t"))
    await session.flush()
    session.add(QuestionSet(note_code="TEST_SET_1", course_id="TU-A-bn", academic_year="2025-26", status="PUBLISHED"))
    await session.flush()
    release = QuestionSetRelease(
        note_code="TEST_SET_1",
        release="v1-test",
        source_hash="0" * 64,
        duration_min=45,
        negative_marking=Decimal("0.25"),
        total_questions=2,
        bundle={"schema": "test"},
    )
    session.add(release)
    await session.flush()
    session.add_all(
        [
            Question(id="q1", release_id=release.id, num=1, subject_id="physics", answer="B"),
            Question(id="q2", release_id=release.id, num=2, subject_id="chemistry", answer="D", held=True),
        ]
    )
    session.add(Learner(uid="uid-test-1", username="test-learner"))
    await session.flush()
    return release


def make_attempt(release: QuestionSetRelease, **overrides: Any) -> Attempt:
    now = datetime(2026, 12, 23, 9, 0, tzinfo=UTC)
    values: dict[str, Any] = {
        "attempt_id": uuid.uuid4(),
        "uid": "uid-test-1",
        "note_code": "TEST_SET_1",
        "release_id": release.id,
        "mode": "mock",
        "started_at": now,
        "submitted_at": now,
        "time_taken_seconds": 600,
        "mark": Decimal("0.75"),
        "percent": Decimal("75.0"),
        "scored_total": 1,
        "counts": {"right": 1, "wrong": 0, "blank": 0, "bonus": 0, "held": 1},
        "by_subject": {},
        "payload_hash": "h",
    }
    values.update(overrides)
    return Attempt(**values)


async def test_full_graph_round_trips(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    attempt = make_attempt(release)
    db_session.add(attempt)
    await db_session.flush()
    db_session.add_all(
        [
            AttemptAnswer(attempt_id=attempt.attempt_id, question_id="q1", choice="B", outcome="right"),
            AttemptAnswer(attempt_id=attempt.attempt_id, question_id="q2", choice=None, outcome="held", flagged=True),
        ]
    )
    db_session.add(ImportRun(mode="demo"))
    await db_session.commit()

    stored = (await db_session.execute(select(Attempt).where(Attempt.attempt_id == attempt.attempt_id))).scalar_one()
    await db_session.refresh(stored)
    assert stored.mark == Decimal("0.75")
    assert stored.created_at.tzinfo is not None
    answers = (await db_session.execute(select(AttemptAnswer).order_by(AttemptAnswer.question_id))).scalars().all()
    assert [(a.question_id, a.outcome, a.flagged) for a in answers] == [("q1", "right", False), ("q2", "held", True)]
    run = (await db_session.execute(select(ImportRun))).scalar_one()
    await db_session.refresh(run)
    assert run.report == {}
    assert run.sets_ok == 0
    held = (await db_session.execute(select(Question.held).where(Question.id == "q2"))).scalar_one()
    assert held is True


@pytest.mark.parametrize("run", [1, 2])
async def test_each_test_is_rolled_back(db_session: AsyncSession, run: int) -> None:
    # Both runs insert the same primary key; the second would find the row if the first had been kept.
    assert (await db_session.get(Learner, ROLLBACK_PROBE_UID)) is None
    db_session.add(Learner(uid=ROLLBACK_PROBE_UID))
    await db_session.commit()
    assert (await db_session.get(Learner, ROLLBACK_PROBE_UID)) is not None


async def test_learner_stores_no_personal_data(db_session: AsyncSession) -> None:
    allowed = {"uid", "username", "first_seen_at", "last_seen_at", "on_board"}  # on_board: a setting (F129)
    assert set(await columns(db_session, "learner")) == allowed


async def test_timestamps_are_timestamptz(db_session: AsyncSession) -> None:
    for table, column in [("attempt", "submitted_at"), ("learner", "first_seen_at"), ("course", "created_at")]:
        assert (await columns(db_session, table))[column]["type"].timezone is True, (table, column)


@pytest.mark.parametrize(
    ("answer", "constraint"),
    [("F", "ck_question_answer_is_choice"), ("E", "ck_question_e_only_on_five_options")],  # E needs 5 options (F105)
)
async def test_question_answer_must_be_a_choice(db_session: AsyncSession, answer: str, constraint: str) -> None:
    release = await seed_release(db_session)
    db_session.add(Question(id="q3", release_id=release.id, num=3, subject_id="physics", answer=answer))
    with pytest.raises(IntegrityError, match=constraint):
        await db_session.flush()


@pytest.mark.parametrize("mode", MODES)
async def test_every_model_mode_is_accepted(db_session: AsyncSession, mode: str) -> None:
    release = await seed_release(db_session)
    scored = mode in ("mock", "ranked")
    db_session.add(
        make_attempt(
            release, mode=mode, mark=Decimal("1") if scored else None, percent=Decimal("50") if scored else None
        )
    )
    await db_session.flush()


@pytest.mark.parametrize("outcome", OUTCOMES)
async def test_every_model_outcome_is_accepted(db_session: AsyncSession, outcome: str) -> None:
    release = await seed_release(db_session)
    attempt = make_attempt(release)
    db_session.add(attempt)
    await db_session.flush()
    db_session.add(AttemptAnswer(attempt_id=attempt.attempt_id, question_id="q1", choice=None, outcome=outcome))
    await db_session.flush()


async def test_mock_needs_a_mark(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    db_session.add(make_attempt(release, mark=None, percent=None))
    with pytest.raises(IntegrityError, match="ck_attempt_mark_only_for_scored"):
        await db_session.flush()


async def test_practice_has_no_mark(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    db_session.add(make_attempt(release, mode="practice"))
    with pytest.raises(IntegrityError, match="ck_attempt_mark_only_for_scored"):
        await db_session.flush()


async def test_attempt_release_must_belong_to_its_set(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    db_session.add(
        QuestionSet(note_code="TEST_SET_2", course_id="TU-A-bn", academic_year="2024-25", status="PUBLISHED")
    )
    await db_session.flush()
    db_session.add(make_attempt(release, note_code="TEST_SET_2"))
    with pytest.raises(IntegrityError, match="fk_attempt_release_id_question_set_release"):
        await db_session.flush()


async def test_same_question_id_in_two_releases(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    v2 = QuestionSetRelease(
        note_code=release.note_code,
        release="v2-test",
        source_hash="2" * 64,
        duration_min=45,
        negative_marking=Decimal("0.25"),
        total_questions=1,
        bundle={},
    )
    db_session.add(v2)
    await db_session.flush()
    db_session.add(Question(id="q1", release_id=v2.id, num=1, subject_id="physics", answer="C"))
    await db_session.flush()
    answers = await db_session.execute(select(Question.answer).where(Question.id == "q1").order_by(Question.answer))
    assert answers.scalars().all() == ["B", "C"]


async def test_deleting_a_release_deletes_its_questions(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    await db_session.delete(release)
    await db_session.flush()
    remaining = (await db_session.execute(select(Question).where(Question.release_id == release.id))).scalars().all()
    assert remaining == []


async def test_answer_columns_are_char_1(db_session: AsyncSession) -> None:
    for table, column in [("question", "answer"), ("attempt_answer", "choice")]:
        col_type = (await columns(db_session, table))[column]["type"]
        assert type(col_type).__name__ == "CHAR", (table, column, col_type)
        assert col_type.length == 1


async def test_unknown_mode_is_rejected(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    db_session.add(make_attempt(release, mode="ranked_mock", mark=None, percent=None))
    with pytest.raises(IntegrityError, match="ck_attempt_mode_known"):
        await db_session.flush()


async def test_unknown_outcome_is_rejected(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    attempt = make_attempt(release)
    db_session.add(attempt)
    await db_session.flush()
    db_session.add(AttemptAnswer(attempt_id=attempt.attempt_id, question_id="q1", choice="B", outcome="maybe"))
    with pytest.raises(IntegrityError, match="ck_attempt_answer_outcome_known"):
        await db_session.flush()


async def test_release_is_unique_per_set(db_session: AsyncSession) -> None:
    release = await seed_release(db_session)
    db_session.add(
        QuestionSetRelease(
            note_code=release.note_code,
            release=release.release,
            source_hash="1" * 64,
            duration_min=45,
            negative_marking=Decimal("0.25"),
            total_questions=2,
            bundle={},
        )
    )
    with pytest.raises(IntegrityError, match="uq_question_set_release_note_code_release"):
        await db_session.flush()


async def test_course_language_is_bn_or_en(db_session: AsyncSession) -> None:
    db_session.add(University(code="XU", name_en="X", name_bn="X", negative_marking_default=Decimal("0.25")))
    await db_session.flush()
    db_session.add(Course(id="XU-A-xx", university_code="XU", unit_code="A", language="xx", title_en="t", title_bn="t"))
    with pytest.raises(IntegrityError, match="ck_course_language_known"):
        await db_session.flush()
