"""XP and question-bank practice (F129, D-100). Everything of a student goes with their learner row."""

import uuid

from sqlalchemy import CHAR, Boolean, CheckConstraint, ForeignKey, Index, Integer, Text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CHOICE_SQL, CreatedAt

KINDS = ("right", "fixed", "mock", "mock_again", "both")
PRACTICE_KINDS = ("right", "fixed")  # these share the daily limit


class XpEvent(Base):
    """One thing that earned XP. (uid, ref) is unique, so the same work never earns twice: `ref` names the question,
    the paper, the paper and day, or the day."""

    __tablename__ = "xp_event"
    __table_args__ = (
        CheckConstraint("kind IN ('right', 'fixed', 'mock', 'mock_again', 'both')", name="kind_known"),
        CheckConstraint("points > 0", name="points_positive"),
        Index("ix_xp_event_at", "at", "uid", "points"),  # all a board reads
        Index("ix_xp_event_unit_at", "unit", "at"),
        Index("ix_xp_event_source_id", "source_id"),
    )

    uid: Mapped[str] = mapped_column(ForeignKey("learner.uid", ondelete="CASCADE"), primary_key=True)
    ref: Mapped[str] = mapped_column(Text, primary_key=True)
    kind: Mapped[str] = mapped_column(Text)
    points: Mapped[int] = mapped_column(Integer)
    # the unit it was earned for, e.g. "DU-A" (Bangla and English courses together); null: none was chosen
    unit: Mapped[str | None] = mapped_column(Text)
    # the attempt or bank practice that earned it
    source_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True))
    # when course-service received the work: the phone's clock has no say in which week it counts
    at: Mapped[CreatedAt]


class BankPractice(Base):
    """A practice from the question bank as handed in. Never a mark, never readiness. Idempotent by the app's id."""

    __tablename__ = "bank_practice"
    __table_args__ = (
        CheckConstraint("seconds >= 0", name="seconds_non_negative"),
        Index("ix_bank_practice_uid_created_at", "uid", "created_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True)
    uid: Mapped[str] = mapped_column(ForeignKey("learner.uid", ondelete="CASCADE"))
    course_id: Mapped[str | None] = mapped_column(Text)  # the target chosen then; no FK: a course may be renamed
    seconds: Mapped[int] = mapped_column(Integer)
    created_at: Mapped[CreatedAt]


class BankPracticeAnswer(Base):
    """One answer of it. `question_id` has no foreign key: the bank is loaded again as a whole."""

    __tablename__ = "bank_practice_answer"
    __table_args__ = (
        CheckConstraint(f"choice IS NULL OR choice IN {CHOICE_SQL}", name="choice_is_choice"),
        CheckConstraint("(choice IS NULL) = (is_right IS NULL)", name="right_or_wrong_when_answered"),
    )

    practice_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("bank_practice.id", ondelete="CASCADE"), primary_key=True)
    question_id: Mapped[str] = mapped_column(Text, primary_key=True, index=True)
    choice: Mapped[str | None] = mapped_column(CHAR(1))
    is_right: Mapped[bool | None] = mapped_column(Boolean)
    # whether the key was Campus365's own then: an unverified one earns no XP
    verified: Mapped[bool] = mapped_column(Boolean)
