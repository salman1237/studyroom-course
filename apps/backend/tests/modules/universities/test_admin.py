"""F077: the university guide's admin panel: `/admin/guide` (the page) and `/api/v1/admin/guide/...` (its routes).

Admins are the Campus365 uids in `GUIDE_ADMIN_UIDS` (Q-32). Campus365 is mocked with respx (synthetic users and
`test-*` tokens); the app runs over ASGI on the per-test rolled-back `db_session`, with the fictional fixtures loaded
by the importer's own loader."""

import copy
import io
import json
import re
import shutil
import subprocess
from collections.abc import AsyncIterator, Iterator
from pathlib import Path
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import event, func, select
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.importer.guide import load
from app.main import create_app
from app.modules.universities import repo
from app.modules.universities.document import University
from app.modules.universities.files import content_hash, entry, read_guide
from app.modules.universities.models import GuideChange, GuideUniversity

FIXTURES = Path(__file__).parent / "fixtures"
C365 = "https://c365.test"
LOGIN, ME, LOGOUT = "/api/v1/auth/login", "/api/v1/auth/me", "/api/v1/auth/logout"
ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_admin"}
OTHER_ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a2", "username": "test_admin_two"}
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
TOKENS = {"test-admin-token": ADMIN, "test-admin-two-token": OTHER_ADMIN, "test-student-token": STUDENT}
AS_ADMIN = {"Authorization": "Bearer test-admin-token"}
AS_OTHER_ADMIN = {"Authorization": "Bearer test-admin-two-token"}
AS_STUDENT = {"Authorization": "Bearer test-student-token"}
EMAIL = "test@example.com"
PASSWORD = "test-password-1"


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    settings = Settings(
        _env_file=None, app_env="ci", c365_api_base=C365, guide_admin_uids=f" {ADMIN['uid']} ,{OTHER_ADMIN['uid']},"
    )
    application = create_app(settings)

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    return application


def _me(request: httpx.Request) -> httpx.Response:
    token = request.headers.get("authorization", "").removeprefix("Bearer ")
    user = TOKENS.get(token)
    return httpx.Response(200, json=user) if user else httpx.Response(401, json={"message": "Unauthenticated"})


@pytest.fixture
def c365() -> Iterator[respx.MockRouter]:
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        router.get(ME).mock(side_effect=_me)
        router.post(LOGOUT).respond(200, json={"message": "ok"})
        yield router


@pytest.fixture
async def http(app: FastAPI, c365: respx.MockRouter) -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://course.test") as client:
        yield client
    await app.state.c365_client.aclose()


@pytest.fixture
async def loaded(db_session: AsyncSession) -> None:
    await load(db_session, read_guide(FIXTURES), io.StringIO())


def fixture_doc(name: str) -> dict[str, Any]:
    doc: dict[str, Any] = json.loads((FIXTURES / f"{name}.json").read_text(encoding="utf-8"))
    return doc


def new_doc(code: str = "NW") -> dict[str, Any]:
    doc = fixture_doc("TU")
    doc["id"] = code
    doc["name"] = {"en": "New Test University", "bn": "নতুন পরীক্ষা বিশ্ববিদ্যালয়"}
    return doc


async def version_of(http: httpx.AsyncClient, code: str) -> str:
    r = await http.get(f"/api/v1/admin/guide/universities/{code}", headers=AS_ADMIN)
    assert r.status_code == 200, r.text
    version: str = r.json()["version"]
    return version


async def changes(session: AsyncSession) -> list[GuideChange]:
    return list((await session.scalars(select(GuideChange).order_by(GuideChange.id))).all())


# --- the page -----------------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("path", "media"),
    [
        ("/admin/guide", "text/html"),
        ("/admin/guide/admin.js", "text/javascript"),
        ("/admin/guide/admin.css", "text/css"),
    ],
)
async def test_the_page_is_served_without_a_token_with_a_strict_policy(
    http: httpx.AsyncClient, c365: respx.MockRouter, path: str, media: str
) -> None:
    r = await http.get(path)
    assert r.status_code == 200
    assert r.headers["content-type"].startswith(media)
    assert r.headers["content-security-policy"] == (
        "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self'; "
        "base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
    )
    assert r.headers["x-frame-options"] == "DENY" and r.headers["referrer-policy"] == "no-referrer"
    assert r.headers["x-content-type-options"] == "nosniff"
    assert r.headers["cache-control"] == "no-store"
    assert not c365.calls


