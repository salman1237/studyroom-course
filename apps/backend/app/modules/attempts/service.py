"""Submit and read attempts (FR-5, API_Design §3, Exam_Engine_Spec §2-§3). course-service grades; it is the source of
truth (Architecture §4). D-026.

Submit is idempotent by `attempt_id` (Rule D6): the payload is hashed canonically; the same id with the same hash
returns the stored result (never re-graded), a different payload or another learner's id is 409 `attempt_conflict`.
Grading reads the release's stored question rows and its `numeric(4,2)` negative marking, never the bundle's float
(D-025). Any stored release of the set is accepted (an attempt on an older release is graded against that release).
"""

import contextlib
import hashlib
import json
import uuid
from datetime import UTC, timedelta
from decimal import Decimal
from typing import Annotated, Any, NoReturn

import structlog
from fastapi import Depends, Request
from sqlalchemy.exc import InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.domain.grading import GradeResult, GradingError, GradingRules, grade
from app.domain.ranked import RankedSets
from app.modules.attempts import repo
from app.modules.attempts.models import SCORED_MODES, Attempt
from app.modules.attempts.results import graded_questions, result_values
from app.modules.attempts.schemas import (
    AnswerOut,
    AttemptDetail,
    AttemptIn,
    AttemptPage,
    AttemptResult,
    CountsOut,
    SubjectOut,
)
from app.modules.auth.service import CurrentLearner
from app.modules.content.models import Question, QuestionSetRelease
from app.modules.corrections import repo as corrections_repo
from app.modules.corrections.service import regrade_new_attempt
from app.modules.ranked.policy import ranked_family
from app.modules.xp.repo import points_of
from app.modules.xp.service import award_attempt

log = structlog.get_logger()
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)  # retryable; constraint errors are bugs (500)


class AttemptConflictError(AppError):
    status_code = 409
    code = "attempt_conflict"


class AttemptNotFoundError(AppError):
    status_code = 404
    code = "attempt_not_found"


class SetNotFoundError(AppError):
    status_code = 404
    code = "set_not_found"


class ReleaseNotFoundError(AppError):
    status_code = 404
    code = "release_not_found"


class AttemptInvalidError(AppError):
    status_code = 422
    code = "validation_error"


class RankedOnlyError(AppError):
    """A ranked-only paper (F050) is never practised or taken as a normal mock: its answers stay on the server."""

    status_code = 409
    code = "ranked_only"


class GradingFailedError(AppError):
    """The stored paper or the rules cannot grade valid input: a server problem, never the client's (so the app's
    queue keeps the attempt and retries instead of dropping it as invalid)."""

    status_code = 500
    code = "internal_error"


def _decimal_text(value: str | None, places: int) -> str | None:
    if value is None:
        return None
    quantized = Decimal(value).quantize(Decimal(1).scaleb(-places))
    return format(quantized if quantized else abs(quantized), "f")  # "-0.00" = "0"


def payload_hash(payload: AttemptIn) -> str:
    """sha256 of a canonical form: times in UTC, answers by id, flags sorted, a mock's null answers dropped (missing
    and null both mean blank there), client decimals at fixed places ("61.7" = "61.70"). Equal meaning, equal hash."""
    answers = payload.answers
    if payload.mode in SCORED_MODES:
        answers = {qid: choice for qid, choice in answers.items() if choice is not None}
    client = payload.client_result
    canonical = {
        "attempt_id": str(payload.attempt_id),
        "note_code": payload.note_code,
        "release": payload.release,
        "mode": payload.mode,
        "started_at": payload.started_at.astimezone(UTC).isoformat(),
        "submitted_at": payload.submitted_at.astimezone(UTC).isoformat(),
        "answers": dict(sorted(answers.items())),
        "flags": sorted(payload.flags),
        "client_result": None
        if client is None
        else {"mark": _decimal_text(client.mark, 2), "percent": _decimal_text(client.percent, 1)},
    }
    text = json.dumps(canonical, sort_keys=True, separators=(",", ":"), ensure_ascii=True)
    return "sha256:" + hashlib.sha256(text.encode("ascii")).hexdigest()


