"""a paper's own mark per right answer

Revision ID: 0017
Revises: 0016
Create Date: 2027-01-01 05:00:00

F115 (D-089): RU gives 100 marks for 80 questions. `question_set_release.mark_per_correct` (null: 1, as every paper
before) and `attempt.full_marks` (what the scored questions are worth together; null: 1 each, so scored_total).

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0017"
down_revision: str | Sequence[str] | None = "0016"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("question_set_release", sa.Column("mark_per_correct", sa.Numeric(4, 2), nullable=True))
    op.create_check_constraint("mark_per_correct_positive", "question_set_release", "mark_per_correct > 0")
    op.add_column("attempt", sa.Column("full_marks", sa.Numeric(7, 2), nullable=True))
    op.create_check_constraint("full_marks_non_negative", "attempt", "full_marks >= 0")


def downgrade() -> None:
    op.drop_constraint("full_marks_non_negative", "attempt", type_="check")
    op.drop_column("attempt", "full_marks")
    op.drop_constraint("mark_per_correct_positive", "question_set_release", type_="check")
    op.drop_column("question_set_release", "mark_per_correct")
