"""add ranked_attempt and the ranked mode

Revision ID: 0008
Revises: 0007
Create Date: 2026-12-25 07:51:03.791485

F050 (FR-4.8, D-060): ranked mocks. `ranked_attempt` is one learner's one ranked attempt of a ranked-only set, timed by
the server; `attempt.mode` gains `ranked`, which has a mark and percent like a mock. Downgrade deletes ranked attempts
(their answers go by cascade): mode `ranked` can't exist before this revision.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0008"
down_revision: str | Sequence[str] | None = "0007"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "ranked_attempt",
        sa.Column("attempt_id", sa.UUID(), nullable=False),
        sa.Column("uid", sa.Text(), nullable=False),
        sa.Column("note_code", sa.Text(), nullable=False),
        sa.Column("release_id", sa.UUID(), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("upload_by", sa.DateTime(timezone=True), nullable=False),
        sa.Column("submitted_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("on_time", sa.Boolean(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint(
            "(submitted_at IS NULL) = (on_time IS NULL)", name=op.f("ck_ranked_attempt_on_time_when_submitted")
        ),
        sa.CheckConstraint("ends_at > started_at", name=op.f("ck_ranked_attempt_ends_after_start")),
        sa.CheckConstraint("upload_by >= ends_at", name=op.f("ck_ranked_attempt_upload_after_end")),
        sa.ForeignKeyConstraint(
            ["release_id", "note_code"],
            ["question_set_release.id", "question_set_release.note_code"],
            name="fk_ranked_attempt_release_id_question_set_release",
        ),
        sa.ForeignKeyConstraint(
            ["uid"], ["learner.uid"], name=op.f("fk_ranked_attempt_uid_learner"), ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint("attempt_id", name=op.f("pk_ranked_attempt")),
        sa.UniqueConstraint("uid", "note_code", name=op.f("uq_ranked_attempt_uid_note_code")),
    )
    op.create_index(op.f("ix_ranked_attempt_uid"), "ranked_attempt", ["uid"], unique=False)
    op.drop_constraint(op.f("ck_attempt_mode_known"), "attempt", type_="check")
    op.create_check_constraint(
        op.f("ck_attempt_mode_known"), "attempt", "mode IN ('mock', 'practice', 'drill', 'ranked')"
    )
    op.drop_constraint(op.f("ck_attempt_mark_only_for_mock"), "attempt", type_="check")
    op.create_check_constraint(
        op.f("ck_attempt_mark_only_for_scored"),
        "attempt",
        "(mode IN ('mock', 'ranked')) = (mark IS NOT NULL AND percent IS NOT NULL)",
    )


def downgrade() -> None:
    op.execute("DELETE FROM attempt WHERE mode = 'ranked'")
    op.drop_constraint(op.f("ck_attempt_mark_only_for_scored"), "attempt", type_="check")
    op.create_check_constraint(
        op.f("ck_attempt_mark_only_for_mock"), "attempt", "(mode = 'mock') = (mark IS NOT NULL AND percent IS NOT NULL)"
    )
    op.drop_constraint(op.f("ck_attempt_mode_known"), "attempt", type_="check")
    op.create_check_constraint(op.f("ck_attempt_mode_known"), "attempt", "mode IN ('mock', 'practice', 'drill')")
    op.drop_index(op.f("ix_ranked_attempt_uid"), table_name="ranked_attempt")
    op.drop_table("ranked_attempt")
