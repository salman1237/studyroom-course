"""a student's choices in the app, kept with their account

Revision ID: 0021
Revises: 0020
Create Date: 2027-01-02 20:00:00

F134 (D-105). Goes with the learner row.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0021"
down_revision: str | Sequence[str] | None = "0020"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "learner_preferences",
        sa.Column("uid", sa.Text(), nullable=False),
        sa.Column("choices", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint("jsonb_typeof(choices) = 'object'", name=op.f("ck_learner_preferences_choices_is_object")),
        sa.ForeignKeyConstraint(
            ["uid"], ["learner.uid"], name=op.f("fk_learner_preferences_uid_learner"), ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint("uid", name=op.f("pk_learner_preferences")),
    )


def downgrade() -> None:
    op.drop_table("learner_preferences")
