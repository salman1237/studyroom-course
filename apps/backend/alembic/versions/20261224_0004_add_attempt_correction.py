"""add attempt_correction

Revision ID: 0004
Revises: 0003
Create Date: 2026-12-24 18:18:19.018485

F052 (FR-16, D-047): one row per re-grade of a stored attempt onto a newer release of its set, with the mark before
and after and the corrected question ids; `seen_at` once the student's app has stored the new result.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0004"
down_revision: str | Sequence[str] | None = "0003"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "attempt_correction",
        sa.Column("id", sa.UUID(), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("attempt_id", sa.UUID(), nullable=False),
        sa.Column("from_release_id", sa.UUID(), nullable=False),
        sa.Column("to_release_id", sa.UUID(), nullable=False),
        sa.Column("old_mark", sa.Numeric(precision=7, scale=2), nullable=True),
        sa.Column("new_mark", sa.Numeric(precision=7, scale=2), nullable=True),
        sa.Column("old_percent", sa.Numeric(precision=5, scale=1), nullable=True),
        sa.Column("new_percent", sa.Numeric(precision=5, scale=1), nullable=True),
        sa.Column("corrected_question_ids", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("seen_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["attempt.attempt_id"],
            name=op.f("fk_attempt_correction_attempt_id_attempt"),
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["from_release_id"],
            ["question_set_release.id"],
            name=op.f("fk_attempt_correction_from_release_id_question_set_release"),
        ),
        sa.ForeignKeyConstraint(
            ["to_release_id"],
            ["question_set_release.id"],
            name=op.f("fk_attempt_correction_to_release_id_question_set_release"),
        ),
        sa.CheckConstraint("from_release_id <> to_release_id", name=op.f("ck_attempt_correction_other_release")),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_attempt_correction")),
    )
    op.create_index(op.f("ix_attempt_correction_attempt_id"), "attempt_correction", ["attempt_id"], unique=False)


def downgrade() -> None:
    op.drop_index(op.f("ix_attempt_correction_attempt_id"), table_name="attempt_correction")
    op.drop_table("attempt_correction")
