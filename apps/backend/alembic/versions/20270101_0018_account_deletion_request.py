"""a student's request to delete their account

Revision ID: 0018
Revises: 0017
Create Date: 2027-01-01 15:00:00

F118 (D-090): the app and a public page take the request; staff have Campus365 delete the account and close it. The uid
and username are there only while it is open.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0018"
down_revision: str | Sequence[str] | None = "0017"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "account_deletion_request",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("uid", sa.Text(), nullable=True),
        sa.Column("username", sa.Text(), nullable=True),
        sa.Column("uid_hash", sa.Text(), nullable=False),
        sa.Column("source", sa.Text(), nullable=False),
        sa.Column("status", sa.Text(), server_default="open", nullable=False),
        sa.Column("requested_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("closed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("closed_by_uid", sa.Text(), nullable=True),
        sa.Column("closed_by_username", sa.Text(), nullable=True),
        sa.CheckConstraint("source IN ('app', 'web')", name=op.f("ck_account_deletion_request_source_valid")),
        sa.CheckConstraint(
            "status IN ('open', 'deleted', 'withdrawn')", name=op.f("ck_account_deletion_request_status_valid")
        ),
        sa.CheckConstraint(
            "(status = 'open' AND uid IS NOT NULL AND closed_at IS NULL AND closed_by_uid IS NULL) OR "
            "(status <> 'open' AND uid IS NULL AND username IS NULL AND closed_at IS NOT NULL "
            "AND closed_by_uid IS NOT NULL)",
            name=op.f("ck_account_deletion_request_closed_is_emptied"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_account_deletion_request")),
    )
    op.create_index(
        op.f("ix_account_deletion_request_uid_hash"), "account_deletion_request", ["uid_hash"], unique=False
    )
    op.create_index(
        "ix_account_deletion_request_requested_at",
        "account_deletion_request",
        [sa.text("requested_at DESC")],
        unique=False,
    )
    op.create_index(
        "uq_account_deletion_request_open_uid",
        "account_deletion_request",
        ["uid"],
        unique=True,
        postgresql_where=sa.text("status = 'open'"),
    )


def downgrade() -> None:
    op.drop_table("account_deletion_request")
