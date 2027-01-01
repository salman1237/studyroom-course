"""An attempt's stored result columns from a grading, shared by submit and the corrections re-grade (F052), so a
re-graded attempt is stored exactly like a fresh one."""

from decimal import Decimal
from typing import Any

from app.domain.grading import FIVE, FOUR, GradedQuestion, GradeResult
from app.modules.attempts.models import SCORED_MODES
from app.modules.content.models import Question


def graded_questions(rows: list[Question]) -> list[GradedQuestion]:
    return [
        GradedQuestion(
            id=q.id,
            subject=q.subject_id,
            answer=q.answer,
            held=q.held,
            bonus=q.bonus,
            accepted=tuple(q.accepted or ()),
            options=FIVE if q.option_count == 5 else FOUR,
        )
        for q in rows
    ]


def result_values(mode: str, graded: GradeResult) -> dict[str, Any]:
    """The attempt row's result columns from a grading (a mark and percent for mocks and ranked mocks only,
    Exam_Engine_Spec §1).
    Shared with the corrections re-grade (F052), so a re-graded attempt is stored exactly like a fresh one."""
    mock = mode in SCORED_MODES
    return {
        # the reported string's value: equal to the exact mark (every input has <= mark_decimals places, D-025) and
        # with the column's places, so the POST response and a later read-back print the same "58.00"
        "mark": Decimal(graded.mark_text) if mock else None,
        "percent": Decimal(graded.percent_text) if mock else None,
        "scored_total": graded.scored_total,
        "full_marks": Decimal(graded.full_marks_text) if mock and graded.full_marks_text is not None else None,
        "counts": graded.counts.as_dict(),
        "by_subject": {
            name: {**s.as_dict(), "mark": s.mark_text if mock else None, "percent": s.percent_text if mock else None}
            for name, s in graded.by_subject.items()
        },
    }