async def test_the_page_has_no_inline_script_or_style_and_loads_nothing_from_elsewhere(http: httpx.AsyncClient) -> None:
    html = (await http.get("/admin/guide")).text
    assert re.findall(r"<script\b[^>]*>", html) == ['<script src="/admin/guide/admin.js" defer>']
    assert "<style" not in html and " style=" not in html
    assert not re.search(r"\son[a-z]+\s*=", html)  # no inline event handlers
    assert "http://" not in html and "https://" not in html


async def test_the_script_never_writes_html(http: httpx.AsyncClient) -> None:
    script = (await http.get("/admin/guide/admin.js")).text
    for unsafe in ("innerHTML", "outerHTML", "insertAdjacentHTML", "document.write", "eval(", "new Function"):
        assert unsafe not in script
    assert "sessionStorage" in script and "localStorage" not in script  # the token is gone when the tab closes


async def test_other_paths_under_the_page_are_not_found(http: httpx.AsyncClient) -> None:
    for path in ("/admin/guide/index.html", "/admin/guide/..%2Fadmin.py", "/admin/guide/missing.js"):
        assert (await http.get(path)).status_code == 404


async def test_the_page_routes_are_not_in_the_api_contract(app: FastAPI) -> None:
    paths = app.openapi()["paths"]
    assert not [p for p in paths if p.startswith("/admin")]
    assert "/api/v1/admin/guide/universities/{university_id}" in paths


# --- signing in -------------------------------------------------------------------------------------------------


