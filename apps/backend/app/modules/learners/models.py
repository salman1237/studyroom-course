import uuid
from datetime import datetime

from sqlalchemy import Boolean, CheckConstraint, Index, Integer, Text, func, text, true
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base


class Learner(Base):
    """A Campus365 user as seen by course-service. No e-mail, name or phone (Rule B2)."""

    __tablename__ = "learner"

    uid: Mapped[str] = mapped_column(Text, primary_key=True)
    username: Mapped[str | None] = mapped_column(Text)
    first_seen_at: Mapped[datetime] = mapped_column(server_default=func.now())
    last_seen_at: Mapped[datetime] = mapped_column(server_default=func.now())
    # false: the student took their name off the leaderboards (F129); their XP still counts for them
    on_board: Mapped[bool] = mapped_column(Boolean, server_default=true())


class LearnerDeletion(Base):
    """A console admin deleted a student's course data (F085): who did it, when, and how much went.

    The student is kept only as `uid_hash` (sha256 of the uid, 16 hex: the same as the logs), never the uid or
    username, so the record answers "was this account's data deleted?" without keeping who the student was. The admin
    is staff: their uid and username are the audit trail (like `guide_change.by_uid`, D-057)."""

    __tablename__ = "learner_deletion"
    __table_args__ = (
        CheckConstraint("attempts >= 0 AND reports >= 0 AND ranked >= 0", name="counts_non_negative"),
        Index("ix_learner_deletion_at", text("at DESC")),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    uid_hash: Mapped[str] = mapped_column(Text, index=True)
    by_uid: Mapped[str] = mapped_column(Text)
    by_username: Mapped[str | None] = mapped_column(Text)
    at: Mapped[datetime] = mapped_column(server_default=func.now())
    attempts: Mapped[int] = mapped_column(Integer)
    reports: Mapped[int] = mapped_column(Integer)
    ranked: Mapped[int] = mapped_column(Integer)


class AccountDeletionRequest(Base):
    """A student asked for their Campus365 account to be deleted (F118, D-090): in the app or on the public page.

    Their course data is deleted in the same transaction; the account itself is Campus365's, so staff have it deleted
    there and close the request in the console. While it is open it holds the uid and username (staff must name the
    account to Campus365); closing it empties both and only `uid_hash` stays. One open request per student."""

    __tablename__ = "account_deletion_request"
    __table_args__ = (
        CheckConstraint("source IN ('app', 'web')", name="source_valid"),
        CheckConstraint("status IN ('open', 'deleted', 'withdrawn')", name="status_valid"),
        CheckConstraint(
            "(status = 'open' AND uid IS NOT NULL AND closed_at IS NULL AND closed_by_uid IS NULL) OR "
            "(status <> 'open' AND uid IS NULL AND username IS NULL AND closed_at IS NOT NULL "
            "AND closed_by_uid IS NOT NULL)",
            name="closed_is_emptied",
        ),
        Index("uq_account_deletion_request_open_uid", "uid", unique=True, postgresql_where=text("status = 'open'")),
        Index("ix_account_deletion_request_requested_at", text("requested_at DESC")),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    uid: Mapped[str | None] = mapped_column(Text)
    username: Mapped[str | None] = mapped_column(Text)
    uid_hash: Mapped[str] = mapped_column(Text, index=True)
    source: Mapped[str] = mapped_column(Text)
    status: Mapped[str] = mapped_column(Text, server_default="open")
    requested_at: Mapped[datetime] = mapped_column(server_default=func.now())
    closed_at: Mapped[datetime | None] = mapped_column()
    closed_by_uid: Mapped[str | None] = mapped_column(Text)
    closed_by_username: Mapped[str | None] = mapped_column(Text)
