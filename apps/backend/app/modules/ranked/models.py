import uuid
from datetime import datetime

from sqlalchemy import CheckConstraint, ForeignKey, ForeignKeyConstraint, Text, UniqueConstraint
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CreatedAt


class RankedAttempt(Base):
    """One learner's one ranked mock of one ranked-only set (F050, FR-4.8, D-060).

    Made at start, with the server's clock: `started_at`, `ends_at` (start + the release's duration) and `upload_by`
    (end + the grace window, Q-23). `attempt_id` is the id the app submits with; the graded attempt (mode `ranked`) has
    the same id once submitted, and `on_time` says whether it counts: handed in by `ends_at` (the phone's
    `submitted_at`, a minute's slack) and received by `upload_by`. A late one is graded, not ranked. Deleting my course
    data deletes it (FK cascade on `learner`; the attempt goes with the learner's attempts).
    """

    __tablename__ = "ranked_attempt"
    __table_args__ = (
        UniqueConstraint("uid", "note_code"),  # one ranked attempt per learner and set, ever
        ForeignKeyConstraint(
            ["release_id", "note_code"],
            ["question_set_release.id", "question_set_release.note_code"],
            name="fk_ranked_attempt_release_id_question_set_release",
        ),
        CheckConstraint("ends_at > started_at", name="ends_after_start"),
        CheckConstraint("upload_by >= ends_at", name="upload_after_end"),
        CheckConstraint("(submitted_at IS NULL) = (on_time IS NULL)", name="on_time_when_submitted"),
    )

    attempt_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True)
    uid: Mapped[str] = mapped_column(ForeignKey("learner.uid", ondelete="CASCADE"), index=True)
    note_code: Mapped[str] = mapped_column(Text)
    release_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True))
    started_at: Mapped[datetime]
    ends_at: Mapped[datetime]
    upload_by: Mapped[datetime]
    submitted_at: Mapped[datetime | None]  # when the server received and graded it
    on_time: Mapped[bool | None]
    created_at: Mapped[CreatedAt]
