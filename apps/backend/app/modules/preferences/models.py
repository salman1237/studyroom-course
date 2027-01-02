from typing import Any

from sqlalchemy import CheckConstraint, ForeignKey
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import UpdatedAt


class LearnerPreferences(Base):
    """A student's choices in the app (F134), so they come back at the next sign-in. Never a token or an answer; gone
    with the learner row."""

    __tablename__ = "learner_preferences"
    __table_args__ = (CheckConstraint("jsonb_typeof(choices) = 'object'", name="choices_is_object"),)

    uid: Mapped[str] = mapped_column(ForeignKey("learner.uid", ondelete="CASCADE"), primary_key=True)
    choices: Mapped[dict[str, Any]] = mapped_column(JSONB)
    updated_at: Mapped[UpdatedAt]
