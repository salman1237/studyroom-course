"""add attempt.client_percent

Revision ID: 0003
Revises: 0002
Create Date: 2026-12-23 20:00:00.000000

F020 (D-026): `grade_matches_client` compares the app's percent as well as its mark, so a percent-rounding bug in the
Dart engine is reported. Nullable: practice/drill and clients that send no percent store none.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0003"
down_revision: str | Sequence[str] | None = "0002"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("attempt", sa.Column("client_percent", sa.Numeric(precision=5, scale=1), nullable=True))


def downgrade() -> None:
    op.drop_column("attempt", "client_percent")