def time_taken_seconds(payload: AttemptIn, duration_min: int) -> int:
    """Mock: min(submitted_at, end_at) - started_at, end_at = started_at + duration (§3). Practice/drill: untimed."""
    end = payload.submitted_at
    if payload.mode in SCORED_MODES:
        end = min(end, payload.started_at + timedelta(minutes=duration_min))
    return int((end - payload.started_at).total_seconds())


def _text(value: Decimal | None) -> str | None:
    return None if value is None else format(value, "f")


def _matches(attempt: Attempt, corrected: bool) -> bool | None:
    # After a correction the app's mark was for the old key: comparing it with the re-graded mark says nothing.
    if corrected or attempt.client_mark is None or attempt.mark is None:
        return None
    same_percent = attempt.client_percent is None or attempt.client_percent == attempt.percent
    return attempt.client_mark == attempt.mark and same_percent


def _result(attempt: Attempt, release: str, subject_order: list[str], corrected: bool = False) -> AttemptResult:
    rank = {name: i for i, name in enumerate(subject_order)}
    subjects = sorted(attempt.by_subject.items(), key=lambda item: (rank.get(item[0], len(rank)), item[0]))
    return AttemptResult(
        attempt_id=attempt.attempt_id,
        note_code=attempt.note_code,
        release=release,
        mode=attempt.mode,  # CHECK mode_known; pydantic validates
        started_at=attempt.started_at,
        submitted_at=attempt.submitted_at,
        time_taken_seconds=attempt.time_taken_seconds,
        mark=_text(attempt.mark),
        percent=_text(attempt.percent),
        scored_total=attempt.scored_total,
        full_marks=_text(attempt.full_marks),
        counts=CountsOut.model_validate(attempt.counts),
        by_subject={k: SubjectOut.model_validate(v) for k, v in subjects},  # paper order
        grade_matches_client=_matches(attempt, corrected),
    )


def _graded_set(payload: AttemptIn, rows: list[Question]) -> list[Question]:
    """The questions this attempt is graded over. Mock: the whole paper (a missing answer is blank). Practice/drill:
    the questions shown, i.e. the ones in `answers` (accuracy only). Unknown ids are refused, never dropped."""
    known = {q.id for q in rows}
    unknown = sorted((set(payload.answers) | set(payload.flags)) - known)
    if unknown:
        raise AttemptInvalidError(
            f"{len(unknown)} question id(s) are not in {payload.note_code} {payload.release}.",
            {"unknown_question_ids": unknown[:20]},
        )
    no_e = sorted(qid for q in rows if q.option_count == 4 and (qid := q.id) in payload.answers
                  and payload.answers[qid] == "E")  # fmt: skip
    if no_e:  # F105: E is a choice only on a five-option question
        raise AttemptInvalidError(
            f"{len(no_e)} answer(s) pick E on a question with options A-D only.", {"question_ids": no_e[:20]}
        )
    if payload.mode in SCORED_MODES:
        return rows
    shown = [q for q in rows if q.id in payload.answers]
    if not shown:
        raise AttemptInvalidError("A practice or drill attempt needs at least one question in answers.")
    outside = sorted(set(payload.flags) - set(payload.answers))
    if outside:
        raise AttemptInvalidError("Flagged questions must be among the answered ones.", {"question_ids": outside[:20]})
    return shown


