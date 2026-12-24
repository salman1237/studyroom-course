"""F060: DELETE /api/v1/me deletes the signed-in learner's course data (FR-9.3): their attempts, with every answer and
correction of them, and their learner row. Another learner's data stays. 204, also when there is nothing to delete.

Attempts go in through the real POST /api/v1/attempts on the imported DU_B paper."""

# ruff: noqa: F401, F811  -- the attempts tests' fixtures (c365, catalog, imported, logs) are imported and used by name

import io
import uuid
from collections.abc import AsyncIterator
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import func, select
from sqlalchemy.dialects import postgresql
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.main import create_app
from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.content.models import QuestionSetRelease
from app.modules.corrections.models import AttemptCorrection
from app.modules.learners.models import Learner
from app.modules.privacy import repo
from tests.modules.attempts.test_attempts import (
    AUTH,
    C365,
    ME,
    OTHER,
    OTHER_UID,
    UID,
    c365,
    catalog,
    imported,
    logs,
    post,
)

ME_PATH = "/api/v1/me"


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    application = create_app(Settings(_env_file=None, app_env="ci", c365_api_base=C365, c365_me_cache_seconds=60))

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    return application


@pytest.fixture
async def http(app: FastAPI) -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://course.test") as client:
        yield client
    await app.state.c365_client.aclose()


async def rows(session: AsyncSession, model: type[object], uid: str) -> int:
    session.expunge_all()
    if model is Learner:
        stmt = select(func.count()).select_from(Learner).where(Learner.uid == uid)
    elif model is Attempt:
        stmt = select(func.count()).select_from(Attempt).where(Attempt.uid == uid)
    elif model is AttemptAnswer:
        stmt = select(func.count()).select_from(AttemptAnswer).join(Attempt).where(Attempt.uid == uid)
    else:
        stmt = select(func.count()).select_from(AttemptCorrection).join(Attempt).where(Attempt.uid == uid)
    return int(await session.scalar(stmt) or 0)


async def correct(session: AsyncSession, attempt_id: uuid.UUID) -> None:
    """A correction row for [attempt_id] (two different releases: the FK is all the row needs here)."""
    releases = list((await session.scalars(select(QuestionSetRelease.id).limit(2))).all())
    session.add(
        AttemptCorrection(
            attempt_id=attempt_id, from_release_id=releases[0], to_release_id=releases[1], corrected_question_ids=[]
        )
    )
    await session.commit()


