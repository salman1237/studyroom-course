"""add guide_change and guide edits

Revision ID: 0006
Revises: 0005
Create Date: 2026-12-25 05:43:00.752981

F077 (Q-32): the guide's admin panel. `guide_change` records every save (who, when, the document after it);
`guide_university.edited_by`/`edited_at` mark a university last written in the panel, which the file importer then
leaves alone unless told to replace panel edits.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0006"
down_revision: str | Sequence[str] | None = "0005"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "guide_change",
        sa.Column("id", sa.BigInteger(), sa.Identity(always=False), nullable=False),
        sa.Column("university_id", sa.Text(), nullable=False),
        sa.Column("action", sa.Text(), nullable=False),
        sa.Column("by_uid", sa.Text(), nullable=False),
        sa.Column("at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("before_hash", sa.Text(), nullable=True),
        sa.Column("after_hash", sa.Text(), nullable=False),
        sa.Column("doc", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.CheckConstraint("action IN ('create', 'update')", name=op.f("ck_guide_change_action_known")),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_guide_change")),
    )
    op.create_index("ix_guide_change_university_at", "guide_change", ["university_id", "at"], unique=False)
    op.add_column("guide_university", sa.Column("edited_by", sa.Text(), nullable=True))
    op.add_column("guide_university", sa.Column("edited_at", sa.DateTime(timezone=True), nullable=True))


def downgrade() -> None:
    op.drop_column("guide_university", "edited_at")
    op.drop_column("guide_university", "edited_by")
    op.drop_index("ix_guide_change_university_at", table_name="guide_change")
    op.drop_table("guide_change")
