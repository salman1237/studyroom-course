"""five-option questions: question.option_count and choices A-E

Revision ID: 0013
Revises: 0012
Create Date: 2026-12-28 16:00:00

F105 (D-083): some papers have five options (A-E), alone or mixed with four-option questions. `question.option_count`
(4 or 5, default 4: every existing row is a four-option question, nothing stored changes) says which; the key and a
student's choice may be E, but only on a five-option question. The answer, accepted and attempt choice checks are
widened to A-E. Downgrading narrows them back, so it fails once a five-option row or a stored choice E exists (as a
narrowing migration should: nothing is silently dropped).

Committed migrations are frozen (Rule D5): fix forward with a new revision.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0013"
down_revision: str | Sequence[str] | None = "0012"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

_ACCEPTED_ABCD = (
    "accepted IS NULL OR (answer IS NOT NULL AND answer = ANY(accepted) AND cardinality(accepted) >= 2 "
    "AND accepted <@ ARRAY['A','B','C','D']::text[] AND cardinality(array_positions(accepted, 'A')) <= 1 "
    "AND cardinality(array_positions(accepted, 'B')) <= 1 AND cardinality(array_positions(accepted, 'C')) <= 1 "
    "AND cardinality(array_positions(accepted, 'D')) <= 1)"
)
_ACCEPTED_ABCDE = (
    "accepted IS NULL OR (answer IS NOT NULL AND answer = ANY(accepted) AND cardinality(accepted) >= 2 "
    "AND accepted <@ ARRAY['A','B','C','D','E']::text[] AND cardinality(array_positions(accepted, 'A')) <= 1 "
    "AND cardinality(array_positions(accepted, 'B')) <= 1 AND cardinality(array_positions(accepted, 'C')) <= 1 "
    "AND cardinality(array_positions(accepted, 'D')) <= 1 AND cardinality(array_positions(accepted, 'E')) <= 1)"
)


def upgrade() -> None:
    op.add_column("question", sa.Column("option_count", sa.Integer(), server_default=sa.text("4"), nullable=False))
    op.create_check_constraint("option_count_four_or_five", "question", "option_count IN (4, 5)")
    op.create_check_constraint(
        "e_only_on_five_options",
        "question",
        "option_count = 5 OR (answer IS DISTINCT FROM 'E' AND (accepted IS NULL OR NOT 'E' = ANY(accepted)))",
    )
    op.drop_constraint(op.f("ck_question_answer_is_choice_or_null"), "question", type_="check")
    op.create_check_constraint(
        op.f("ck_question_answer_is_choice_or_null"),
        "question",
        "answer IS NULL OR answer IN ('A', 'B', 'C', 'D', 'E')",
    )
    op.drop_constraint("accepted_lists_the_answer", "question", type_="check")
    op.create_check_constraint("accepted_lists_the_answer", "question", _ACCEPTED_ABCDE)
    op.drop_constraint(op.f("ck_attempt_answer_choice_is_choice"), "attempt_answer", type_="check")
    op.create_check_constraint(
        op.f("ck_attempt_answer_choice_is_choice"),
        "attempt_answer",
        "choice IS NULL OR choice IN ('A', 'B', 'C', 'D', 'E')",
    )


def downgrade() -> None:
    op.drop_constraint(op.f("ck_attempt_answer_choice_is_choice"), "attempt_answer", type_="check")
    op.create_check_constraint(
        op.f("ck_attempt_answer_choice_is_choice"), "attempt_answer", "choice IS NULL OR choice IN ('A', 'B', 'C', 'D')"
    )
    op.drop_constraint("accepted_lists_the_answer", "question", type_="check")
    op.create_check_constraint("accepted_lists_the_answer", "question", _ACCEPTED_ABCD)
    op.drop_constraint(op.f("ck_question_answer_is_choice_or_null"), "question", type_="check")
    op.create_check_constraint(
        op.f("ck_question_answer_is_choice_or_null"), "question", "answer IS NULL OR answer IN ('A', 'B', 'C', 'D')"
    )
    op.drop_constraint("e_only_on_five_options", "question", type_="check")
    op.drop_constraint("option_count_four_or_five", "question", type_="check")
    op.drop_column("question", "option_count")
