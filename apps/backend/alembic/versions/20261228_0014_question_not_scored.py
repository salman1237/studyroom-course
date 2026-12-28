"""question.not_scored: shown with a note, never scored

Revision ID: 0014
Revises: 0013
Create Date: 2026-12-28 20:00:00

F106 (D-083): a question whose figure is only in the original paper, that the source shows broken, or whose option E
reads only "Blank" is imported but never scored. The row is held (so every count and the grading leave it out) and
`not_scored` says why. Null on every existing row: nothing stored changes.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0014"
down_revision: str | Sequence[str] | None = "0013"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("question", sa.Column("not_scored", sa.Text(), nullable=True))
    op.create_check_constraint(
        "not_scored_is_held",
        "question",
        "not_scored IS NULL OR (not_scored IN ('figure_missing', 'display_broken', 'blank_option') AND held)",
    )


def downgrade() -> None:
    op.drop_constraint("not_scored_is_held", "question", type_="check")
    op.drop_column("question", "not_scored")
