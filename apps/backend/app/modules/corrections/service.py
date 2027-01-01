"""Corrections (FR-16, docs/Content_Pipeline.md §8, D-047): a new release of a set re-grades the stored attempts whose
marks depend on a corrected question, and the student's app is told the mark changed.

When: the importer stores a new release of a set (or makes another stored release current) and calls `regrade_set` in
the same transaction; an attempt that arrives later on an older release is re-graded at submit (`regrade_attempt`).
What: an attempt is re-graded onto the current release only if the releases are comparable (same question ids and
negative marking, corrected questions word for word the same, figure included, app/domain/corrections.py), a corrected
question is among the ones the attempt was graded on, and no question it answered reads differently. Its choices are
kept; the outcomes, counts, by-subject results, mark and percent are graded again by the same engine with the current
release's key, and the attempt moves to that release. A
correction row keeps the mark before and after. Anything else (nothing corrected, not comparable, a grading error) is
left as it was and only counted, so a bad release can never make an attempt worse silently.
"""

import uuid
from dataclasses import dataclass, field
from datetime import UTC, datetime
from typing import Annotated, Literal

import structlog
from fastapi import Depends
from sqlalchemy.exc import InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.domain.corrections import Comparison, compare_releases, questions_from_bundle
from app.domain.grading import GradingError, GradingRules, grade
from app.modules.attempts import repo as attempts_repo
from app.modules.attempts.models import Attempt
from app.modules.attempts.results import graded_questions, result_values
from app.modules.auth.service import CurrentLearner
from app.modules.content.models import QuestionSetRelease
from app.modules.corrections import repo
from app.modules.corrections.schemas import CorrectionList, CorrectionOut

log = structlog.get_logger()
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)

Regrade = Literal["regraded", "unchanged", "not_comparable", "failed"]


@dataclass
class RegradeReport:
    regraded: int = 0
    unchanged: int = 0
    not_comparable: int = 0
    failed: int = 0
    reasons: list[str] = field(default_factory=list)  # one line per release pair that can't be compared

    def add(self, outcome: Regrade) -> None:
        setattr(self, outcome, getattr(self, outcome) + 1)


class _Comparisons:
    """Release comparisons of one run, by (from, to) release id."""

    def __init__(self, session: AsyncSession) -> None:
        self._session = session
        self._seen: dict[tuple[uuid.UUID, uuid.UUID], Comparison] = {}

    async def get(self, from_id: uuid.UUID, to: QuestionSetRelease) -> Comparison:
        key = (from_id, to.id)
        if key not in self._seen:
            old = await repo.release(self._session, from_id)
            self._seen[key] = compare_releases(
                questions_from_bundle(old.bundle),
                questions_from_bundle(to.bundle),
                negative_marking=(old.negative_marking, to.negative_marking),
                mark_per_correct=(old.mark_per_correct, to.mark_per_correct),
            )
        return self._seen[key]


async def regrade_attempt(
    session: AsyncSession,
    attempt: Attempt,
    to: QuestionSetRelease,
    rules: GradingRules,
    comparisons: _Comparisons | None = None,
) -> Regrade:
    """Re-grade one stored attempt onto release `to` of its set, in the caller's transaction."""
    if attempt.release_id == to.id:
        return "unchanged"
    comparison = await (comparisons or _Comparisons(session)).get(attempt.release_id, to)
    if not comparison.comparable:
        return "not_comparable"
    rows = await repo.answers(session, attempt.attempt_id)
    graded_ids = {a.question_id for a in rows}  # every question the attempt was graded on (a mock: the whole paper)
    if not comparison.corrected & graded_ids:
        return "unchanged"
    if comparison.reworded & {a.question_id for a in rows if a.choice is not None}:
        return "not_comparable"  # review would show a letter against text the student never read
    questions = [q for q in await attempts_repo.questions(session, to.id) if q.id in graded_ids]
    choices = {a.question_id: a.choice for a in rows}
    try:
        graded = grade(graded_questions(questions), choices, to.negative_marking, rules, to.mark_per_correct)
    except GradingError as exc:
        log.error("regrade_failed", attempt_id=str(attempt.attempt_id), note_code=attempt.note_code,
                  release=to.release, error=type(exc).__name__)  # fmt: skip
        return "failed"
    old_mark, old_percent, from_id = attempt.mark, attempt.percent, attempt.release_id
    values = result_values(attempt.mode, graded)
    for name, value in values.items():
        setattr(attempt, name, value)
    attempt.release_id = to.id
    # Every outcome the new grading changed: a corrected question's, and one a later grading rule names differently
    # (an attempt stored before F078 kept `wrong`/`blank` for a bonus question without a key, now `bonus`), so the
    # rows always agree with the counts written above.
    corrected = comparison.corrected & graded_ids
    stored = {a.question_id: a.outcome for a in rows}
    await repo.set_outcomes(
        session, attempt.attempt_id, {qid: str(o) for qid, o in graded.outcomes.items() if stored.get(qid) != o}
    )
    await repo.add_correction(
        session,
        {
            "attempt_id": attempt.attempt_id,
            "from_release_id": from_id,
            "to_release_id": to.id,
            "old_mark": old_mark,
            "new_mark": attempt.mark,
            "old_percent": old_percent,
            "new_percent": attempt.percent,
            "corrected_question_ids": sorted(corrected),
        },
    )
    log.info("attempt_regraded", attempt_id=str(attempt.attempt_id), note_code=attempt.note_code, release=to.release)
    return "regraded"


