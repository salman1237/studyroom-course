from datetime import datetime
from typing import Any

from sqlalchemy import CheckConstraint, Text
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CreatedAt, UpdatedAt


class GuideUniversity(Base):
    """One university of the admission guide (FR-21, F074): its whole document (app/modules/universities/document.py) in
    `doc`, with the columns the list filters on copied out of it. Loaded from content/universities/ by the importer
    (`python -m app.importer guide`). Separate from `university`, which holds the importer's course targets."""

    __tablename__ = "guide_university"
    __table_args__ = (
        CheckConstraint("ownership IN ('public', 'private')", name="ownership_known"),
        CheckConstraint("doc->>'id' = id", name="doc_id_matches"),
    )

    id: Mapped[str] = mapped_column(Text, primary_key=True)
    doc: Mapped[dict[str, Any]] = mapped_column(JSONB)
    name_en: Mapped[str] = mapped_column(Text)
    name_bn: Mapped[str] = mapped_column(Text)
    ownership: Mapped[str] = mapped_column(Text, index=True)
    category: Mapped[str] = mapped_column(Text)
    division: Mapped[str | None] = mapped_column(Text)
    content_hash: Mapped[str] = mapped_column(Text, doc="sha256 of the canonical JSON of `doc`")
    created_at: Mapped[CreatedAt]
    updated_at: Mapped[UpdatedAt]
    loaded_at: Mapped[datetime | None] = mapped_column(doc="When the importer last wrote this row")
