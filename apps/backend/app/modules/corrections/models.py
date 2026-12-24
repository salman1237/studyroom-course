import uuid
from datetime import datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import CheckConstraint, ForeignKey, Numeric, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CreatedAt


class AttemptCorrection(Base):
    """One re-grade of a stored attempt onto a newer release of its set (FR-16, D-047).

    The attempt row then holds the new result (and the new `release_id`); this row keeps what it was before and which
    questions were corrected, so the app can tell the student "your mark changed from X to Y". `seen_at` is set when
    the student's app has stored the new result (POST /api/v1/me/corrections/{id}/seen).
    """

    __tablename__ = "attempt_correction"
    __table_args__ = (CheckConstraint("from_release_id <> to_release_id", name="other_release"),)

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    attempt_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("attempt.attempt_id", ondelete="CASCADE"), index=True)
    from_release_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("question_set_release.id"))
    to_release_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("question_set_release.id"))
    old_mark: Mapped[Decimal | None] = mapped_column(Numeric(7, 2))
    new_mark: Mapped[Decimal | None] = mapped_column(Numeric(7, 2))
    old_percent: Mapped[Decimal | None] = mapped_column(Numeric(5, 1))
    new_percent: Mapped[Decimal | None] = mapped_column(Numeric(5, 1))
    corrected_question_ids: Mapped[list[Any]] = mapped_column(JSONB)
    created_at: Mapped[CreatedAt]
    seen_at: Mapped[datetime | None]
