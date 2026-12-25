"""Ranked mocks (FR-4.8, F050, Q-23, D-060). A ranked-only paper (content/ranked/ranked_sets.json) is taken once per
learner: started on the server (its clock times it), served without answers, graded only on the server, and its
answers and explanations released in the submit's answer. A submit that arrives late (an offline phone) is graded; it is
ranked (`on_time`) only if it was handed in by the end (a minute's slack) and received within the grace window. A paper
and its language twin are one ranked mock (D-060). The hand-in time is the phone's (Q-41): within the grace window,
`on_time` trusts it.
"""

import uuid
from datetime import UTC, datetime, timedelta
from typing import Annotated

import structlog
from fastapi import Depends, Request
from sqlalchemy.exc import InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError, DatabaseUnavailableError
from app.domain.ranked import RankedSets, withhold_answers
from app.modules.attempts import repo as attempts_repo
from app.modules.attempts.schemas import LONGEST, AttemptIn
from app.modules.attempts.service import AttemptInvalidError, AttemptService, get_attempt_service
from app.modules.auth.service import CurrentLearner
from app.modules.courses import repo as courses_repo
from app.modules.ranked import repo
from app.modules.ranked.models import RankedAttempt
from app.modules.ranked.policy import ranked_family
from app.modules.ranked.schemas import RankedResult, RankedStart, RankedSubmitIn

log = structlog.get_logger()
_DB_DOWN = (OperationalError, InterfaceError, OSError, TimeoutError)
SLACK = timedelta(minutes=1)  # the phone hands in at the end; its message can take a moment


class RankedSetNotFoundError(AppError):
    status_code = 404
    code = "ranked_set_not_found"


class RankedAttemptNotFoundError(AppError):
    status_code = 404
    code = "ranked_attempt_not_found"


class RankedAlreadyTakenError(AppError):
    status_code = 409
    code = "ranked_already_taken"


def _utc(value: datetime) -> datetime:
    return value.astimezone(UTC)


