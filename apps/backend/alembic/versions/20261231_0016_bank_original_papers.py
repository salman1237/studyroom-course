"""bank original papers

Revision ID: 0016
Revises: 0015
Create Date: 2026-12-31 20:39:27

F113 (D-085): keys, options and maths restored from the original papers, and what the app draws. A question stored
before this has no content yet: it is not ready until the bank is loaded again (nothing it said is lost: `raw`).

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0016"
down_revision: str | Sequence[str] | None = "0015"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("bank_question", sa.Column("restored_from", sa.Text(), nullable=True))
    op.add_column("bank_question", sa.Column("content", postgresql.JSONB(astext_type=sa.Text()), nullable=True))
    op.add_column("bank_question", sa.Column("accepted", postgresql.ARRAY(sa.Text()), nullable=True))
    op.create_check_constraint(
        "accepted_lists_the_answer",
        "bank_question",
        "accepted IS NULL OR (answer = ANY(accepted) AND cardinality(accepted) >= 2)",
    )
    op.execute(
        "UPDATE bank_question SET problems = array_append(problems, 'load_again') "
        "WHERE content IS NULL AND cardinality(problems) = 0"
    )
    op.create_check_constraint("ready_has_content", "bank_question", "content IS NOT NULL OR cardinality(problems) > 0")
    op.drop_constraint("answer_is_choice_or_null", "bank_question", type_="check")
    op.create_check_constraint(
        "answer_is_choice_or_null", "bank_question", "answer IS NULL OR answer IN ('A', 'B', 'C', 'D', 'E')"
    )
    op.create_check_constraint(
        "answer_is_an_option", "bank_question", "answer IS NULL OR jsonb_exists(options, answer::text)"
    )


def downgrade() -> None:
    # first: a question not loaded again since the upgrade is ready without content in the older table
    op.drop_constraint("ready_has_content", "bank_question", type_="check")
    op.drop_constraint("accepted_lists_the_answer", "bank_question", type_="check")
    op.execute(
        "UPDATE bank_question SET problems = array_remove(problems, 'load_again') "
        "WHERE 'load_again' = ANY(problems) AND answer IS NOT NULL"
    )
    # the older table can't say that several options are right
    op.execute("UPDATE bank_question SET problems = array_append(problems, 'no_answer') WHERE accepted IS NOT NULL")
    op.drop_column("bank_question", "accepted")
    op.drop_constraint("answer_is_an_option", "bank_question", type_="check")
    op.drop_constraint("answer_is_choice_or_null", "bank_question", type_="check")
    # the older table has no fifth option: such a question is kept back, its key stays in `raw`
    op.execute(
        "UPDATE bank_question SET answer = NULL, problems = array_append(problems, 'no_answer') WHERE answer = 'E'"
    )
    op.create_check_constraint(
        "answer_is_choice_or_null", "bank_question", "answer IS NULL OR answer IN ('A', 'B', 'C', 'D')"
    )
    op.drop_column("bank_question", "content")
    op.drop_column("bank_question", "restored_from")
