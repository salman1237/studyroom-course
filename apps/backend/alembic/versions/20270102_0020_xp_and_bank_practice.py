"""XP events, question-bank practices, and a student's choice to be on the leaderboards

Revision ID: 0020
Revises: 0019
Create Date: 2027-01-02 18:30:00

F129 (D-100). All of a student's rows go with their learner row.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0020"
down_revision: str | Sequence[str] | None = "0019"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("learner", sa.Column("on_board", sa.Boolean(), server_default=sa.text("true"), nullable=False))
    op.create_table(
        "xp_event",
        sa.Column("uid", sa.Text(), nullable=False),
        sa.Column("ref", sa.Text(), nullable=False),
        sa.Column("kind", sa.Text(), nullable=False),
        sa.Column("points", sa.Integer(), nullable=False),
        sa.Column("unit", sa.Text(), nullable=True),
        sa.Column("source_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint(
            "kind IN ('right', 'fixed', 'mock', 'mock_again', 'both')", name=op.f("ck_xp_event_kind_known")
        ),
        sa.CheckConstraint("points > 0", name=op.f("ck_xp_event_points_positive")),
        sa.ForeignKeyConstraint(["uid"], ["learner.uid"], name=op.f("fk_xp_event_uid_learner"), ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("uid", "ref", name=op.f("pk_xp_event")),
    )
    op.create_index("ix_xp_event_at", "xp_event", ["at", "uid", "points"], unique=False)
    op.create_index("ix_xp_event_unit_at", "xp_event", ["unit", "at"], unique=False)
    op.create_index("ix_xp_event_source_id", "xp_event", ["source_id"], unique=False)
    op.create_table(
        "bank_practice",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("uid", sa.Text(), nullable=False),
        sa.Column("course_id", sa.Text(), nullable=True),
        sa.Column("seconds", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint("seconds >= 0", name=op.f("ck_bank_practice_seconds_non_negative")),
        sa.ForeignKeyConstraint(
            ["uid"], ["learner.uid"], name=op.f("fk_bank_practice_uid_learner"), ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_bank_practice")),
    )
    op.create_index("ix_bank_practice_uid_created_at", "bank_practice", ["uid", "created_at"], unique=False)
    op.create_table(
        "bank_practice_answer",
        sa.Column("practice_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("question_id", sa.Text(), nullable=False),
        sa.Column("choice", sa.CHAR(length=1), nullable=True),
        sa.Column("is_right", sa.Boolean(), nullable=True),
        sa.Column("verified", sa.Boolean(), nullable=False),
        sa.CheckConstraint(
            "choice IS NULL OR choice IN ('A', 'B', 'C', 'D', 'E')",
            name=op.f("ck_bank_practice_answer_choice_is_choice"),
        ),
        sa.CheckConstraint(
            "(choice IS NULL) = (is_right IS NULL)", name=op.f("ck_bank_practice_answer_right_or_wrong_when_answered")
        ),
        sa.ForeignKeyConstraint(
            ["practice_id"],
            ["bank_practice.id"],
            name=op.f("fk_bank_practice_answer_practice_id_bank_practice"),
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("practice_id", "question_id", name=op.f("pk_bank_practice_answer")),
    )
    op.create_index(op.f("ix_bank_practice_answer_question_id"), "bank_practice_answer", ["question_id"], unique=False)


def downgrade() -> None:
    op.drop_table("bank_practice_answer")
    op.drop_table("bank_practice")
    op.drop_table("xp_event")
    op.drop_column("learner", "on_board")
