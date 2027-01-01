"""F118: asking for an account to be deleted. POST /api/v1/me/account-deletion (the app), POST /api/v1/account-deletion
(the public page, with a Campus365 sign-in), and the console's GET /admin/account-deletions and .../close.

Campus365 is mocked; attempts go in through the real POST /api/v1/attempts."""

# ruff: noqa: F401, F811  -- the attempts tests' fixtures (catalog, imported, logs) are imported and used by name

import asyncio
import io
import json
import uuid
from collections.abc import AsyncIterator, Iterator
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import func, select, update
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.main import create_app
from app.modules.attempts.models import Attempt
from app.modules.auth.service import uid_hash
from app.modules.learners.models import AccountDeletionRequest, Learner, LearnerDeletion
from app.modules.privacy import repo
from app.modules.privacy.service import RefusedSignIns
from tests.modules.attempts.test_attempts import catalog, imported, logs, post

C365 = "https://c365.test"
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_Student"}
OTHER = {"uid": "00000000-0000-4000-8000-000000000002", "username": "other_student"}
ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_admin"}
TOKENS = {"student-token": STUDENT, "other-token": OTHER, "admin-token": ADMIN}
AS_STUDENT = {"Authorization": "Bearer student-token"}
AS_OTHER = {"Authorization": "Bearer other-token"}
AS_ADMIN = {"Authorization": "Bearer admin-token"}
UID = STUDENT["uid"]
EMAIL = "test@example.com"
PASSWORD = "test-password"
FORM = {"email": EMAIL, "password": PASSWORD}
IN_APP = "/api/v1/me/account-deletion"
ON_PAGE = "/api/v1/account-deletion"
CONSOLE = "/api/v1/admin/account-deletions"


def who(request: httpx.Request) -> httpx.Response:
    person = TOKENS.get(request.headers.get("authorization", "").removeprefix("Bearer "))
    return httpx.Response(200, json=person) if person else httpx.Response(401, json={})


def sign_in(request: httpx.Request) -> httpx.Response:
    right = json.loads(request.content) == {"email": EMAIL, "password": PASSWORD}
    return httpx.Response(200, json={"access_token": "student-token"}) if right else httpx.Response(401, json={})


@pytest.fixture
def c365() -> Iterator[respx.MockRouter]:
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        router.get("/api/v1/auth/me", name="me").mock(side_effect=who)
        router.post("/api/v1/auth/login", name="login").mock(side_effect=sign_in)
        router.post("/api/v1/auth/logout", name="logout").mock(return_value=httpx.Response(200, json={}))
        yield router


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    application = create_app(
        Settings(_env_file=None, app_env="ci", c365_api_base=C365, c365_me_cache_seconds=60, admin_uids=ADMIN["uid"])
    )

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    return application


@pytest.fixture
async def http(app: FastAPI) -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://course.test") as client:
        yield client
    await app.state.c365_client.aclose()


async def count(session: AsyncSession, model: Any, uid: str) -> int:
    session.expunge_all()
    return int(await session.scalar(select(func.count()).select_from(model).where(model.uid == uid)) or 0)


async def requests(session: AsyncSession) -> list[AccountDeletionRequest]:
    session.expunge_all()
    return list(await session.scalars(select(AccountDeletionRequest)))


async def one_open(http: httpx.AsyncClient) -> dict[str, Any]:
    page = (await http.get(CONSOLE, headers=AS_ADMIN)).json()
    assert page["total"] == 1
    item: dict[str, Any] = page["items"][0]
    return item


