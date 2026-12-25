"""index attempt.submitted_at

Revision ID: 0009
Revises: 0008
Create Date: 2026-12-25 19:00:00

F082: the admin console's overview counts attempts handed in per day over the last 14 days for every learner. The
only index with `submitted_at` starts with `uid`, so that range read the whole table; this index serves it.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

from alembic import op

revision: str = "0009"
down_revision: str | Sequence[str] | None = "0008"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_index("ix_attempt_submitted_at", "attempt", ["submitted_at"], unique=False)


def downgrade() -> None:
    op.drop_index("ix_attempt_submitted_at", table_name="attempt")