async def test_an_admin_signs_in_with_campus365_and_gets_its_token(
    http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    login = c365.post(LOGIN).respond(200, json={"access_token": "test-admin-token"})
    r = await http.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": PASSWORD})
    assert r.status_code == 200, r.text
    assert r.json() == {"token": "test-admin-token", "uid": ADMIN["uid"], "username": "test_admin"}
    assert r.headers["cache-control"] == "no-store"
    assert json.loads(login.calls.last.request.content) == {"email": EMAIL, "password": PASSWORD}


async def test_a_campus365_account_not_on_the_list_is_refused_and_signed_out_again(
    http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    c365.post(LOGIN).respond(200, json={"access_token": "test-student-token"})
    r = await http.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": PASSWORD})
    assert r.status_code == 403
    assert r.json()["error"]["code"] == "not_guide_admin"
    assert "test-student-token" not in r.text
    logout = c365.routes[1]
    assert logout.calls.last.request.headers["authorization"] == "Bearer test-student-token"


@pytest.mark.parametrize("status", [401, 422])
async def test_a_wrong_password_is_401(http: httpx.AsyncClient, c365: respx.MockRouter, status: int) -> None:
    c365.post(LOGIN).respond(status, json={"message": "Invalid credentials"})
    r = await http.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": PASSWORD})
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "credentials_invalid"


@pytest.mark.parametrize("failure", ["timeout", 500, "shape"])
async def test_campus365_down_is_503_never_a_wrong_password(
    http: httpx.AsyncClient, c365: respx.MockRouter, failure: object
) -> None:
    route = c365.post(LOGIN)
    if failure == "timeout":
        route.mock(side_effect=httpx.ConnectTimeout("timeout"))
    elif failure == "shape":
        route.respond(200, json={"nothing": "here"})
    else:
        route.respond(500)
    r = await http.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": PASSWORD})
    assert r.status_code == 503
    assert r.json()["error"]["code"] == "identity_unavailable"
    assert r.headers["retry-after"]


async def test_with_no_admins_listed_nobody_can_sign_in_or_edit(
    db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    application = create_app(Settings(_env_file=None, app_env="ci", c365_api_base=C365))

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    c365.post(LOGIN).respond(200, json={"access_token": "test-admin-token"})
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=application), base_url="http://c.test") as client:
        r = await client.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": PASSWORD})
        assert r.status_code == 403
        r = await client.put(
            "/api/v1/admin/guide/universities/NW", json={"doc": new_doc(), "version": None}, headers=AS_ADMIN
        )
        assert r.status_code == 403
    await application.state.c365_client.aclose()


async def test_sign_out_ends_the_campus365_session(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    r = await http.delete("/api/v1/admin/guide/session", headers=AS_ADMIN)
    assert r.status_code == 204
    assert c365.routes[1].calls.last.request.headers["authorization"] == "Bearer test-admin-token"
    assert (await http.delete("/api/v1/admin/guide/session")).status_code == 401


async def test_no_email_password_or_token_in_the_logs(
    http: httpx.AsyncClient, c365: respx.MockRouter, log_stream: io.StringIO, loaded: None
) -> None:
    c365.post(LOGIN).respond(200, json={"access_token": "test-admin-token"})
    await http.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": PASSWORD})
    await http.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": "x"})  # refused
    doc = fixture_doc("TU")
    doc["units"][0]["seats"] = 1234
    await http.put("/api/v1/admin/guide/universities/TU", json={"doc": doc, "version": await version_of(http, "TU")},
                   headers=AS_ADMIN)  # fmt: skip
    logs = log_stream.getvalue()
    assert "guide_admin_signed_in" in logs and "guide_saved" in logs
    for secret in (EMAIL, PASSWORD, "test-admin-token", ADMIN["uid"], "test_admin"):
        assert secret not in logs


# --- who may call the admin routes ---------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("method", "path"),
    [
        ("GET", "/api/v1/admin/guide/universities"),
        ("GET", "/api/v1/admin/guide/universities/TU"),
        ("PUT", "/api/v1/admin/guide/universities/TU"),
        ("GET", "/api/v1/admin/guide/changes"),
    ],
)
async def test_admin_routes_need_an_admin_token(http: httpx.AsyncClient, loaded: None, method: str, path: str) -> None:
    body = {"doc": fixture_doc("TU"), "version": None} if method == "PUT" else None
    r = await http.request(method, path, json=body)
    assert r.status_code == 401 and r.json()["error"]["code"] == "auth_required"
    r = await http.request(method, path, json=body, headers={"Authorization": "Bearer test-expired"})
    assert r.status_code == 401 and r.json()["error"]["code"] == "token_invalid"
    r = await http.request(method, path, json=body, headers=AS_STUDENT)
    assert r.status_code == 403 and r.json()["error"]["code"] == "not_guide_admin"
    assert r.headers["cache-control"] == "no-store"


async def test_campus365_down_while_checking_the_token_is_503(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    c365.get(ME).respond(503)
    r = await http.get("/api/v1/admin/guide/universities", headers=AS_ADMIN)
    assert r.status_code == 503


# --- reading -------------------------------------------------------------------------------------------------------


async def test_the_list_shows_every_university_with_its_version(http: httpx.AsyncClient, loaded: None) -> None:
    r = await http.get("/api/v1/admin/guide/universities", headers=AS_ADMIN)
    assert r.status_code == 200
    rows = r.json()
    assert [row["id"] for row in rows] == ["QZ", "TU"]
    tu = entry(University.model_validate(fixture_doc("TU")))
    assert rows[1]["version"] == tu.content_hash
    assert rows[1]["name"] == fixture_doc("TU")["name"]
    assert rows[1]["edited_by"] is None and rows[1]["edited_at"] is None
    doc = fixture_doc("TU")
    assert rows[1]["category"] == doc["profile"]["category"]
    assert rows[1]["division"] == (doc["location"]["division"] if "location" in doc else None)
    assert rows[1]["unit_count"] == len(doc.get("units", []))
    assert rows[1]["oldest_check"] == min(s["checked"] for s in doc["sources"])


async def test_one_university_as_stored(http: httpx.AsyncClient, loaded: None) -> None:
    r = await http.get("/api/v1/admin/guide/universities/TU", headers=AS_ADMIN)
    assert r.status_code == 200
    tu = entry(University.model_validate(fixture_doc("TU")))
    assert r.json() == {"doc": tu.doc, "version": tu.content_hash, "edited_by": None, "edited_at": None}
    assert (await http.get("/api/v1/admin/guide/universities/XX", headers=AS_ADMIN)).status_code == 404
    assert (await http.get("/api/v1/admin/guide/universities/tu", headers=AS_ADMIN)).status_code == 422


# --- saving --------------------------------------------------------------------------------------------------------


async def test_an_edit_is_saved_recorded_and_reaches_the_app(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None
) -> None:
    before = await http.get("/api/v1/guide")
    version = await version_of(http, "TU")
    doc = fixture_doc("TU")
    doc["units"][0]["seats"] = 1234
    doc["units"][0]["exam_date"] = "2027-02-20"
    r = await http.put("/api/v1/admin/guide/universities/TU", json={"doc": doc, "version": version}, headers=AS_ADMIN)
    assert r.status_code == 200, r.text
    saved = entry(University.model_validate(doc))
    assert r.json() == {"version": saved.content_hash, "changed": True}

    # the app: the public page and the whole guide (a new ETag, so its offline copy is refreshed)
    page = (await http.get("/api/v1/universities/TU")).json()
    assert (page["units"][0]["seats"], page["units"][0]["exam_date"]) == (1234, "2027-02-20")
    after = await http.get("/api/v1/guide", headers={"If-None-Match": before.headers["etag"]})
    assert after.status_code == 200 and after.headers["etag"] != before.headers["etag"]

    # who and when
    row = await db_session.get(GuideUniversity, "TU")
    assert row is not None and row.edited_by == ADMIN["uid"] and row.edited_at is not None
    assert row.content_hash == saved.content_hash
    [change] = await changes(db_session)
    assert (change.university_id, change.action, change.by_uid) == ("TU", "update", ADMIN["uid"])
    assert (change.before_hash, change.after_hash) == (version, saved.content_hash)
    assert change.doc == saved.doc

    history = (await http.get("/api/v1/admin/guide/changes?university_id=TU", headers=AS_ADMIN)).json()
    assert [(c["action"], c["by_uid"], c["by_username"]) for c in history] == [("update", ADMIN["uid"], "test_admin")]
    listed = (await http.get("/api/v1/admin/guide/universities", headers=AS_ADMIN)).json()
    assert listed[1]["edited_by"] == ADMIN["uid"] and listed[1]["version"] == saved.content_hash


async def test_a_new_university_is_added(http: httpx.AsyncClient, db_session: AsyncSession, loaded: None) -> None:
    r = await http.put(
        "/api/v1/admin/guide/universities/NW", json={"doc": new_doc(), "version": None}, headers=AS_ADMIN
    )
    assert r.status_code == 200, r.text
    assert r.json()["changed"] is True
    guide = (await http.get("/api/v1/guide")).json()
    assert [u["id"] for u in guide["universities"]] == ["NW", "QZ", "TU"]
    listed = (await http.get("/api/v1/universities?q=New Test")).json()
    assert [u["id"] for u in listed["items"]] == ["NW"]
    row = await db_session.get(GuideUniversity, "NW")
    assert row is not None and row.loaded_at is None and row.edited_by == ADMIN["uid"]
    assert (row.ownership, row.category, row.division) == ("public", "science_technology", "Khulna")
    [change] = await changes(db_session)
    assert (change.action, change.before_hash) == ("create", None)


async def test_adding_a_university_that_exists_is_a_conflict(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None
) -> None:
    r = await http.put("/api/v1/admin/guide/universities/TU", json={"doc": fixture_doc("TU"), "version": None},
                       headers=AS_ADMIN)  # fmt: skip
    assert r.status_code == 409
    assert r.json()["error"]["code"] == "edit_conflict"
    assert r.json()["error"]["details"]["version"] == entry(University.model_validate(fixture_doc("TU"))).content_hash
    assert await changes(db_session) == []


async def test_a_save_from_an_old_version_is_refused_not_merged(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None
) -> None:
    opened = await version_of(http, "TU")
    first = fixture_doc("TU")
    first["units"][0]["seats"] = 1111
    r = await http.put("/api/v1/admin/guide/universities/TU", json={"doc": first, "version": opened},
                       headers=AS_OTHER_ADMIN)  # fmt: skip
    assert r.status_code == 200
    second = fixture_doc("TU")
    second["units"][0]["seats"] = 2222
    r = await http.put("/api/v1/admin/guide/universities/TU", json={"doc": second, "version": opened}, headers=AS_ADMIN)
    assert r.status_code == 409
    body = r.json()["error"]
    assert (
        body["code"] == "edit_conflict"
        and body["details"]["version"] == entry(University.model_validate(first)).content_hash
    )
    assert (await http.get("/api/v1/universities/TU")).json()["units"][0]["seats"] == 1111
    assert [c.by_uid for c in await changes(db_session)] == [OTHER_ADMIN["uid"]]


async def test_editing_a_university_nobody_has_is_a_conflict(http: httpx.AsyncClient, loaded: None) -> None:
    r = await http.put("/api/v1/admin/guide/universities/NW", json={"doc": new_doc(), "version": "sha256:old"},
                       headers=AS_ADMIN)  # fmt: skip
    assert r.status_code == 409
    assert r.json()["error"]["details"] == {"version": None}


async def test_saving_the_same_document_records_nothing(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None
) -> None:
    version = await version_of(http, "TU")
    doc = fixture_doc("TU")
    r = await http.put("/api/v1/admin/guide/universities/TU", json={"doc": doc, "version": version}, headers=AS_ADMIN)
    assert r.status_code == 200
    assert r.json() == {"version": version, "changed": False}
    assert await changes(db_session) == []
    row = await db_session.get(GuideUniversity, "TU")
    assert row is not None and row.edited_at is None


def _broken(kind: str) -> tuple[dict[str, Any], str]:
    doc = fixture_doc("TU")
    if kind == "null":
        doc["profile"]["established"] = None
        return doc, "profile.established: null"
    if kind == "unknown_source":
        doc["units"][0]["sources"] = ["nowhere"]
        return doc, "unknown source ids: nowhere"
    if kind == "window":
        doc["units"][0]["application_opens"], doc["units"][0]["application_closes"] = "2027-02-01", "2027-01-01"
        return doc, "application_opens is after application_closes"
    if kind == "extra_field":
        doc["profile"]["vice_chancellor"] = "Someone"
        return doc, "profile.vice_chancellor"
    if kind == "blank_bangla":
        doc["name"]["bn"] = " "
        return doc, "name.bn"
    if kind == "bad_url":
        doc["profile"]["website"] = "javascript:alert(1)"
        return doc, "profile.website"
    doc["id"] = "QZ"  # kind == "other_id": saving TU's page with another university's id
    return doc, "id: 'QZ' differs from the university being saved"


@pytest.mark.parametrize(
    "kind", ["null", "unknown_source", "window", "extra_field", "blank_bangla", "bad_url", "other_id"]
)
async def test_an_invalid_document_is_refused_with_every_problem_and_nothing_written(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None, kind: str
) -> None:
    version = await version_of(http, "TU")
    doc, expected = _broken(kind)
    r = await http.put("/api/v1/admin/guide/universities/TU", json={"doc": doc, "version": version}, headers=AS_ADMIN)
    assert r.status_code == 422, r.text
    error = r.json()["error"]
    assert error["code"] == "document_invalid"
    assert any(expected in problem for problem in error["details"]["problems"]), error["details"]
    assert await changes(db_session) == []
    row = await db_session.get(GuideUniversity, "TU")
    assert row is not None and row.content_hash == version


async def test_a_body_that_is_not_a_save_is_422(http: httpx.AsyncClient, loaded: None) -> None:
    for body in ({"doc": "text", "version": None}, {"doc": {}, "version": None, "extra": 1}, {"version": None}):
        r = await http.put("/api/v1/admin/guide/universities/NW", json=body, headers=AS_ADMIN)
        assert r.status_code == 422


async def test_history_is_newest_first_across_universities(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None
) -> None:
    await http.put("/api/v1/admin/guide/universities/NW", json={"doc": new_doc(), "version": None}, headers=AS_ADMIN)
    doc = fixture_doc("TU")
    doc["units"][0]["seats"] = 77
    version = await version_of(http, "TU")
    await http.put("/api/v1/admin/guide/universities/TU", json={"doc": doc, "version": version}, headers=AS_OTHER_ADMIN)
    r = await http.get("/api/v1/admin/guide/changes", headers=AS_ADMIN)
    assert [(c["university_id"], c["action"], c["by_username"]) for c in r.json()] == [
        ("TU", "update", "test_admin_two"),
        ("NW", "create", "test_admin"),
    ]
    assert len((await http.get("/api/v1/admin/guide/changes?limit=1", headers=AS_ADMIN)).json()) == 1
    assert (await http.get("/api/v1/admin/guide/changes?limit=0", headers=AS_ADMIN)).status_code == 422


# --- the file importer leaves panel edits alone ---------------------------------------------------------------------


async def test_the_importer_keeps_panel_edits_unless_told_to_replace_them(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None
) -> None:
    edited = fixture_doc("TU")
    edited["units"][0]["seats"] = 999
    await http.put("/api/v1/admin/guide/universities/TU", json={"doc": edited, "version": await version_of(http, "TU")},
                   headers=AS_ADMIN)  # fmt: skip
    await http.put("/api/v1/admin/guide/universities/NW", json={"doc": new_doc(), "version": None}, headers=AS_ADMIN)

    out = io.StringIO()
    await load(db_session, read_guide(FIXTURES), out)
    assert out.getvalue() == (
        "guide: 0 added, 0 changed, 0 removed, 2 kept as edited in the admin panel (--replace-panel-edits to overwrite"
        " them)\n"
    )
    db_session.expire_all()
    tu = await db_session.get(GuideUniversity, "TU")
    assert tu is not None and tu.doc["units"][0]["seats"] == 999 and tu.edited_by == ADMIN["uid"]
    assert await db_session.get(GuideUniversity, "NW") is not None

    out = io.StringIO()
    await load(db_session, read_guide(FIXTURES), out, replace_panel_edits=True)
    assert out.getvalue() == "guide: 0 added, 1 changed, 1 removed\n"
    db_session.expire_all()
    tu = await db_session.get(GuideUniversity, "TU")
    assert tu is not None and tu.edited_by is None and tu.edited_at is None and tu.loaded_at is not None
    assert tu.content_hash == content_hash(entry(University.model_validate(fixture_doc("TU"))).doc)
    assert await db_session.get(GuideUniversity, "NW") is None
    # the history stays: it is the record of who wrote what
    assert len(await changes(db_session)) == 2


async def test_a_university_edited_and_also_changed_in_the_files_keeps_the_panel_version(
    db_session: AsyncSession, http: httpx.AsyncClient, loaded: None, tmp_path: Path
) -> None:
    edited = fixture_doc("QZ")
    edited["name"]["en"] = edited["name"]["en"] + " (edited)"
    await http.put("/api/v1/admin/guide/universities/QZ", json={"doc": edited, "version": await version_of(http, "QZ")},
                   headers=AS_ADMIN)  # fmt: skip
    files = tmp_path / "universities"
    files.mkdir()
    for name in ("QZ", "TU"):
        doc = copy.deepcopy(fixture_doc(name))
        doc["name"]["en"] = doc["name"]["en"] + " (files)"
        (files / f"{name}.json").write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")
    out = io.StringIO()
    await load(db_session, read_guide(files), out)
    assert out.getvalue().startswith("guide: 0 added, 1 changed, 0 removed, 1 kept")
    db_session.expire_all()
    qz = await db_session.get(GuideUniversity, "QZ")
    tu = await db_session.get(GuideUniversity, "TU")
    assert qz is not None and qz.name_en.endswith("(edited)")
    assert tu is not None and tu.name_en.endswith("(files)")
    assert await db_session.scalar(select(func.count()).select_from(GuideUniversity)) == 2


# --- review round 1: the paths the first tests didn't pin --------------------------------------------------------


async def test_campus365_me_failing_after_login_ends_that_session(
    http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    c365.post(LOGIN).respond(200, json={"access_token": "test-admin-token"})
    c365.get(ME).respond(503)
    r = await http.post("/api/v1/admin/guide/session", json={"email": EMAIL, "password": PASSWORD})
    assert r.status_code == 503 and r.json()["error"]["code"] == "identity_unavailable"
    assert c365.routes[1].calls.last.request.headers["authorization"] == "Bearer test-admin-token"


async def test_after_sign_out_the_token_is_checked_with_campus365_again(
    http: httpx.AsyncClient, c365: respx.MockRouter, loaded: None
) -> None:
    me = c365.routes[0]
    assert (await http.get("/api/v1/admin/guide/universities", headers=AS_ADMIN)).status_code == 200
    assert (await http.get("/api/v1/admin/guide/universities", headers=AS_ADMIN)).status_code == 200
    assert me.call_count == 2  # never from the identity cache (D-065)
    assert (await http.delete("/api/v1/admin/guide/session", headers=AS_ADMIN)).status_code == 204
    me.mock(return_value=httpx.Response(401, json={"message": "Unauthenticated"}))  # Campus365 ended it
    r = await http.get("/api/v1/admin/guide/universities", headers=AS_ADMIN)
    assert r.status_code == 401 and r.json()["error"]["code"] == "token_invalid"


async def test_a_sign_out_in_another_worker_ends_admin_access_here_at_once(
    http: httpx.AsyncClient, c365: respx.MockRouter, loaded: None
) -> None:
    # This worker has the token in its identity cache (a learner route used it); the sign-out ran in another worker
    # process, so nothing evicted it here. The admin routes ask Campus365 every time, so they stop at once (D-065).
    me = c365.routes[0]
    assert (await http.get("/api/v1/me", headers=AS_ADMIN)).status_code == 200
    me.mock(return_value=httpx.Response(401, json={"message": "Unauthenticated"}))

    r = await http.get("/api/v1/admin/guide/universities", headers=AS_ADMIN)

    assert r.status_code == 401 and r.json()["error"]["code"] == "token_invalid"
    assert (await http.get("/api/v1/me", headers=AS_ADMIN)).status_code == 200  # learner routes: cached, as before


async def test_two_admins_adding_the_same_university_at_once_one_gets_a_conflict(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None, monkeypatch: pytest.MonkeyPatch
) -> None:
    # The other admin's add committed between this save's read and its insert: the read saw no row.
    await http.put("/api/v1/admin/guide/universities/NW", json={"doc": new_doc(), "version": None}, headers=AS_ADMIN)

    async def saw_nothing(_session: AsyncSession, _university_id: str) -> None:
        return None

    monkeypatch.setattr(repo, "get_for_update", saw_nothing)
    other = new_doc()
    other["name"]["en"] = "Another name"
    r = await http.put(
        "/api/v1/admin/guide/universities/NW", json={"doc": other, "version": None}, headers=AS_OTHER_ADMIN
    )
    assert r.status_code == 409 and r.json()["error"]["details"] == {"version": None}
    db_session.expire_all()
    row = await db_session.get(GuideUniversity, "NW")
    assert row is not None and row.name_en == "New Test University"
    assert [c.by_uid for c in await changes(db_session)] == [ADMIN["uid"]]


async def test_a_save_locks_the_row_it_edits(http: httpx.AsyncClient, db_session: AsyncSession, loaded: None) -> None:
    statements: list[str] = []
    connection = (await db_session.connection()).sync_connection
    assert connection is not None

    def record(_conn: object, _cursor: object, statement: str, *_args: object) -> None:
        statements.append(statement)

    event.listen(connection, "before_cursor_execute", record)
    try:
        doc = fixture_doc("TU")
        doc["units"][0]["seats"] = 55
        version = await version_of(http, "TU")
        statements.clear()
        r = await http.put(
            "/api/v1/admin/guide/universities/TU", json={"doc": doc, "version": version}, headers=AS_ADMIN
        )
        assert r.status_code == 200
    finally:
        event.remove(connection, "before_cursor_execute", record)
    reads = [s for s in statements if s.lstrip().upper().startswith("SELECT") and "guide_university" in s]
    assert reads and all("FOR UPDATE" in s for s in reads)


@pytest.mark.parametrize("error", [OperationalError("SELECT 1", {}, Exception("down")), OSError("refused")])
async def test_the_database_down_on_save_is_503_and_nothing_is_saved(
    http: httpx.AsyncClient, loaded: None, monkeypatch: pytest.MonkeyPatch, error: Exception
) -> None:
    version = await version_of(http, "TU")

    async def down(_session: AsyncSession, _university_id: str) -> None:
        raise error

    monkeypatch.setattr(repo, "get_for_update", down)
    doc = fixture_doc("TU")
    doc["units"][0]["seats"] = 9
    r = await http.put("/api/v1/admin/guide/universities/TU", json={"doc": doc, "version": version}, headers=AS_ADMIN)
    assert r.status_code == 503 and r.json()["error"]["code"] == "db_unavailable"


async def test_an_integrity_error_is_never_reported_as_saved(
    http: httpx.AsyncClient, loaded: None, monkeypatch: pytest.MonkeyPatch
) -> None:
    def refused(*_args: object, **_kwargs: object) -> None:
        raise IntegrityError("INSERT", {}, Exception("duplicate"))

    monkeypatch.setattr(repo, "add_change", refused)
    r = await http.put(
        "/api/v1/admin/guide/universities/NW", json={"doc": new_doc(), "version": None}, headers=AS_ADMIN
    )
    assert r.status_code == 409


async def test_no_store_on_every_admin_answer_errors_included(
    app: FastAPI, http: httpx.AsyncClient, c365: respx.MockRouter, loaded: None, monkeypatch: pytest.MonkeyPatch
) -> None:
    base = "/api/v1/admin/guide"
    answers = [
        await http.get(f"{base}/universities"),  # 401
        await http.get(f"{base}/universities", headers=AS_STUDENT),  # 403
        await http.get(f"{base}/universities/XX", headers=AS_ADMIN),  # 404
        await http.put(f"{base}/universities/TU", json={"doc": fixture_doc("TU"), "version": None}, headers=AS_ADMIN),
        await http.put(f"{base}/universities/TU", json={"doc": {}, "version": "x"}, headers=AS_ADMIN),  # 422
        await http.get(f"{base}/changes?limit=0", headers=AS_ADMIN),  # 422
    ]
    assert [a.status_code for a in answers] == [401, 403, 404, 409, 422, 422]
    c365.get(ME).respond(503)
    answers.append(await http.get(f"{base}/universities", headers={"Authorization": "Bearer test-other"}))  # 503
    assert answers[-1].status_code == 503
    for answer in answers:
        assert answer.headers.get("cache-control") == "no-store", answer.status_code

    c365.get(ME).mock(side_effect=_me)  # Campus365 back: admin requests are checked with it every time (D-065)

    async def broken(*_args: object) -> None:
        raise RuntimeError("bug")

    monkeypatch.setattr(repo, "all_universities", broken)
    transport = httpx.ASGITransport(app=app, raise_app_exceptions=False)
    async with httpx.AsyncClient(transport=transport, base_url="http://course.test") as client:
        r = await client.get(f"{base}/universities", headers=AS_ADMIN)
    assert r.status_code == 500 and r.headers["cache-control"] == "no-store"


async def test_replacing_panel_edits_clears_the_mark_even_when_the_document_is_the_files_own(
    http: httpx.AsyncClient, db_session: AsyncSession, loaded: None
) -> None:
    edited = fixture_doc("TU")
    edited["units"][0]["seats"] = 31
    first = await http.put("/api/v1/admin/guide/universities/TU",
                           json={"doc": edited, "version": await version_of(http, "TU")}, headers=AS_ADMIN)  # fmt: skip
    restore = {"doc": fixture_doc("TU"), "version": first.json()["version"]}
    back = await http.put("/api/v1/admin/guide/universities/TU", json=restore, headers=AS_ADMIN)
    assert back.json()["changed"] is True  # the panel holds the files' document again, still marked as edited
    out = io.StringIO()
    await load(db_session, read_guide(FIXTURES), out, replace_panel_edits=True)
    assert out.getvalue() == "guide: 0 added, 1 changed, 0 removed\n"
    db_session.expire_all()
    tu = await db_session.get(GuideUniversity, "TU")
    assert tu is not None and tu.edited_at is None and tu.edited_by is None
    out = io.StringIO()
    await load(db_session, read_guide(FIXTURES), out)
    assert out.getvalue() == "guide: 0 added, 0 changed, 0 removed\n"  # nothing kept: the mark is gone


NODE = shutil.which("node")
FORM_HARNESS = Path(__file__).parent / "form_roundtrip.js"
ADMIN_JS = Path(__file__).parents[3] / "app" / "modules" / "universities" / "admin_page" / "admin.js"


def test_the_page_form_keeps_every_stored_document_exactly_and_guesses_nothing(tmp_path: Path) -> None:
    assert NODE is not None, "node is needed to run the admin page's form (Technical_Requirements §1)"
    files = sorted((Path(__file__).parents[5] / "content" / "universities").glob("*.json"))
    assert len(files) >= 170  # every real document of the guide (F075), plus the two fixtures
    sources = [json.loads(f.read_text(encoding="utf-8")) for f in files] + [fixture_doc("QZ"), fixture_doc("TU")]
    docs = [entry(University.model_validate(doc)).doc for doc in sources]
    future = copy.deepcopy(docs[1])
    future["profile"]["accreditation"] = {"body": "a key a newer schema adds"}  # unknown keys survive the form
    future["id"] = "FU"
    docs.append(future)
    (tmp_path / "docs.json").write_text(json.dumps(docs, ensure_ascii=False), encoding="utf-8")
    run = subprocess.run(  # noqa: S603 - fixed arguments, test files only
        [NODE, str(FORM_HARNESS), str(ADMIN_JS), str(tmp_path / "docs.json")],
        capture_output=True, text=True, timeout=60, check=True,
    )  # fmt: skip
    result = json.loads(run.stdout)
    assert result["changed"] == []
    blank = result["blank"]
    # a new university: the required choices start empty, so nothing is saved that nobody chose
    assert blank["profile"] == {"helplines": [], "sources": []}
    assert "location" not in blank and "halls" not in blank and blank["units"] == []
    # a number the browser can't read refuses the save, but not inside an unticked section (it isn't sent)
    unreadable = result["unreadable"]
    assert {k: unreadable[k] for k in ("none", "seats", "halls", "hallsUnticked")} == {
        "none": [], "seats": ["Seats"], "halls": ["Number of halls"], "hallsUnticked": []
    }  # fmt: skip
    # the admission test may be unknown (F075 schema) and can be set back to it; ownership is always chosen
    assert unreadable["emptyChoice"] == {"admissionTest": ["(not known)", False], "ownership": ["(choose)", True]}
    assert "short_name" not in blank  # optional: no empty pair sent for a new university