def _rows(
    payload: AttemptIn, release: QuestionSetRelease, graded: GradeResult, uid: str, digest: str
) -> dict[str, Any]:
    mock = payload.mode in SCORED_MODES
    client = payload.client_result
    return {
        "attempt_id": payload.attempt_id,
        "uid": uid,
        "note_code": payload.note_code,
        "release_id": release.id,
        "mode": payload.mode,
        "started_at": payload.started_at.astimezone(UTC),  # UTC like every read-back (API_Design §1)
        "submitted_at": payload.submitted_at.astimezone(UTC),
        "time_taken_seconds": time_taken_seconds(payload, release.duration_min),
        **result_values(payload.mode, graded),
        "payload_hash": digest,
        "client_mark": Decimal(client.mark) if mock and client is not None else None,
        "client_percent": Decimal(client.percent) if mock and client is not None and client.percent else None,
    }


class AttemptService:
    def __init__(self, session: AsyncSession, rules: GradingRules, ranked: RankedSets) -> None:
        self._session = session
        self._rules = rules
        self._ranked = ranked

    async def submit(self, learner: CurrentLearner, payload: AttemptIn, *, ranked: bool = False) -> AttemptResult:
        """[ranked]: called by the ranked service (F050) with mode `ranked` and the server's start time; the public
        route refuses mode `ranked` (422) and any attempt on a ranked-only paper (409 `ranked_only`)."""
        if not ranked and payload.mode == "ranked":
            raise AttemptInvalidError("A ranked mock is started and submitted through /api/v1/ranked.")
        digest = payload_hash(payload)
        try:
            if not ranked and await ranked_family(self._session, self._ranked, payload.note_code):
                raise RankedOnlyError(f"{payload.note_code} is for ranked mocks only.")  # it or its twin is ranked
            existing = await repo.get_attempt(self._session, payload.attempt_id)
            if existing is not None:
                return await self._replay(existing, learner, digest)
            release = await self._release(payload)
            rows = _graded_set(payload, await repo.questions(self._session, release.id))
            try:
                graded = grade(
                    graded_questions(rows),
                    payload.answers,
                    release.negative_marking,
                    self._rules,
                    release.mark_per_correct,
                )
            except GradingError as exc:  # ids and choices are checked before: only stored data or rules get here
                log.error("grading_failed", attempt_id=str(payload.attempt_id), note_code=payload.note_code,
                          release=release.release, error=type(exc).__name__)  # fmt: skip
                raise GradingFailedError(
                    "This attempt could not be graded; it was not stored. Try again later."
                ) from None
            values = _rows(payload, release, graded, learner.uid, digest)
            flagged = set(payload.flags)
            answers = [
                {"attempt_id": payload.attempt_id, "question_id": q.id, "choice": payload.answers.get(q.id),
                 "outcome": graded.outcomes[q.id], "flagged": q.id in flagged}
                for q in rows
            ]  # fmt: skip
            await repo.ensure_learner(self._session, learner.uid, learner.username)
            if not await repo.insert_attempt(self._session, values, answers):
                # a concurrent submit with this attempt_id committed first: answer as a replay of it
                await self._session.rollback()
                stored = await repo.get_attempt(self._session, payload.attempt_id)
                if stored is None:
                    raise DatabaseUnavailableError("The attempt could not be stored; try again shortly.")
                return await self._replay(stored, learner, digest)
            # On an older release (a phone that was offline when a correction came): re-graded at once (F052).
            regraded = await regrade_new_attempt(self._session, payload.attempt_id, self._rules)
            xp = await award_attempt(self._session, payload.attempt_id)  # with the marks as they stand now
            await self._session.commit()
            if regraded:
                stored = await repo.get_attempt(self._session, payload.attempt_id)
                if stored is None:  # just committed; only a DB failure gets here
                    raise DatabaseUnavailableError("The attempt could not be read back; try again shortly.")
                out = await self._stored(stored)
            else:
                order = (await repo.subject_orders(self._session, {release.id})).get(release.id, [])
                out = _result(Attempt(**values), release.release, order)  # what was committed; no read-back to fail
            out.xp = xp
        except _DB_DOWN as exc:
            await self._db_down(exc)
        log.info("attempt_stored", attempt_id=str(payload.attempt_id), mode=payload.mode, note_code=payload.note_code)
        if out.grade_matches_client is False:  # the server wins; the app shows its value (Exam_Engine_Spec §5)
            log.warning("grade_mismatch", attempt_id=str(payload.attempt_id), note_code=payload.note_code,
                        release=release.release)  # fmt: skip
        return out

    async def _db_down(self, exc: BaseException) -> NoReturn:
        with contextlib.suppress(*_DB_DOWN):
            await self._session.rollback()
        log.warning("attempt_db_unavailable", error=type(exc).__name__)
        raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None

    async def _stored(self, attempt: Attempt) -> AttemptResult:
        release = await repo.release_name(self._session, attempt.release_id)
        order = (await repo.subject_orders(self._session, {attempt.release_id})).get(attempt.release_id, [])
        corrected = bool(await corrections_repo.corrected_attempt_ids(self._session, {attempt.attempt_id}))
        return _result(attempt, release, order, corrected)

    async def _replay(self, existing: Attempt, learner: CurrentLearner, digest: str) -> AttemptResult:
        if existing.uid != learner.uid or existing.payload_hash != digest:
            # another learner's id is answered the same way: no hint that it exists
            raise AttemptConflictError("This attempt_id was already used for a different attempt.")
        log.info("attempt_replayed", attempt_id=str(existing.attempt_id))
        out = await self._stored(existing)
        out.xp = await points_of(self._session, learner.uid, existing.attempt_id)
        return out

    async def _release(self, payload: AttemptIn) -> QuestionSetRelease:
        release = await repo.get_release(self._session, payload.note_code, payload.release)
        if release is not None:
            return release
        if not await repo.set_exists(self._session, payload.note_code):
            raise SetNotFoundError(f"No question set {payload.note_code}.")
        raise ReleaseNotFoundError(f"Question set {payload.note_code} has no release {payload.release}.")

    async def get(self, learner: CurrentLearner, attempt_id: uuid.UUID) -> AttemptDetail:
        try:
            attempt = await repo.get_attempt(self._session, attempt_id)
            if attempt is None or attempt.uid != learner.uid:  # someone else's attempt is "not found"
                raise AttemptNotFoundError(f"No attempt {attempt_id}.")
            result = await self._stored(attempt)
            result.xp = await points_of(self._session, learner.uid, attempt_id)
            rows = await repo.answers_with_num(self._session, attempt)
        except _DB_DOWN as exc:
            await self._db_down(exc)
        answers = [
            AnswerOut(question_id=a.question_id, num=num, choice=a.choice, outcome=a.outcome, flagged=a.flagged)
            for a, num in rows
        ]
        return AttemptDetail(**result.model_dump(), answers=answers)

    async def list(
        self, learner: CurrentLearner, *, course_id: str | None, note_code: str | None, page: int, per_page: int
    ) -> AttemptPage:
        try:
            rows, total = await repo.list_attempts(
                self._session, learner.uid, course_id=course_id, note_code=note_code,
                offset=(page - 1) * per_page, limit=per_page,
            )  # fmt: skip
            orders = await repo.subject_orders(self._session, {a.release_id for a, _, _ in rows})
            corrected = await corrections_repo.corrected_attempt_ids(self._session, {a.attempt_id for a, _, _ in rows})
        except _DB_DOWN as exc:
            await self._db_down(exc)
        items = []
        for a, release, course in rows:
            item = _result(a, release, orders.get(a.release_id, []), a.attempt_id in corrected)
            item.course_id = course
            items.append(item)
        return AttemptPage(items=items, page=page, per_page=per_page, total=total)


def get_attempt_service(request: Request, session: SessionDep) -> AttemptService:
    return AttemptService(session, request.app.state.grading_rules, request.app.state.ranked_sets)


AttemptServiceDep = Annotated[AttemptService, Depends(get_attempt_service)]