async def test_deletes_my_attempts_answers_corrections_and_learner_row_only(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    mine = [uuid.UUID(int=1), uuid.UUID(int=2)]
    for attempt_id in mine:
        assert (await post(http, attempt_id=str(attempt_id))).status_code in (200, 201)
    assert (await post(http, OTHER, attempt_id=str(uuid.UUID(int=3)))).status_code in (200, 201)
    await correct(db_session, mine[0])
    await correct(db_session, uuid.UUID(int=3))
    assert await rows(db_session, Attempt, UID) == 2
    assert await rows(db_session, AttemptAnswer, UID) > 0
    assert await rows(db_session, AttemptCorrection, UID) == 1

    response = await http.delete(ME_PATH, headers=AUTH)

    assert response.status_code == 204
    assert response.content == b""
    for model in (Attempt, AttemptAnswer, AttemptCorrection, Learner):
        assert await rows(db_session, model, UID) == 0, model
    # Another learner's data stays.
    assert await rows(db_session, Attempt, OTHER_UID) == 1
    assert await rows(db_session, AttemptAnswer, OTHER_UID) > 0
    assert await rows(db_session, AttemptCorrection, OTHER_UID) == 1
    assert await rows(db_session, Learner, OTHER_UID) == 1


async def test_nothing_to_delete_is_204_again(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    assert (await http.delete(ME_PATH, headers=AUTH)).status_code == 204
    assert (await http.delete(ME_PATH, headers=AUTH)).status_code == 204
    assert await rows(db_session, Learner, UID) == 0


async def test_after_deleting_the_same_token_can_submit_again(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    """The identity stays cached for this token, so the attempt itself must bring the learner row back."""
    assert (await post(http, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)
    assert (await http.delete(ME_PATH, headers=AUTH)).status_code == 204
    response = await post(http, attempt_id=str(uuid.UUID(int=2)))
    assert response.status_code in (200, 201), response.text
    assert await rows(db_session, Attempt, UID) == 1
    assert await rows(db_session, Learner, UID) == 1


async def test_without_a_token_is_401_and_deletes_nothing(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    assert (await post(http, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)
    response = await http.delete(ME_PATH)
    assert response.status_code == 401
    assert response.json()["error"]["code"] == "auth_required"
    assert await rows(db_session, Attempt, UID) == 1


async def test_a_token_campus365_rejects_is_401(http: httpx.AsyncClient) -> None:
    with respx.mock(base_url=C365) as router:
        router.get(ME).mock(return_value=httpx.Response(401, json={"detail": "bad token"}))
        response = await http.delete(ME_PATH, headers={"Authorization": "Bearer rejected-token"})
    assert response.status_code == 401
    assert response.json()["error"]["code"] == "token_invalid"


async def test_campus365_timing_out_is_503(http: httpx.AsyncClient) -> None:
    with respx.mock(base_url=C365) as router:
        router.get(ME).mock(side_effect=httpx.ReadTimeout("slow"))
        response = await http.delete(ME_PATH, headers={"Authorization": "Bearer slow-token"})
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "identity_unavailable"


async def test_logs_hold_no_uid_username_or_token(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None, logs: io.StringIO
) -> None:
    assert (await post(http, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)
    assert (await http.delete(ME_PATH, headers=AUTH)).status_code == 204
    text = logs.getvalue()
    assert "course_data_deleted" in text
    for secret in (UID, "test_student", "test-token"):
        assert secret not in text


async def test_a_database_outage_is_503_and_deletes_nothing(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None,
    monkeypatch: pytest.MonkeyPatch,
) -> None:  # fmt: skip
    assert (await post(http, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)

    async def down(session: AsyncSession, uid: str) -> None:
        raise OperationalError("DELETE", {}, Exception("connection refused"))

    monkeypatch.setattr("app.modules.privacy.repo.delete_learner", down)
    response = await http.delete(ME_PATH, headers=AUTH)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "db_unavailable"
    assert await rows(db_session, Attempt, UID) == 1, "rolled back: the attempts deleted first came back"


async def test_the_learner_row_is_locked_before_anything_is_deleted(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, monkeypatch: pytest.MonkeyPatch
) -> None:
    """An attempt stored at the same moment takes a share lock on the learner row (its foreign key): locking the row
    first makes it wait for the delete instead of landing between the deletes."""
    assert (await post(http, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)
    calls: list[str] = []
    statements: list[str] = []
    real_lock, real_attempts = repo.lock_learner, repo.delete_attempts

    async def lock(session: AsyncSession, uid: str) -> None:
        calls.append("lock")
        real_execute = session.execute

        async def spy(stmt: Any, *args: Any, **kwargs: Any) -> Any:
            dialect = postgresql.dialect()  # type: ignore[no-untyped-call]
            statements.append(str(stmt.compile(dialect=dialect)))
            return await real_execute(stmt, *args, **kwargs)

        monkeypatch.setattr(session, "execute", spy)
        try:
            await real_lock(session, uid)
        finally:
            monkeypatch.setattr(session, "execute", real_execute)

    async def attempts(session: AsyncSession, uid: str) -> int:
        calls.append("delete_attempts")
        return await real_attempts(session, uid)

    monkeypatch.setattr("app.modules.privacy.repo.lock_learner", lock)
    monkeypatch.setattr("app.modules.privacy.repo.delete_attempts", attempts)
    assert (await http.delete(ME_PATH, headers=AUTH)).status_code == 204
    assert calls == ["lock", "delete_attempts"]
    assert len(statements) == 1 and statements[0].rstrip().endswith("FOR UPDATE"), statements


async def test_a_row_written_by_a_racing_request_is_503_retryable_and_deletes_nothing(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None,
    monkeypatch: pytest.MonkeyPatch, logs: io.StringIO,
) -> None:  # fmt: skip
    assert (await post(http, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)

    async def raced(session: AsyncSession, uid: str) -> None:
        raise IntegrityError("DELETE FROM learner WHERE uid = :uid", {"uid": uid}, Exception("fk violation"))

    monkeypatch.setattr("app.modules.privacy.repo.delete_learner", raced)
    response = await http.delete(ME_PATH, headers=AUTH)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "db_unavailable"
    assert await rows(db_session, Attempt, UID) == 1, "rolled back: nothing was deleted"
    text = logs.getvalue()
    assert "course_data_delete_failed" in text
    assert UID not in text and "test-token" not in text, "the error is logged by its type only"
    assert "IntegrityError" in text


async def test_a_rollback_that_fails_too_is_still_503(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None,
    monkeypatch: pytest.MonkeyPatch,
) -> None:  # fmt: skip
    assert (await post(http, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)

    async def down(session: AsyncSession, uid: str) -> None:
        async def dead() -> None:
            raise OperationalError("ROLLBACK", {}, Exception("connection lost"))

        monkeypatch.setattr(session, "rollback", dead)
        raise OperationalError("DELETE", {}, Exception("connection lost"))

    monkeypatch.setattr("app.modules.privacy.repo.delete_learner", down)
    response = await http.delete(ME_PATH, headers=AUTH)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "db_unavailable"
