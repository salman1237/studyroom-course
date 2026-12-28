"""question.accepted: every right option of a key that names several

Revision ID: 0012
Revises: 0011
Create Date: 2026-12-28 12:00:00

F104 (D-083): some papers' keys name several options ("A,B,D"); any of them is right. The release bundle carries
`accepted`; the question row denormalises it for grading. Null on every existing row (only `answer` is right), so
nothing stored changes. The check keeps it two or more distinct options of A-D with the (non-null) answer among
them (`NULL = ANY(...)` is NULL, which a CHECK would let pass, so the answer is required explicitly).

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0012"
down_revision: str | Sequence[str] | None = "0011"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("question", sa.Column("accepted", postgresql.ARRAY(sa.Text()), nullable=True))
    op.create_check_constraint(
        "accepted_lists_the_answer",
        "question",
        "accepted IS NULL OR (answer IS NOT NULL AND answer = ANY(accepted) AND cardinality(accepted) >= 2 "
        "AND accepted <@ ARRAY['A','B','C','D']::text[] AND cardinality(array_positions(accepted, 'A')) <= 1 "
        "AND cardinality(array_positions(accepted, 'B')) <= 1 AND cardinality(array_positions(accepted, 'C')) <= 1 "
        "AND cardinality(array_positions(accepted, 'D')) <= 1)",
    )


def downgrade() -> None:
    op.drop_constraint("accepted_lists_the_answer", "question", type_="check")
    op.drop_column("question", "accepted")
