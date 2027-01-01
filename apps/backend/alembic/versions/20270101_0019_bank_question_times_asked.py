"""in how many different tests a bank question came

Revision ID: 0019
Revises: 0018
Create Date: 2027-01-01 19:00:00

F120 (D-092): `bank_appearance.same_question` (the master SQL joins questions by their stem alone, so some appearances
are of another question), `bank_appearance.tagged` (the ones shown and counted: one name per test) and
`bank_question.times_asked`. All are worked out by the importer, so a bank loaded before this says "once" everywhere
until it is loaded again.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0019"
down_revision: str | Sequence[str] | None = "0018"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "bank_appearance", sa.Column("same_question", sa.Boolean(), server_default=sa.text("true"), nullable=False)
    )
    op.add_column("bank_appearance", sa.Column("tagged", sa.Boolean(), server_default=sa.text("true"), nullable=False))
    op.add_column("bank_question", sa.Column("times_asked", sa.Integer(), server_default=sa.text("1"), nullable=False))
    op.create_check_constraint("times_asked_non_negative", "bank_question", "times_asked >= 0")


def downgrade() -> None:
    op.drop_constraint("times_asked_non_negative", "bank_question", type_="check")
    op.drop_column("bank_question", "times_asked")
    op.drop_column("bank_appearance", "tagged")
    op.drop_column("bank_appearance", "same_question")