class RankedService:
    def __init__(self, session: AsyncSession, ranked: RankedSets, attempts: AttemptService) -> None:
        self._session = session
        self._ranked = ranked
        self._attempts = attempts

    async def start(self, learner: CurrentLearner, note_code: str) -> tuple[RankedStart, bool]:
        """My ranked attempt of [note_code] and whether it is new. Started before and not handed in: the same one
        (same id and times: the timer doesn't restart). Handed in, or started in the other language (a paper and its
        twin are one ranked mock, D-060): 409 `ranked_already_taken`."""
        try:
            family = await ranked_family(self._session, self._ranked, note_code)
            current = await courses_repo.current_bundle(self._session, note_code) if family else None
            if current is None:
                raise RankedSetNotFoundError(f"{note_code} is not a ranked paper.")
            await attempts_repo.ensure_learner(self._session, learner.uid, learner.username)
            await repo.lock_learner(self._session, learner.uid)  # two starts of one learner run one by one
            rows = await repo.for_family(self._session, learner.uid, family)
            taken = next((r for r in rows if r.submitted_at is not None or r.note_code != note_code), None)
            if taken is not None:
                raise RankedAlreadyTakenError(
                    f"You have already taken or started the ranked mock of {note_code}.",
                    {"attempt_id": str(taken.attempt_id), "note_code": taken.note_code},
                )
            row = next(iter(rows), None)
            new = False
            if row is None:
                release = await attempts_repo.get_release(self._session, note_code, current.release)
                if release is None:  # current_bundle found it a moment ago
                    raise RankedSetNotFoundError(f"{note_code} is not a ranked paper.")
                now = datetime.now(UTC)
                ends = now + timedelta(minutes=release.duration_min)
                new = await repo.insert_new(self._session, {
                    "attempt_id": uuid.uuid4(), "uid": learner.uid, "note_code": note_code,
                    "release_id": release.id, "started_at": now, "ends_at": ends,
                    "upload_by": ends + self._ranked.grace,
                })  # fmt: skip
                row = await repo.for_learner(self._session, learner.uid, note_code)
                if row is None:  # inserted or found, in this transaction
                    raise DatabaseUnavailableError("The ranked mock could not be started; try again shortly.")
            release_name = await attempts_repo.release_name(self._session, row.release_id)
            found = await courses_repo.release_bundle(self._session, note_code, release_name)
            if found is None:  # the set was hidden after this attempt started
                raise RankedSetNotFoundError(f"{note_code} is not available.")
            await self._session.commit()
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        log.info("ranked_started", note_code=note_code, new=new)
        return RankedStart(
            attempt_id=row.attempt_id, note_code=note_code, release=release_name, started_at=_utc(row.started_at),
            ends_at=_utc(row.ends_at), upload_by=_utc(row.upload_by), server_time=datetime.now(UTC),
            bundle=withhold_answers(found.bundle),
        ), new  # fmt: skip

    async def submit(self, learner: CurrentLearner, note_code: str, body: RankedSubmitIn) -> RankedResult:
        """Grades and stores my ranked attempt (idempotent: the same answers again return the stored result) and
        releases the paper's answers. 404 `ranked_attempt_not_found` for an id that isn't my ranked attempt of
        [note_code]."""
        try:
            row = await repo.get(self._session, body.attempt_id)
            if row is None or row.uid != learner.uid or row.note_code != note_code:
                raise RankedAttemptNotFoundError(f"No ranked attempt {body.attempt_id} of {note_code}.")
            release_name = await attempts_repo.release_name(self._session, row.release_id)
            stored = await attempts_repo.get_attempt(self._session, body.attempt_id)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        if body.release != release_name:
            raise AttemptInvalidError(f"This ranked attempt runs on release {release_name}, not {body.release}.")
        # The hand-in as first received: never after its receipt, so the claimed time can't run past it; a retry
        # (stored already) is the stored one, so the same answers are the same attempt whenever they arrive.
        received = stored.created_at if stored is not None else datetime.now(UTC)
        handed_in = stored.submitted_at if stored is not None else self._handed_in(row, body, received)
        result = await self._attempts.submit(
            learner, self._payload(row, note_code, release_name, body, handed_in), ranked=True
        )
        attempt_id = body.attempt_id
        try:  # the attempt service committed: everything loaded before is read again
            row = await repo.get(self._session, attempt_id)
            stored = await attempts_repo.get_attempt(self._session, attempt_id)
            if row is None or stored is None:  # deleted meanwhile (DELETE /me): the retry says 404
                raise DatabaseUnavailableError("The ranked attempt could not be read back; try again shortly.")
            if row.submitted_at is None:
                on_time = stored.submitted_at <= row.ends_at + SLACK and stored.created_at <= row.upload_by
                await repo.mark_submitted(self._session, attempt_id, stored.created_at, on_time)
                await self._session.commit()
            row = await repo.get(self._session, attempt_id)
            # The paper it was graded on (a correction imported meanwhile moves it to the new release, F052), released
            # even if the set has been hidden since: its result and review still open (Q-25).
            full = await courses_repo.stored_release_bundle(self._session, note_code, result.release)
        except _DB_DOWN:
            raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None
        if row is None or row.on_time is None or full is None:
            raise DatabaseUnavailableError("The ranked attempt could not be read back; try again shortly.")
        log.info("ranked_submitted", note_code=note_code, on_time=row.on_time)
        return RankedResult(**result.model_dump(), on_time=row.on_time, bundle=full.bundle)

    @staticmethod
    def _handed_in(row: RankedAttempt, body: RankedSubmitIn, received: datetime) -> datetime:
        """The claimed hand-in, kept between the server's start and the earliest of its receipt, the upload limit and
        the longest attempt."""
        latest = min(received, row.upload_by, row.started_at + LONGEST)
        return min(max(body.submitted_at, row.started_at), latest)

    @staticmethod
    def _payload(
        row: RankedAttempt, note_code: str, release: str, body: RankedSubmitIn, handed_in: datetime
    ) -> AttemptIn:
        """The attempt as stored: the server's start and the hand-in as first received."""
        return AttemptIn(
            attempt_id=row.attempt_id, note_code=note_code, release=release, mode="ranked",
            started_at=row.started_at, submitted_at=handed_in, answers=body.answers, flags=body.flags,
        )  # fmt: skip


def get_ranked_service(request: Request, session: SessionDep) -> RankedService:
    return RankedService(session, request.app.state.ranked_sets, get_attempt_service(request, session))


RankedServiceDep = Annotated[RankedService, Depends(get_ranked_service)]
