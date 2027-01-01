import uuid
from datetime import datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import (
    CHAR,
    Boolean,
    CheckConstraint,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    Numeric,
    Text,
    false,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CHOICE_SQL, CreatedAt

MODES = ("mock", "practice", "drill", "ranked")
SCORED_MODES = ("mock", "ranked")  # a mark and percent (Exam_Engine_Spec §1); a ranked mock is graded like a mock
OUTCOMES = ("right", "wrong", "blank", "held", "bonus")


def _sql_list(values: tuple[str, ...]) -> str:
    return "(" + ", ".join(f"'{v}'" for v in values) + ")"


class Attempt(Base):
    """A submitted attempt. Idempotent by the client-generated `attempt_id` + `payload_hash` (Rule D6).

    `mark` and `percent` are set for mocks and null for practice and drill (accuracy only, Exam_Engine_Spec §1).
    `(release_id, note_code)` must name a release of that set (composite FK).
    """

    __tablename__ = "attempt"
    __table_args__ = (
        CheckConstraint(f"mode IN {_sql_list(MODES)}", name="mode_known"),
        # A mark and percent exactly for mocks and ranked mocks (F050); practice and drill are accuracy only.
        CheckConstraint(
            f"(mode IN {_sql_list(SCORED_MODES)}) = (mark IS NOT NULL AND percent IS NOT NULL)",
            name="mark_only_for_scored",
        ),
        ForeignKeyConstraint(
            ["release_id", "note_code"],
            ["question_set_release.id", "question_set_release.note_code"],
            name="fk_attempt_release_id_question_set_release",
        ),
        CheckConstraint("time_taken_seconds >= 0", name="time_taken_non_negative"),
        CheckConstraint("scored_total >= 0", name="scored_total_non_negative"),
        CheckConstraint("full_marks >= 0", name="full_marks_non_negative"),
    )

    attempt_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True)
    uid: Mapped[str] = mapped_column(ForeignKey("learner.uid"))
    note_code: Mapped[str] = mapped_column(ForeignKey("question_set.note_code"))
    release_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), index=True)
    mode: Mapped[str] = mapped_column(Text)
    started_at: Mapped[datetime]
    submitted_at: Mapped[datetime]
    time_taken_seconds: Mapped[int] = mapped_column(Integer)
    mark: Mapped[Decimal | None] = mapped_column(Numeric(7, 2))
    percent: Mapped[Decimal | None] = mapped_column(Numeric(5, 1))
    scored_total: Mapped[int] = mapped_column(Integer)
    # F115: what the scored questions are worth together, on a paper with its own mark per right answer; null: 1 each
    full_marks: Mapped[Decimal | None] = mapped_column(Numeric(7, 2))
    counts: Mapped[dict[str, Any]] = mapped_column(JSONB)
    by_subject: Mapped[dict[str, Any]] = mapped_column(JSONB)
    payload_hash: Mapped[str] = mapped_column(Text)
    client_mark: Mapped[Decimal | None] = mapped_column(Numeric(7, 2))
    client_percent: Mapped[Decimal | None] = mapped_column(Numeric(5, 1))
    created_at: Mapped[CreatedAt]


# Latest attempts per learner and set (docs/Data_Model.md §1 indexes).
Index("ix_attempt_uid_note_code_submitted_at", Attempt.uid, Attempt.note_code, Attempt.submitted_at.desc())
# Attempts handed in per day across all learners: the console overview's 14 days (F082, migration 0009).
Index("ix_attempt_submitted_at", Attempt.submitted_at)


class AttemptAnswer(Base):
    __tablename__ = "attempt_answer"
    __table_args__ = (
        CheckConstraint(f"choice IS NULL OR choice IN {CHOICE_SQL}", name="choice_is_choice"),
        CheckConstraint(f"outcome IN {_sql_list(OUTCOMES)}", name="outcome_known"),
    )

    attempt_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("attempt.attempt_id", ondelete="CASCADE"), primary_key=True
    )
    question_id: Mapped[str] = mapped_column(Text, primary_key=True, index=True)
    choice: Mapped[str | None] = mapped_column(CHAR(1))
    outcome: Mapped[str] = mapped_column(Text)
    flagged: Mapped[bool] = mapped_column(Boolean, server_default=false())
