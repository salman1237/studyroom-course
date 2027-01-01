import uuid
from datetime import datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import (
    CHAR,
    Boolean,
    CheckConstraint,
    ForeignKey,
    Integer,
    Numeric,
    Text,
    UniqueConstraint,
    false,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import ARRAY, JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CHOICE_SQL, CreatedAt, NegativeMarking, UpdatedAt


class QuestionSet(Base):
    """One past paper ("note"), e.g. `DU_A_2025-26`. Its content lives in immutable releases."""

    __tablename__ = "question_set"

    note_code: Mapped[str] = mapped_column(Text, primary_key=True)
    course_id: Mapped[str] = mapped_column(ForeignKey("course.id"), index=True)
    academic_year: Mapped[str] = mapped_column(Text)
    set_label: Mapped[str | None] = mapped_column(Text)
    twin_note_code: Mapped[str | None] = mapped_column(Text)
    current_release: Mapped[str | None] = mapped_column(Text)
    status: Mapped[str] = mapped_column(Text)
    created_at: Mapped[CreatedAt]
    updated_at: Mapped[UpdatedAt]


class QuestionSetRelease(Base):
    """An imported, immutable version of a set. A correction is a new release (docs/Content_Pipeline.md)."""

    __tablename__ = "question_set_release"
    __table_args__ = (
        UniqueConstraint("note_code", "release"),
        # Target of attempt's composite FK: an attempt's release must belong to the attempt's set.
        UniqueConstraint("id", "note_code"),
        CheckConstraint("duration_min > 0", name="duration_positive"),
        CheckConstraint("total_questions > 0", name="total_questions_positive"),
        CheckConstraint("negative_marking >= 0", name="negative_marking_non_negative"),
        CheckConstraint("mark_per_correct > 0", name="mark_per_correct_positive"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    note_code: Mapped[str] = mapped_column(ForeignKey("question_set.note_code"))
    release: Mapped[str] = mapped_column(Text)
    source_hash: Mapped[str] = mapped_column(Text)
    duration_min: Mapped[int] = mapped_column(Integer)
    negative_marking: Mapped[NegativeMarking]
    # F115: the paper's own mark per right answer (RU: 1.25); null: 1, the grading rules' mark
    mark_per_correct: Mapped[Decimal | None] = mapped_column(Numeric(4, 2))
    total_questions: Mapped[int] = mapped_column(Integer)
    bundle: Mapped[dict[str, Any]] = mapped_column(JSONB)
    imported_at: Mapped[datetime] = mapped_column(server_default=func.now())


class Question(Base):
    """Denormalised from the release bundle for queries. Never edited by hand (Rule A1)."""

    __tablename__ = "question"
    __table_args__ = (
        UniqueConstraint("release_id", "num"),
        CheckConstraint(f"answer IS NULL OR answer IN {CHOICE_SQL}", name="answer_is_choice_or_null"),
        # D-018: only a held (never scored) or bonus (full mark to all) question may have no answer key
        CheckConstraint("answer IS NOT NULL OR held OR bonus", name="answer_null_only_held_or_bonus"),
        # F104/F105: two or more distinct options, the (non-null) answer among them; null: only `answer` is right
        CheckConstraint(
            "accepted IS NULL OR (answer IS NOT NULL AND answer = ANY(accepted) AND cardinality(accepted) >= 2 "
            "AND accepted <@ ARRAY['A','B','C','D','E']::text[] AND cardinality(array_positions(accepted, 'A')) <= 1 "
            "AND cardinality(array_positions(accepted, 'B')) <= 1 AND cardinality(array_positions(accepted, 'C')) <= 1 "
            "AND cardinality(array_positions(accepted, 'D')) <= 1 "
            "AND cardinality(array_positions(accepted, 'E')) <= 1)",
            name="accepted_lists_the_answer",
        ),
        # F105: A-D, or A-E on a five-option question; E is a key only there
        CheckConstraint("option_count IN (4, 5)", name="option_count_four_or_five"),
        # F106: shown, never scored; such a row is held (never scored) whatever the source's flag
        CheckConstraint(
            "not_scored IS NULL OR (not_scored IN ('figure_missing', 'display_broken', 'blank_option') AND held)",
            name="not_scored_is_held",
        ),
        CheckConstraint(
            "option_count = 5 OR (answer IS DISTINCT FROM 'E' AND (accepted IS NULL OR NOT 'E' = ANY(accepted)))",
            name="e_only_on_five_options",
        ),
        CheckConstraint("num > 0", name="num_positive"),
    )

    # PK (release_id, id): the release leads the index (docs/Data_Model.md §1).
    release_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("question_set_release.id", ondelete="CASCADE"), primary_key=True
    )
    id: Mapped[str] = mapped_column(Text, primary_key=True)
    num: Mapped[int] = mapped_column(Integer)
    subject_id: Mapped[str] = mapped_column(Text, index=True)
    answer: Mapped[str | None] = mapped_column(CHAR(1))
    held: Mapped[bool] = mapped_column(Boolean, server_default=false())
    bonus: Mapped[bool] = mapped_column(Boolean, server_default=false())  # the source has a bonus_reason
    # F104: every right option when the key names several, the answer among them; null when only `answer` is right
    accepted: Mapped[list[str] | None] = mapped_column(ARRAY(Text))
    # F105: 4 (A-D) or 5 (A-E, a five-option question)
    option_count: Mapped[int] = mapped_column(Integer, server_default=text("4"))
    # F106: why the question is shown but never scored (its row is then held); null when it is scored
    not_scored: Mapped[str | None] = mapped_column(Text)
