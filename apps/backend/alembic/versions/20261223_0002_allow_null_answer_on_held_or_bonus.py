"""allow a null answer on a held or bonus question

Revision ID: 0002
Revises: 0001
Create Date: 2026-12-23 18:00:00.000000

D-018: the source gives every held question, and a bonus question with no correct option, `answer: null`. Any other
question still needs A-D, enforced here as well as in the importer.

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0002"
down_revision: str | Sequence[str] | None = "0001"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_constraint(op.f("ck_question_answer_is_choice"), "question", type_="check")
    op.alter_column("question", "answer", existing_type=sa.CHAR(length=1), nullable=True)
    op.create_check_constraint(
        op.f("ck_question_answer_is_choice_or_null"), "question", "answer IS NULL OR answer IN ('A', 'B', 'C', 'D')"
    )
    op.create_check_constraint(
        op.f("ck_question_answer_null_only_held_or_bonus"), "question", "answer IS NOT NULL OR held OR bonus"
    )


def downgrade() -> None:
    # Questions are imported content (Rule A1): they are never deleted or given an invented answer to make a
    # downgrade pass, so a database holding a question with no answer cannot go below 0002.
    nulls = op.get_bind().scalar(sa.text("SELECT count(*) FROM question WHERE answer IS NULL"))
    if nulls:
        raise RuntimeError(
            f"ERROR  cannot downgrade below 0002: {nulls} question(s) have no answer (held or bonus, D-018)\n"
            "WHY    0001 requires an answer on every question, and imported answers are never invented (Rule A1).\n"
            "FIX    Downgrade only an empty database (e.g. a fresh test DB); otherwise fix forward with a new revision."
        )
    op.drop_constraint(op.f("ck_question_answer_null_only_held_or_bonus"), "question", type_="check")
    op.drop_constraint(op.f("ck_question_answer_is_choice_or_null"), "question", type_="check")
    op.alter_column("question", "answer", existing_type=sa.CHAR(length=1), nullable=False)
    op.create_check_constraint(op.f("ck_question_answer_is_choice"), "question", "answer IN ('A', 'B', 'C', 'D')")
