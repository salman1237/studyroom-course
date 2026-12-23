from sqlalchemy import Boolean, CheckConstraint, ForeignKey, Text, false, true
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CreatedAt, NegativeMarking, UpdatedAt


class University(Base):
    __tablename__ = "university"
    __table_args__ = (CheckConstraint("negative_marking_default >= 0", name="negative_marking_default_non_negative"),)

    code: Mapped[str] = mapped_column(Text, primary_key=True)
    name_en: Mapped[str] = mapped_column(Text)
    name_bn: Mapped[str] = mapped_column(Text)
    negative_marking_default: Mapped[NegativeMarking]
    created_at: Mapped[CreatedAt]
    updated_at: Mapped[UpdatedAt]


class Course(Base):
    """One course per target, e.g. `DU-A-bn` (university, unit, language)."""

    __tablename__ = "course"
    __table_args__ = (CheckConstraint("language IN ('bn', 'en')", name="language_known"),)

    id: Mapped[str] = mapped_column(Text, primary_key=True)
    university_code: Mapped[str] = mapped_column(ForeignKey("university.code"), index=True)
    unit_code: Mapped[str] = mapped_column(Text)
    language: Mapped[str] = mapped_column(Text)
    title_en: Mapped[str] = mapped_column(Text)
    title_bn: Mapped[str] = mapped_column(Text)
    is_demo: Mapped[bool] = mapped_column(Boolean, server_default=false())
    is_active: Mapped[bool] = mapped_column(Boolean, server_default=true())
    created_at: Mapped[CreatedAt]
    updated_at: Mapped[UpdatedAt]
