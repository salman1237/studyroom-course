"""add question bank

Revision ID: 0015
Revises: 0014
Create Date: 2026-12-31 19:46:32

F110 (D-084): the client's master SQL in tables of its own. Nothing existing changes.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0015"
down_revision: str | Sequence[str] | None = "0014"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "bank_exam",
        sa.Column("id", sa.Text(), nullable=False),
        sa.Column("university", sa.Text(), nullable=False),
        sa.Column("unit", sa.Text(), nullable=False),
        sa.Column("session", sa.Text(), nullable=False),
        sa.Column("year", sa.Integer(), nullable=True),
        sa.Column("exam_type", sa.Text(), nullable=False),
        sa.Column("set_label", sa.Text(), nullable=True),
        sa.Column("language", sa.Text(), nullable=True),
        sa.Column("question_count", sa.Integer(), nullable=True),
        sa.Column("duration_min", sa.Integer(), nullable=True),
        sa.Column("qa_status", sa.Text(), nullable=True),
        sa.Column("source", sa.Text(), nullable=False),
        sa.Column("source_ref", sa.Text(), nullable=True),
        sa.Column("raw", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.CheckConstraint("source IN ('campus365', 'web')", name=op.f("ck_bank_exam_source_known")),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_bank_exam")),
    )
    op.create_index(op.f("ix_bank_exam_university"), "bank_exam", ["university", "unit"], unique=False)
    op.create_table(
        "bank_question",
        sa.Column("id", sa.Text(), nullable=False),
        sa.Column("source", sa.Text(), nullable=False),
        sa.Column("subject_id", sa.Text(), nullable=False),
        sa.Column("subject_code", sa.Text(), nullable=False),
        sa.Column("chapter", sa.Text(), nullable=True),
        sa.Column("language", sa.Text(), nullable=False),
        sa.Column("stem", sa.Text(), nullable=False),
        sa.Column("stem_html", sa.Text(), nullable=True),
        sa.Column("options", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("answer", sa.CHAR(length=1), nullable=True),
        sa.Column("verified", sa.Boolean(), nullable=False),
        sa.Column("key_raw", sa.Text(), nullable=True),
        sa.Column("verification", sa.Text(), nullable=False),
        sa.Column("explanation", sa.Text(), nullable=True),
        sa.Column("problems", postgresql.ARRAY(sa.Text()), nullable=False),
        sa.Column("in_papers", sa.Boolean(), nullable=False),
        sa.Column("raw", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("imported_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint(
            "answer IS NULL OR answer IN ('A', 'B', 'C', 'D')", name=op.f("ck_bank_question_answer_is_choice_or_null")
        ),
        sa.CheckConstraint("source = 'campus365' OR NOT verified", name=op.f("ck_bank_question_web_is_not_verified")),
        sa.CheckConstraint("source IN ('campus365', 'web')", name=op.f("ck_bank_question_source_known")),
        sa.CheckConstraint(
            "answer IS NOT NULL OR cardinality(problems) > 0", name=op.f("ck_bank_question_no_answer_is_a_problem")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_bank_question")),
    )
    op.create_index(op.f("ix_bank_question_subject_id"), "bank_question", ["subject_id", "chapter"], unique=False)
    op.create_table(
        "bank_appearance",
        sa.Column("id", sa.Integer(), autoincrement=False, nullable=False),
        sa.Column("question_id", sa.Text(), nullable=False),
        sa.Column("exam_id", sa.Text(), nullable=False),
        sa.Column("question_no", sa.Integer(), nullable=True),
        sa.Column("language", sa.Text(), nullable=True),
        sa.Column("raw", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.ForeignKeyConstraint(
            ["exam_id"], ["bank_exam.id"], name=op.f("fk_bank_appearance_exam_id_bank_exam"), ondelete="CASCADE"
        ),
        sa.ForeignKeyConstraint(
            ["question_id"],
            ["bank_question.id"],
            name=op.f("fk_bank_appearance_question_id_bank_question"),
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_bank_appearance")),
    )
    op.create_index(op.f("ix_bank_appearance_exam_id"), "bank_appearance", ["exam_id"], unique=False)
    op.create_index(op.f("ix_bank_appearance_question_id"), "bank_appearance", ["question_id"], unique=False)
    op.create_table(
        "bank_written",
        sa.Column("id", sa.Integer(), autoincrement=False, nullable=False),
        sa.Column("exam_id", sa.Text(), nullable=False),
        sa.Column("question_no", sa.Integer(), nullable=True),
        sa.Column("subject", sa.Text(), nullable=True),
        sa.Column("text", sa.Text(), nullable=False),
        sa.Column("answer", sa.Text(), nullable=True),
        sa.Column("raw", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.ForeignKeyConstraint(
            ["exam_id"], ["bank_exam.id"], name=op.f("fk_bank_written_exam_id_bank_exam"), ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_bank_written")),
    )
    op.create_index(op.f("ix_bank_written_exam_id"), "bank_written", ["exam_id"], unique=False)


def downgrade() -> None:
    op.drop_index(op.f("ix_bank_written_exam_id"), table_name="bank_written")
    op.drop_table("bank_written")
    op.drop_index(op.f("ix_bank_appearance_question_id"), table_name="bank_appearance")
    op.drop_index(op.f("ix_bank_appearance_exam_id"), table_name="bank_appearance")
    op.drop_table("bank_appearance")
    op.drop_index(op.f("ix_bank_question_subject_id"), table_name="bank_question")
    op.drop_table("bank_question")
    op.drop_index(op.f("ix_bank_exam_university"), table_name="bank_exam")
    op.drop_table("bank_exam")
