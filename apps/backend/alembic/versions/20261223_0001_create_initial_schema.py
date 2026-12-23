"""create initial schema

Revision ID: 0001
Revises:
Create Date: 2026-12-23 07:46:12.697971

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0001"
down_revision: str | Sequence[str] | None = None
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "import_run",
        sa.Column("id", sa.UUID(), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("finished_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("mode", sa.Text(), nullable=False),
        sa.Column("sets_ok", sa.Integer(), server_default=sa.text("0"), nullable=False),
        sa.Column("sets_failed", sa.Integer(), server_default=sa.text("0"), nullable=False),
        sa.Column(
            "report", postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False
        ),
        sa.CheckConstraint("sets_ok >= 0 AND sets_failed >= 0", name=op.f("ck_import_run_counts_non_negative")),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_import_run")),
    )
    op.create_table(
        "learner",
        sa.Column("uid", sa.Text(), nullable=False),
        sa.Column("username", sa.Text(), nullable=True),
        sa.Column("first_seen_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("last_seen_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.PrimaryKeyConstraint("uid", name=op.f("pk_learner")),
    )
    op.create_table(
        "university",
        sa.Column("code", sa.Text(), nullable=False),
        sa.Column("name_en", sa.Text(), nullable=False),
        sa.Column("name_bn", sa.Text(), nullable=False),
        sa.Column("negative_marking_default", sa.Numeric(precision=4, scale=2), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint(
            "negative_marking_default >= 0", name=op.f("ck_university_negative_marking_default_non_negative")
        ),
        sa.PrimaryKeyConstraint("code", name=op.f("pk_university")),
    )
    op.create_table(
        "course",
        sa.Column("id", sa.Text(), nullable=False),
        sa.Column("university_code", sa.Text(), nullable=False),
        sa.Column("unit_code", sa.Text(), nullable=False),
        sa.Column("language", sa.Text(), nullable=False),
        sa.Column("title_en", sa.Text(), nullable=False),
        sa.Column("title_bn", sa.Text(), nullable=False),
        sa.Column("is_demo", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint("language IN ('bn', 'en')", name=op.f("ck_course_language_known")),
        sa.ForeignKeyConstraint(
            ["university_code"], ["university.code"], name=op.f("fk_course_university_code_university")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_course")),
    )
    op.create_index(op.f("ix_course_university_code"), "course", ["university_code"], unique=False)
    op.create_table(
        "question_set",
        sa.Column("note_code", sa.Text(), nullable=False),
        sa.Column("course_id", sa.Text(), nullable=False),
        sa.Column("academic_year", sa.Text(), nullable=False),
        sa.Column("set_label", sa.Text(), nullable=True),
        sa.Column("twin_note_code", sa.Text(), nullable=True),
        sa.Column("current_release", sa.Text(), nullable=True),
        sa.Column("status", sa.Text(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.ForeignKeyConstraint(["course_id"], ["course.id"], name=op.f("fk_question_set_course_id_course")),
        sa.PrimaryKeyConstraint("note_code", name=op.f("pk_question_set")),
    )
    op.create_index(op.f("ix_question_set_course_id"), "question_set", ["course_id"], unique=False)
    op.create_table(
        "question_set_release",
        sa.Column("id", sa.UUID(), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("note_code", sa.Text(), nullable=False),
        sa.Column("release", sa.Text(), nullable=False),
        sa.Column("source_hash", sa.Text(), nullable=False),
        sa.Column("duration_min", sa.Integer(), nullable=False),
        sa.Column("negative_marking", sa.Numeric(precision=4, scale=2), nullable=False),
        sa.Column("total_questions", sa.Integer(), nullable=False),
        sa.Column("bundle", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("imported_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint("duration_min > 0", name=op.f("ck_question_set_release_duration_positive")),
        sa.CheckConstraint("negative_marking >= 0", name=op.f("ck_question_set_release_negative_marking_non_negative")),
        sa.CheckConstraint("total_questions > 0", name=op.f("ck_question_set_release_total_questions_positive")),
        sa.ForeignKeyConstraint(
            ["note_code"], ["question_set.note_code"], name=op.f("fk_question_set_release_note_code_question_set")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_question_set_release")),
        sa.UniqueConstraint("id", "note_code", name=op.f("uq_question_set_release_id_note_code")),
        sa.UniqueConstraint("note_code", "release", name=op.f("uq_question_set_release_note_code_release")),
    )
    op.create_table(
        "attempt",
        sa.Column("attempt_id", sa.UUID(), nullable=False),
        sa.Column("uid", sa.Text(), nullable=False),
        sa.Column("note_code", sa.Text(), nullable=False),
        sa.Column("release_id", sa.UUID(), nullable=False),
        sa.Column("mode", sa.Text(), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("submitted_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("time_taken_seconds", sa.Integer(), nullable=False),
        sa.Column("mark", sa.Numeric(precision=7, scale=2), nullable=True),
        sa.Column("percent", sa.Numeric(precision=5, scale=1), nullable=True),
        sa.Column("scored_total", sa.Integer(), nullable=False),
        sa.Column("counts", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("by_subject", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("payload_hash", sa.Text(), nullable=False),
        sa.Column("client_mark", sa.Numeric(precision=7, scale=2), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint(
            "(mode = 'mock') = (mark IS NOT NULL AND percent IS NOT NULL)", name=op.f("ck_attempt_mark_only_for_mock")
        ),
        sa.CheckConstraint("mode IN ('mock', 'practice', 'drill')", name=op.f("ck_attempt_mode_known")),
        sa.CheckConstraint("scored_total >= 0", name=op.f("ck_attempt_scored_total_non_negative")),
        sa.CheckConstraint("time_taken_seconds >= 0", name=op.f("ck_attempt_time_taken_non_negative")),
        sa.ForeignKeyConstraint(
            ["note_code"], ["question_set.note_code"], name=op.f("fk_attempt_note_code_question_set")
        ),
        sa.ForeignKeyConstraint(
            ["release_id", "note_code"],
            ["question_set_release.id", "question_set_release.note_code"],
            name="fk_attempt_release_id_question_set_release",
        ),
        sa.ForeignKeyConstraint(["uid"], ["learner.uid"], name=op.f("fk_attempt_uid_learner")),
        sa.PrimaryKeyConstraint("attempt_id", name=op.f("pk_attempt")),
    )
    op.create_index(op.f("ix_attempt_release_id"), "attempt", ["release_id"], unique=False)
    op.create_index(
        "ix_attempt_uid_note_code_submitted_at",
        "attempt",
        ["uid", "note_code", sa.literal_column("submitted_at DESC")],
        unique=False,
    )
    op.create_table(
        "question",
        sa.Column("release_id", sa.UUID(), nullable=False),
        sa.Column("id", sa.Text(), nullable=False),
        sa.Column("num", sa.Integer(), nullable=False),
        sa.Column("subject_id", sa.Text(), nullable=False),
        sa.Column("answer", sa.CHAR(length=1), nullable=False),
        sa.Column("held", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("bonus", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.CheckConstraint("answer IN ('A', 'B', 'C', 'D')", name=op.f("ck_question_answer_is_choice")),
        sa.CheckConstraint("num > 0", name=op.f("ck_question_num_positive")),
        sa.ForeignKeyConstraint(
            ["release_id"],
            ["question_set_release.id"],
            name=op.f("fk_question_release_id_question_set_release"),
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("release_id", "id", name=op.f("pk_question")),
        sa.UniqueConstraint("release_id", "num", name=op.f("uq_question_release_id_num")),
    )
    op.create_index(op.f("ix_question_subject_id"), "question", ["subject_id"], unique=False)
    op.create_table(
        "attempt_answer",
        sa.Column("attempt_id", sa.UUID(), nullable=False),
        sa.Column("question_id", sa.Text(), nullable=False),
        sa.Column("choice", sa.CHAR(length=1), nullable=True),
        sa.Column("outcome", sa.Text(), nullable=False),
        sa.Column("flagged", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.CheckConstraint(
            "choice IS NULL OR choice IN ('A', 'B', 'C', 'D')", name=op.f("ck_attempt_answer_choice_is_choice")
        ),
        sa.CheckConstraint(
            "outcome IN ('right', 'wrong', 'blank', 'held', 'bonus')", name=op.f("ck_attempt_answer_outcome_known")
        ),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["attempt.attempt_id"],
            name=op.f("fk_attempt_answer_attempt_id_attempt"),
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("attempt_id", "question_id", name=op.f("pk_attempt_answer")),
    )
    op.create_index(op.f("ix_attempt_answer_question_id"), "attempt_answer", ["question_id"], unique=False)


def downgrade() -> None:
    op.drop_index(op.f("ix_attempt_answer_question_id"), table_name="attempt_answer")
    op.drop_table("attempt_answer")
    op.drop_index(op.f("ix_question_subject_id"), table_name="question")
    op.drop_table("question")
    op.drop_index("ix_attempt_uid_note_code_submitted_at", table_name="attempt")
    op.drop_index(op.f("ix_attempt_release_id"), table_name="attempt")
    op.drop_table("attempt")
    op.drop_table("question_set_release")
    op.drop_index(op.f("ix_question_set_course_id"), table_name="question_set")
    op.drop_table("question_set")
    op.drop_index(op.f("ix_course_university_code"), table_name="course")
    op.drop_table("course")
    op.drop_table("university")
    op.drop_table("learner")
    op.drop_table("import_run")
