"""learner_deletion: the audit of an admin's deletion of a student's course data

Revision ID: 0010
Revises: 0009
Create Date: 2026-12-25 23:00:00

F085: the console's students page deletes a student's course data (the same rows as DELETE /api/v1/me) on a
deletion request; each one is recorded here with the admin who did it, when, and the counts. The student is kept
only as a hash of the uid.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0010"
down_revision: str | Sequence[str] | None = "0009"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "learner_deletion",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("uid_hash", sa.Text(), nullable=False),
        sa.Column("by_uid", sa.Text(), nullable=False),
        sa.Column("by_username", sa.Text(), nullable=True),
        sa.Column("at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("attempts", sa.Integer(), nullable=False),
        sa.Column("reports", sa.Integer(), nullable=False),
        sa.Column("ranked", sa.Integer(), nullable=False),
        sa.CheckConstraint(
            "attempts >= 0 AND reports >= 0 AND ranked >= 0",
            name=op.f("ck_learner_deletion_counts_non_negative"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_learner_deletion")),
    )
    op.create_index(op.f("ix_learner_deletion_uid_hash"), "learner_deletion", ["uid_hash"], unique=False)
    op.create_index("ix_learner_deletion_at", "learner_deletion", [sa.text("at DESC")], unique=False)


def downgrade() -> None:
    op.drop_index("ix_learner_deletion_at", table_name="learner_deletion")
    op.drop_index(op.f("ix_learner_deletion_uid_hash"), table_name="learner_deletion")
    op.drop_table("learner_deletion")