async def regrade_new_attempt(session: AsyncSession, attempt_id: uuid.UUID, rules: GradingRules) -> bool:
    """A just-stored attempt on an older release (an offline phone) is re-graded onto the current one at once, in the
    caller's transaction. True when it was."""
    attempt = await attempts_repo.get_attempt(session, attempt_id)
    current = None if attempt is None else await repo.current_release(session, attempt.note_code)
    if attempt is None or current is None:
        return False
    return await regrade_attempt(session, attempt, current, rules) == "regraded"


async def regrade_set(session: AsyncSession, note_code: str, rules: GradingRules) -> RegradeReport:
    """Re-grade the set's attempts on other releases onto its current release, in the caller's transaction."""
    report = RegradeReport()
    current = await repo.current_release(session, note_code)
    if current is None:
        return report
    comparisons = _Comparisons(session)
    for attempt in await repo.attempts_on_other_releases(session, note_code, current.id):
        outcome = await regrade_attempt(session, attempt, current, rules, comparisons)
        report.add(outcome)
        if outcome == "not_comparable":
            # The releases themselves, or (comparable releases) a question this attempt answered reads differently.
            reason = (await comparisons.get(attempt.release_id, current)).reason or "an answered question was reworded"
            line = f"{await attempts_repo.release_name(session, attempt.release_id)} → {current.release}: {reason}"
            if line not in report.reasons:
                report.reasons.append(line)
    await session.flush()
    return report


class CorrectionNotFoundError(AppError):
    status_code = 404
    code = "correction_not_found"


def _text(value: object) -> str | None:
    return None if value is None else format(value, "f")


class CorrectionService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    async def unseen(self, learner: CurrentLearner, course_id: str | None) -> CorrectionList:
        try:
            rows = await repo.unseen(self._session, learner.uid, course_id, limit=100)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        return CorrectionList(
            items=[
                CorrectionOut(
                    correction_id=c.id,
                    attempt_id=a.attempt_id,
                    note_code=a.note_code,
                    course_id=course,
                    mode=a.mode,  # CHECK mode_known; pydantic validates
                    from_release=old,
                    to_release=new,
                    old_mark=_text(c.old_mark),
                    new_mark=_text(c.new_mark),
                    old_percent=_text(c.old_percent),
                    new_percent=_text(c.new_percent),
                    corrected_question_ids=list(c.corrected_question_ids),
                    created_at=c.created_at,
                )
                for c, a, course, old, new in rows
            ]
        )

    async def mark_seen(self, learner: CurrentLearner, correction_id: uuid.UUID) -> None:
        try:
            found = await repo.mark_seen(self._session, learner.uid, correction_id, datetime.now(UTC))
            if found:
                await self._session.commit()
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        if not found:
            raise CorrectionNotFoundError(f"No correction {correction_id}.")


def get_correction_service(session: SessionDep) -> CorrectionService:
    return CorrectionService(session)


CorrectionServiceDep = Annotated[CorrectionService, Depends(get_correction_service)]
