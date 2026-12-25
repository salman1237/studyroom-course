"""add question_report

Revision ID: 0007
Revises: 0006
Create Date: 2026-12-25 07:20:03.293748

F061 (FR-5.5, Q-07): "Report this question". One row per report; staff close it on the admin page. One open report
per learner and question (partial unique index); a learner's reports go with their learner row (F060, cascade). The
question is in the release and the release of the set (composite foreign keys).

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0007"
down_revision: str | Sequence[str] | None = "0006"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "question_report",
        sa.Column("id", sa.UUID(), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("uid", sa.Text(), nullable=False),
        sa.Column("note_code", sa.Text(), nullable=False),
        sa.Column("release_id", sa.UUID(), nullable=False),
        sa.Column("question_id", sa.Text(), nullable=False),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("note", sa.Text(), nullable=True),
        sa.Column("status", sa.Text(), server_default=sa.text("'open'"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("done_by", sa.Text(), nullable=True),
        sa.Column("done_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "(status = 'done') = (done_at IS NOT NULL AND done_by IS NOT NULL)",
            name=op.f("ck_question_report_done_has_who"),
        ),
        sa.CheckConstraint(
            "reason IN ('wrong_answer', 'wrong_question', 'typo', 'image', 'other')",
            name=op.f("ck_question_report_reason_known"),
        ),
        sa.CheckConstraint("status IN ('open', 'done')", name=op.f("ck_question_report_status_known")),
        sa.CheckConstraint(
            "note IS NULL OR char_length(note) BETWEEN 1 AND 500", name=op.f("ck_question_report_note_length")
        ),
        sa.ForeignKeyConstraint(
            ["release_id", "note_code"],
            ["question_set_release.id", "question_set_release.note_code"],
            name=op.f("fk_question_report_release_id_question_set_release"),
        ),
        sa.ForeignKeyConstraint(
            ["release_id", "question_id"],
            ["question.release_id", "question.id"],
            name=op.f("fk_question_report_release_id_question"),
        ),
        sa.ForeignKeyConstraint(
            ["uid"], ["learner.uid"], name=op.f("fk_question_report_uid_learner"), ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_question_report")),
    )
    op.create_index("ix_question_report_status_updated", "question_report", ["status", "updated_at"], unique=False)
    op.create_index(op.f("ix_question_report_uid"), "question_report", ["uid"], unique=False)
    op.create_index(
        "uq_question_report_open_per_learner",
        "question_report",
        ["uid", "note_code", "question_id"],
        unique=True,
        postgresql_where=sa.text("status = 'open'"),
    )


def downgrade() -> None:
    op.drop_index(
        "uq_question_report_open_per_learner", table_name="question_report", postgresql_where=sa.text("status = 'open'")
    )
    op.drop_index(op.f("ix_question_report_uid"), table_name="question_report")
    op.drop_index("ix_question_report_status_updated", table_name="question_report")
    op.drop_table("question_report")