async def test_in_the_app_my_course_data_goes_now_and_staff_get_the_request(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    for i in (1, 2):
        assert (await post(http, AS_STUDENT, attempt_id=str(uuid.UUID(int=i)))).status_code in (200, 201)
    assert (await post(http, AS_OTHER, attempt_id=str(uuid.UUID(int=3)))).status_code in (200, 201)

    response = await http.post(IN_APP, headers=AS_STUDENT)

    assert response.status_code == 202
    assert list(response.json()) == ["requested_at"]
    assert await count(db_session, Attempt, UID) == 0
    assert await count(db_session, Learner, UID) == 0
    assert await count(db_session, Attempt, OTHER["uid"]) == 1
    assert await count(db_session, Learner, OTHER["uid"]) == 1
    [row] = await requests(db_session)
    assert (row.uid, row.username, row.uid_hash) == (UID, "test_Student", uid_hash(UID))
    assert (row.source, row.status, row.closed_at) == ("app", "open", None)


async def test_asking_again_keeps_the_first_request_and_deletes_what_came_since(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    first = (await http.post(IN_APP, headers=AS_STUDENT)).json()
    assert (await post(http, AS_STUDENT, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)
    again = await http.post(IN_APP, headers=AS_STUDENT)
    assert (again.status_code, again.json()) == (202, first)
    assert await count(db_session, Attempt, UID) == 0
    assert len(await requests(db_session)) == 1


async def test_the_token_is_checked_now_never_from_the_cache(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    assert (await http.get("/api/v1/me", headers=AS_STUDENT)).status_code == 200  # cached for 60 s
    c365["me"].mock(return_value=httpx.Response(401, json={}))  # signed out since
    response = await http.post(IN_APP, headers=AS_STUDENT)
    assert (response.status_code, response.json()["error"]["code"]) == (401, "token_invalid")


async def test_without_a_token_or_with_campus365_down_nothing_is_asked(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    response = await http.post(IN_APP)
    assert (response.status_code, response.json()["error"]["code"]) == (401, "auth_required")
    for failure in (httpx.ReadTimeout("slow"), httpx.Response(500)):
        c365["me"].mock(side_effect=[failure])
        response = await http.post(IN_APP, headers=AS_STUDENT)
        assert (response.status_code, response.json()["error"]["code"]) == (503, "identity_unavailable")
    assert await requests(db_session) == []


async def test_a_failing_database_deletes_nothing(
    http: httpx.AsyncClient,
    db_session: AsyncSession,
    c365: respx.MockRouter,
    imported: None,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """The deletion and the request are one transaction: neither happens without the other."""
    assert (await post(http, AS_STUDENT, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)

    async def broken(*_args: object) -> None:
        raise OperationalError("delete", {}, Exception("gone"))

    monkeypatch.setattr(repo, "delete_learner", broken)  # the last step, after the request and the attempts
    response = await http.post(IN_APP, headers=AS_STUDENT)
    assert (response.status_code, response.json()["error"]["code"]) == (503, "db_unavailable")
    assert await count(db_session, Attempt, UID) == 1
    assert await requests(db_session) == []


async def test_on_the_page_a_sign_in_proves_the_account_and_is_closed_again(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    assert (await post(http, AS_STUDENT, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)
    response = await http.post(ON_PAGE, json=FORM)
    assert response.status_code == 202
    assert list(response.json()) == ["requested_at"]  # never the token
    assert await count(db_session, Attempt, UID) == 0
    [row] = await requests(db_session)
    assert (row.uid, row.username, row.source) == (UID, "test_Student", "web")
    assert c365["logout"].calls.last.request.headers["authorization"] == "Bearer student-token"


async def test_on_the_page_a_refused_or_failed_sign_in_asks_nothing(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    response = await http.post(ON_PAGE, json={**FORM, "password": "wrong-password"})
    assert (response.status_code, response.json()["error"]["code"]) == (401, "credentials_invalid")
    assert not c365["logout"].called
    c365["login"].mock(return_value=httpx.Response(503))
    response = await http.post(ON_PAGE, json=FORM)
    assert (response.status_code, response.json()["error"]["code"]) == (503, "identity_unavailable")
    c365["login"].mock(side_effect=sign_in)
    c365["me"].mock(return_value=httpx.Response(200, json={"odd": True}))
    response = await http.post(ON_PAGE, json=FORM)
    assert (response.status_code, response.json()["error"]["code"]) == (503, "identity_unavailable")
    assert c365["logout"].call_count == 1  # signed in, so signed out again
    for body in ({}, {"email": EMAIL}, {**FORM, "uid": UID}):
        response = await http.post(ON_PAGE, json=body)
        assert response.status_code == 422
        assert PASSWORD not in response.text
    assert await requests(db_session) == []


async def test_on_the_page_ten_refused_sign_ins_in_a_minute_are_enough(
    http: httpx.AsyncClient, app: FastAPI, c365: respx.MockRouter
) -> None:
    now = [1000.0]
    app.state.refused_deletion_sign_ins = RefusedSignIns(clock=lambda: now[0])
    wrong = {**FORM, "password": "wrong-password"}
    for _ in range(10):
        assert (await http.post(ON_PAGE, json=wrong)).status_code == 401
    for body in (wrong, FORM):
        response = await http.post(ON_PAGE, json=body)
        assert (response.status_code, response.json()["error"]["code"]) == (429, "too_many_tries")
        assert response.headers["retry-after"] == "60"
    assert c365["login"].call_count == 10  # Campus365 isn't asked any more
    assert (await http.post(IN_APP, headers=AS_STUDENT)).status_code == 202  # the app goes on
    now[0] += 60
    assert (await http.post(ON_PAGE, json=FORM)).status_code == 202


async def test_a_burst_cant_pass_the_limit_and_only_refusals_count(
    http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    for _ in range(12):  # right ones, and Campus365 down, don't count
        assert (await http.post(ON_PAGE, json=FORM)).status_code == 202
    c365["login"].mock(return_value=httpx.Response(503))
    for _ in range(12):
        assert (await http.post(ON_PAGE, json=FORM)).status_code == 503

    async def slowly_refused(_request: httpx.Request) -> httpx.Response:
        await asyncio.sleep(0.05)
        return httpx.Response(401, json={})

    c365["login"].reset()
    c365["login"].mock(side_effect=slowly_refused)
    answers = await asyncio.gather(*(http.post(ON_PAGE, json=FORM) for _ in range(25)))
    assert sorted(a.status_code for a in answers) == [401] * 10 + [429] * 15
    assert c365["login"].call_count == 10


async def test_logs_hold_nothing_about_the_student(
    http: httpx.AsyncClient, c365: respx.MockRouter, logs: io.StringIO
) -> None:
    assert (await http.post(ON_PAGE, json=FORM)).status_code == 202
    item = await one_open(http)
    closing = {"outcome": "deleted", "confirm": "test_Student"}
    assert (await http.post(f"{CONSOLE}/{item['id']}/close", json=closing, headers=AS_ADMIN)).status_code == 200
    text = logs.getvalue()
    assert "account_deletion_requested" in text
    assert "account_deletion_closed" in text
    for secret in (UID, "test_Student", EMAIL, PASSWORD, "student-token", "admin-token", "test_admin"):
        assert secret not in text


async def test_the_console_lists_the_oldest_open_request_first(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    for headers in (AS_STUDENT, AS_OTHER):
        assert (await http.post(IN_APP, headers=headers)).status_code == 202
    older = datetime.now(UTC) - timedelta(days=3)
    await db_session.execute(
        update(AccountDeletionRequest).where(AccountDeletionRequest.uid == OTHER["uid"]).values(requested_at=older)
    )
    await db_session.commit()
    page = (await http.get(CONSOLE, headers=AS_ADMIN)).json()
    assert [i["username"] for i in page["items"]] == ["other_student", "test_Student"]
    assert page["items"][1] | {"id": None, "requested_at": None} == {
        "id": None,
        "uid": UID,
        "username": "test_Student",
        "uid_hash": uid_hash(UID),
        "source": "app",
        "status": "open",
        "requested_at": None,
        "closed_at": None,
        "closed_by_uid": None,
        "closed_by_username": None,
    }
    second = (await http.get(CONSOLE, params={"page": 2, "per_page": 1}, headers=AS_ADMIN)).json()
    assert ([i["username"] for i in second["items"]], second["total"]) == (["test_Student"], 2)
    overview = (await http.get("/api/v1/admin/overview", headers=AS_ADMIN)).json()["account_deletions"]
    assert overview["open"] == 2
    assert datetime.fromisoformat(overview["oldest_at"]) == older


@pytest.mark.parametrize("outcome", ["deleted", "withdrawn"])
async def test_closing_empties_the_students_name_and_records_who_did_it(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None, outcome: str
) -> None:
    assert (await http.post(IN_APP, headers=AS_STUDENT)).status_code == 202
    # signed in again before Campus365 deleted the account
    assert (await post(http, AS_STUDENT, attempt_id=str(uuid.UUID(int=1)))).status_code in (200, 201)
    item = await one_open(http)
    response = await http.post(
        f"{CONSOLE}/{item['id']}/close", json={"outcome": outcome, "confirm": "test_Student"}, headers=AS_ADMIN
    )
    assert response.status_code == 200
    closed = response.json()
    assert (closed["status"], closed["uid"], closed["username"]) == (outcome, None, None)
    assert (closed["uid_hash"], closed["closed_by_username"]) == (uid_hash(UID), "test_admin")
    assert closed["closed_at"] is not None
    [row] = await requests(db_session)
    assert (row.uid, row.username) == (None, None)
    gone = outcome == "deleted"
    assert await count(db_session, Attempt, UID) == (0 if gone else 1)
    records = list(await db_session.scalars(select(LearnerDeletion)))
    assert [(r.uid_hash, r.attempts) for r in records] == ([(uid_hash(UID), 1)] if gone else [])

    page = (await http.get(CONSOLE, headers=AS_ADMIN)).json()
    assert (page["items"], page["total"]) == ([], 0)
    page = (await http.get(CONSOLE, params={"status": "closed"}, headers=AS_ADMIN)).json()
    assert [i["id"] for i in page["items"]] == [item["id"]]
    # closed once; and the same student can ask again later
    response = await http.post(
        f"{CONSOLE}/{item['id']}/close", json={"outcome": outcome, "confirm": "test_Student"}, headers=AS_ADMIN
    )
    assert (response.status_code, response.json()["error"]["code"]) == (409, "account_deletion_closed")
    assert (await http.post(IN_APP, headers=AS_STUDENT)).status_code == 202
    assert len(await requests(db_session)) == 2


async def test_closing_as_deleted_with_nothing_made_since_records_no_deletion(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    assert (await http.post(IN_APP, headers=AS_STUDENT)).status_code == 202
    item = await one_open(http)
    body = {"outcome": "deleted", "confirm": "test_Student"}
    assert (await http.post(f"{CONSOLE}/{item['id']}/close", json=body, headers=AS_ADMIN)).status_code == 200
    assert list(await db_session.scalars(select(LearnerDeletion))) == []


async def test_closing_needs_the_exact_username_and_a_known_request(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    assert (await http.post(IN_APP, headers=AS_STUDENT)).status_code == 202
    item = await one_open(http)
    url = f"{CONSOLE}/{item['id']}/close"
    for wrong in ("test_student", " test_Student", UID):
        response = await http.post(url, json={"outcome": "deleted", "confirm": wrong}, headers=AS_ADMIN)
        assert (response.status_code, response.json()["error"]["code"]) == (422, "confirmation_mismatch")
    response = await http.post(url, json={"outcome": "open", "confirm": "test_Student"}, headers=AS_ADMIN)
    assert response.status_code == 422
    response = await http.post(
        f"{CONSOLE}/{uuid.UUID(int=9)}/close", json={"outcome": "deleted", "confirm": "x"}, headers=AS_ADMIN
    )
    assert (response.status_code, response.json()["error"]["code"]) == (404, "account_deletion_not_found")
    [row] = await requests(db_session)
    assert (row.status, row.uid) == ("open", UID)


async def test_only_admins_reach_the_console_routes(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    close = f"{CONSOLE}/{uuid.UUID(int=9)}/close"
    body = {"outcome": "deleted", "confirm": "x"}
    for headers, status, code in (({}, 401, "auth_required"), (AS_STUDENT, 403, "not_admin")):
        for response in (await http.get(CONSOLE, headers=headers), await http.post(close, json=body, headers=headers)):
            assert (response.status_code, response.json()["error"]["code"]) == (status, code)


async def test_the_database_refuses_a_closed_request_that_still_names_the_student(db_session: AsyncSession) -> None:
    db_session.add(
        AccountDeletionRequest(
            uid=UID,
            username="test_Student",
            uid_hash=uid_hash(UID),
            source="app",
            status="deleted",
            closed_at=datetime.now(UTC),
            closed_by_uid=ADMIN["uid"],
        )
    )
    with pytest.raises(IntegrityError):
        await db_session.flush()
    await db_session.rollback()
