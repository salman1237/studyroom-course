from datetime import datetime
from typing import Any

from sqlalchemy import BigInteger, CheckConstraint, Identity, Index, Text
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
    edited_by: Mapped[str | None] = mapped_column(Text, doc="Campus365 uid of the last admin-panel save (F077)")
    edited_at: Mapped[datetime | None] = mapped_column(
        doc="When an admin last saved it in the panel; null: as loaded from content/universities/"
    )


class GuideChange(Base):
    """One save from the admin panel (F077, Q-32): who (Campus365 uid), when, and the document after it. Kept forever,
    so every fact the app shows can be traced to the file load or to the admin who wrote it, and an old version can
    be read back. No foreign key: the history outlives anything done to the university's row."""

    __tablename__ = "guide_change"
    __table_args__ = (
        CheckConstraint("action IN ('create', 'update')", name="action_known"),
        Index("ix_guide_change_university_at", "university_id", "at"),
    )

    id: Mapped[int] = mapped_column(BigInteger, Identity(), primary_key=True)
    university_id: Mapped[str] = mapped_column(Text)
    action: Mapped[str] = mapped_column(Text)
    by_uid: Mapped[str] = mapped_column(Text, doc="The admin's Campus365 uid")
    at: Mapped[CreatedAt]
    before_hash: Mapped[str | None] = mapped_column(Text, doc="content_hash before the save; null for a create")
    after_hash: Mapped[str] = mapped_column(Text)
    doc: Mapped[dict[str, Any]] = mapped_column(JSONB, doc="The whole document after the save")
