"""F081: the admin console's session routes, `/api/v1/admin/session` and `/api/v1/admin/me`.

Admins are the Campus365 uids in `ADMIN_UIDS` (D-068): a guide editor (`GUIDE_ADMIN_UIDS`, Q-32) doesn't get the
console, while a console admin may also edit the guide. A valid account that isn't on the list is signed out again
and refused with its own uid in `details`, so the person can hand it to an admin. Campus365 is mocked with respx:
synthetic users and `test-*` tokens only."""

import io
import json
from collections.abc import AsyncIterator, Iterator

import httpx
import pytest
import respx
from fastapi import FastAPI

from app.core.config import Settings
from app.main import create_app

C365 = "https://c365.test"
LOGIN, ME, LOGOUT = "/api/v1/auth/login", "/api/v1/auth/me", "/api/v1/auth/logout"
ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_admin"}
GUIDE_ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a2", "username": "test_guide_admin"}
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
TOKENS = {"test-admin-token": ADMIN, "test-guide-admin-token": GUIDE_ADMIN, "test-student-token": STUDENT}
EMAIL = "test@example.com"
PASSWORD = "test-password-1"


@pytest.fixture
def app() -> FastAPI:
    settings = Settings(
        _env_file=None,
        app_env="ci",
        c365_api_base=C365,
        admin_uids=f" {ADMIN['uid']} ,",
        guide_admin_uids=GUIDE_ADMIN["uid"],
    )
    return create_app(settings)


def _me(request: httpx.Request) -> httpx.Response:
    token = request.headers.get("authorization", "").removeprefix("Bearer ")
    user = TOKENS.get(token)
    return httpx.Response(200, json=user) if user else httpx.Response(401, json={"message": "Unauthenticated"})


@pytest.fixture
def c365() -> Iterator[respx.MockRouter]:
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        router.get(ME).mock(side_effect=_me)
        router.post(LOGOUT, name="logout").respond(200, json={"message": "ok"})
        yield router


@pytest.fixture
async def http(app: FastAPI, c365: respx.MockRouter) -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://course.test") as client:
        yield client
    await app.state.c365_client.aclose()


def _login_as(c365: respx.MockRouter, token: str) -> respx.Route:
    return c365.post(LOGIN).respond(200, json={"token": token, "token_type": "Bearer"})


async def test_an_admin_signs_in_and_gets_the_campus365_token(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    login = _login_as(c365, "test-admin-token")
    response = await http.post("/api/v1/admin/session", json={"email": EMAIL, "password": PASSWORD})
    assert response.status_code == 200, response.text
    assert response.json() == {"token": "test-admin-token", "uid": ADMIN["uid"], "username": "test_admin"}
    assert response.headers["cache-control"] == "no-store"
    assert json.loads(login.calls.last.request.content) == {"email": EMAIL, "password": PASSWORD}
    assert c365["logout"].call_count == 0  # an admin stays signed in


async def test_a_guide_editor_alone_does_not_get_the_console(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    _login_as(c365, "test-guide-admin-token")
    response = await http.post("/api/v1/admin/session", json={"email": EMAIL, "password": PASSWORD})
    assert response.status_code == 403
    assert response.json()["error"] == {
        "code": "not_admin",
        "message": "This Campus365 account isn't an admin of the console.",
        "details": {"uid": GUIDE_ADMIN["uid"]},
    }
    me = await http.get("/api/v1/admin/me", headers={"Authorization": "Bearer test-guide-admin-token"})
    assert me.status_code == 403


async def test_a_console_admin_may_also_edit_the_guide(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    _login_as(c365, "test-admin-token")
    response = await http.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": PASSWORD})
    assert response.status_code == 200, response.text
    listed = await http.get("/api/v1/admin/guide/universities", headers={"Authorization": "Bearer test-admin-token"})
    assert listed.status_code == 200, listed.text


async def test_a_non_admin_is_signed_out_and_told_their_own_uid(
    http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    _login_as(c365, "test-student-token")
    logout = c365["logout"]
    response = await http.post("/api/v1/admin/session", json={"email": EMAIL, "password": PASSWORD})
    assert response.status_code == 403
    error = response.json()["error"]
    assert error["code"] == "not_admin"
    assert error["details"] == {"uid": STUDENT["uid"]}
    assert "token" not in response.text
    assert logout.call_count == 1
    assert logout.calls.last.request.headers["authorization"] == "Bearer test-student-token"


async def test_wrong_credentials_are_401(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    c365.post(LOGIN).respond(401, json={"message": "Invalid credentials"})
    response = await http.post("/api/v1/admin/session", json={"email": EMAIL, "password": PASSWORD})
    assert response.status_code == 401
    assert response.json()["error"]["code"] == "credentials_invalid"


async def test_campus365_down_is_503(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    c365.post(LOGIN).mock(side_effect=httpx.ConnectTimeout("down"))
    response = await http.post("/api/v1/admin/session", json={"email": EMAIL, "password": PASSWORD})
    assert response.status_code == 503


async def test_the_sign_in_body_is_strict(http: httpx.AsyncClient) -> None:
    response = await http.post("/api/v1/admin/session", json={"email": EMAIL, "password": PASSWORD, "remember": True})
    assert response.status_code == 422


async def test_me_answers_for_an_admin(http: httpx.AsyncClient) -> None:
    response = await http.get("/api/v1/admin/me", headers={"Authorization": "Bearer test-admin-token"})
    assert response.status_code == 200, response.text
    assert response.json() == {"uid": ADMIN["uid"], "username": "test_admin"}
    assert response.headers["cache-control"] == "no-store"


async def test_me_refuses_a_student_with_their_uid(http: httpx.AsyncClient) -> None:
    response = await http.get("/api/v1/admin/me", headers={"Authorization": "Bearer test-student-token"})
    assert response.status_code == 403
    assert response.json()["error"] == {
        "code": "not_admin",
        "message": "This Campus365 account isn't an admin of the console.",
        "details": {"uid": STUDENT["uid"]},
    }


async def test_me_needs_a_token(http: httpx.AsyncClient) -> None:
    assert (await http.get("/api/v1/admin/me")).status_code == 401
    rejected = await http.get("/api/v1/admin/me", headers={"Authorization": "Bearer test-unknown-token"})
    assert rejected.status_code == 401


async def test_sign_out_ends_the_campus365_session(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    logout = c365["logout"]
    headers = {"Authorization": "Bearer test-admin-token"}
    assert (await http.get("/api/v1/admin/me", headers=headers)).status_code == 200
    response = await http.delete("/api/v1/admin/session", headers=headers)
    assert response.status_code == 204
    assert logout.call_count == 1
    assert (await http.delete("/api/v1/admin/session")).status_code == 401


async def test_no_password_or_token_in_the_logs(
    http: httpx.AsyncClient, c365: respx.MockRouter, app: FastAPI, log_stream: io.StringIO
) -> None:
    _login_as(c365, "test-student-token")
    await http.post("/api/v1/admin/session", json={"email": EMAIL, "password": PASSWORD})
    _login_as(c365, "test-admin-token")
    await http.post("/api/v1/admin/session", json={"email": EMAIL, "password": PASSWORD})
    logs = log_stream.getvalue()
    assert "admin_refused" in logs  # the refusal was logged (by uid hash), so the checks below see real output
    assert "guide_admin_refused" not in logs
    for secret in (PASSWORD, EMAIL, "test-admin-token", "test-student-token", STUDENT["uid"], ADMIN["uid"]):
        assert secret not in logs
