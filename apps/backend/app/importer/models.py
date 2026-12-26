import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import CheckConstraint, Integer, Text, func, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base


class ImportRun(Base):
    """Audit row for one importer run (docs/Content_Pipeline.md)."""

    __tablename__ = "import_run"
    __table_args__ = (CheckConstraint("sets_ok >= 0 AND sets_failed >= 0", name="counts_non_negative"),)

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    started_at: Mapped[datetime] = mapped_column(server_default=func.now())
    finished_at: Mapped[datetime | None]
    mode: Mapped[str] = mapped_column(Text)
    sets_ok: Mapped[int] = mapped_column(Integer, server_default=text("0"))
    sets_failed: Mapped[int] = mapped_column(Integer, server_default=text("0"))
    report: Mapped[dict[str, Any]] = mapped_column(JSONB, server_default=text("'{}'::jsonb"))
    # F088: the console admin who started it with Import now (null: the daily sync or the command line)
    started_by: Mapped[str | None] = mapped_column(Text)
    started_by_username: Mapped[str | None] = mapped_column(Text)
