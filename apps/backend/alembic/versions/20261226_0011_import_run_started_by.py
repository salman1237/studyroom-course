"""import_run: who started a run from the console

Revision ID: 0011
Revises: 0010
Create Date: 2026-12-26 09:00:00

F088: the console's Import now starts an import of every published set; the run records the admin who started it
(uid and username, as a guide change or a deletion record does). Null for the daily sync and the command line.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0011"
down_revision: str | Sequence[str] | None = "0010"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("import_run", sa.Column("started_by", sa.Text(), nullable=True))
    op.add_column("import_run", sa.Column("started_by_username", sa.Text(), nullable=True))


def downgrade() -> None:
    op.drop_column("import_run", "started_by_username")
    op.drop_column("import_run", "started_by")
