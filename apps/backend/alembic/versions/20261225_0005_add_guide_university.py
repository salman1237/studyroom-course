"""add guide_university

Revision ID: 0005
Revises: 0004
Create Date: 2026-12-25 01:48:33.555676

F074 (FR-21): the university admission guide, one row per university with its whole document (`doc`, validated by
app/modules/universities/document.py) and the list's filter columns copied out of it. Loaded from
content/universities/ by `python -m app.importer guide`.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0005"
down_revision: str | Sequence[str] | None = "0004"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "guide_university",
        sa.Column("id", sa.Text(), nullable=False),
        sa.Column("doc", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("name_en", sa.Text(), nullable=False),
        sa.Column("name_bn", sa.Text(), nullable=False),
        sa.Column("ownership", sa.Text(), nullable=False),
        sa.Column("category", sa.Text(), nullable=False),
        sa.Column("division", sa.Text(), nullable=True),
        sa.Column("content_hash", sa.Text(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("loaded_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("doc->>'id' = id", name=op.f("ck_guide_university_doc_id_matches")),
        sa.CheckConstraint("ownership IN ('public', 'private')", name=op.f("ck_guide_university_ownership_known")),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_guide_university")),
    )
    op.create_index(op.f("ix_guide_university_ownership"), "guide_university", ["ownership"], unique=False)


def downgrade() -> None:
    op.drop_index(op.f("ix_guide_university_ownership"), table_name="guide_university")
    op.drop_table("guide_university")
