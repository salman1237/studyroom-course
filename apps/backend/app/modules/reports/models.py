import uuid
from datetime import datetime

from sqlalchemy import CheckConstraint, ForeignKey, ForeignKeyConstraint, Index, Text, text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CreatedAt

REASONS = ("wrong_answer", "wrong_question", "typo", "image", "other")
REASONS_SQL = "(" + ", ".join(f"'{r}'" for r in REASONS) + ")"
NOTE_MAX = 500


class QuestionReport(Base):
    """A student's "Report this question" (FR-5.5, F061, Q-07): which question of which release, a reason and an
    optional note. Staff read and close them on the admin page; a fix to the question still comes only from the
    importer (Rule A1). One open report per learner and question: reporting it again replaces the reason and note.
    `note` is at most 500 code points (what Postgres `char_length` and Pydantic count; the app limits the same unit).
    Deleting my course data (F060) deletes my reports with the learner row (FK cascade)."""

    __tablename__ = "question_report"
    __table_args__ = (
        # The question is in the release, and the release is of the set (both through composite keys).
        ForeignKeyConstraint(["release_id", "question_id"], ["question.release_id", "question.id"]),
        ForeignKeyConstraint(
            ["release_id", "note_code"], ["question_set_release.id", "question_set_release.note_code"]
        ),
        CheckConstraint(f"reason IN {REASONS_SQL}", name="reason_known"),
        CheckConstraint("status IN ('open', 'done')", name="status_known"),
        CheckConstraint(f"note IS NULL OR char_length(note) BETWEEN 1 AND {NOTE_MAX}", name="note_length"),
        CheckConstraint("(status = 'done') = (done_at IS NOT NULL AND done_by IS NOT NULL)", name="done_has_who"),
        Index(
            "uq_question_report_open_per_learner",
            "uid",
            "note_code",
            "question_id",
            unique=True,
            postgresql_where=text("status = 'open'"),
        ),
        Index("ix_question_report_status_updated", "status", "updated_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    uid: Mapped[str] = mapped_column(ForeignKey("learner.uid", ondelete="CASCADE"), index=True)
    note_code: Mapped[str] = mapped_column(Text)
    release_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True))
    question_id: Mapped[str] = mapped_column(Text)
    reason: Mapped[str] = mapped_column(Text)
    note: Mapped[str | None] = mapped_column(Text)
    status: Mapped[str] = mapped_column(Text, server_default=text("'open'"))
    created_at: Mapped[CreatedAt]
    updated_at: Mapped[CreatedAt]  # set again when the student replaces the report: staff see it come back up
    done_by: Mapped[str | None] = mapped_column(Text)  # the staff member's Campus365 uid
    done_at: Mapped[datetime | None]
