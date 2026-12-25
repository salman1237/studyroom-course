"""F061 (FR-5.5, Q-07): "Report this question". POST /api/v1/reports stores a student's report of one question of
one release; staff on the guide admin list (Q-39) read them at GET /api/v1/admin/reports and close them with
POST /api/v1/admin/reports/{id}/done. A fix to the question itself still comes only from the importer (Rule A1).

The paper is imported by the real importer from the recorded page (DU_B_2025-26). Campus365 /auth/me is mocked with
respx: two students and a staff member by token, any other token refused."""

import io
import json
import shutil
import subprocess
import uuid
from collections.abc import AsyncIterator, Iterator
from pathlib import Path
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import func, insert, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.core.logging import configure_logging
from app.importer.catalog import Catalog
from app.main import create_app
from app.modules.content.models import Question, QuestionSetRelease
from app.modules.reports import repo as reports_repo
from app.modules.reports.models import QuestionReport
from tests.importer.test_import_cli import CATALOG_FILE, run

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
BN, RELEASE = "DU_B_2025-26", "v1-2026-12-14"
QID = "dub202526_1_01"
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
OTHER = {"uid": "00000000-0000-4000-8000-000000000002", "username": "other_student"}
STAFF = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_staff"}
TOKENS = {"test-token": STUDENT, "other-token": OTHER, "staff-token": STAFF}
AS_STUDENT = {"Authorization": "Bearer test-token"}
AS_OTHER = {"Authorization": "Bearer other-token"}
AS_STAFF = {"Authorization": "Bearer staff-token"}
NOTE = "Option C is the right answer; the key says B."


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    application = create_app(Settings(_env_file=None, app_env="ci", c365_api_base=C365, guide_admin_uids=STAFF["uid"]))

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    return application


def _me(request: httpx.Request) -> httpx.Response:
    user = TOKENS.get(request.headers.get("authorization", "").removeprefix("Bearer "))
    return httpx.Response(200, json=user) if user else httpx.Response(401, json={"message": "Unauthenticated"})


@pytest.fixture
def c365() -> Iterator[respx.MockRouter]:
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        router.get(ME).mock(side_effect=_me)
        yield router


@pytest.fixture
async def http(app: FastAPI, c365: respx.MockRouter) -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://course.test") as client:
        yield client
    await app.state.c365_client.aclose()


@pytest.fixture
async def imported(db_session: AsyncSession) -> None:
    result = await run(db_session, Catalog.load(CATALOG_FILE))
    assert all(s.ok for s in result.sets), result.sets


@pytest.fixture
def logs() -> Iterator[io.StringIO]:
    stream = io.StringIO()
    configure_logging("DEBUG", stream=stream)
    yield stream
    configure_logging("INFO")


def report(**changes: Any) -> dict[str, Any]:
    payload: dict[str, Any] = {
        "note_code": BN,
        "release": RELEASE,
        "question_id": QID,
        "reason": "wrong_answer",
        "note": NOTE,
    }
    payload.update(changes)
    return {k: v for k, v in payload.items() if v is not ...}


async def post(http: httpx.AsyncClient, headers: dict[str, str] = AS_STUDENT, **changes: Any) -> httpx.Response:
    return await http.post("/api/v1/reports", json=report(**changes), headers=headers)


def error(response: httpx.Response) -> dict[str, Any]:
    data = response.json()
    assert set(data) == {"error"} and set(data["error"]) == {"code", "message", "details"}
    return dict(data["error"])


async def rows(session: AsyncSession) -> list[QuestionReport]:
    session.expire_all()
    return list((await session.scalars(select(QuestionReport).order_by(QuestionReport.created_at))).all())


# --- a student reports a question -------------------------------------------------------------------------------


async def test_a_report_is_stored_against_the_release_the_student_saw(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    response = await post(http)
    assert response.status_code == 201, response.text
    data = response.json()
    assert set(data) == {"report_id", "status", "created_at"} and data["status"] == "open"
    [row] = await rows(db_session)
    release = await db_session.scalar(
        select(QuestionSetRelease).where(QuestionSetRelease.note_code == BN, QuestionSetRelease.release == RELEASE)
    )
    assert release is not None
    assert (str(row.id), row.uid, row.note_code, row.release_id, row.question_id, row.reason, row.note) == (
        data["report_id"], STUDENT["uid"], BN, release.id, QID, "wrong_answer", NOTE
    )  # fmt: skip
    assert row.status == "open" and row.done_at is None and row.done_by is None


async def test_reporting_the_same_question_again_replaces_the_open_report(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    first = await post(http)
    again = await post(http, reason="typo", note=...)
    assert (first.status_code, again.status_code) == (201, 200)
    assert again.json()["report_id"] == first.json()["report_id"]
    [row] = await rows(db_session)
    assert (row.reason, row.note) == ("typo", None)


async def test_two_students_reporting_one_question_are_two_reports(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    assert (await post(http)).status_code == 201
    assert (await post(http, headers=AS_OTHER, reason="image", note=...)).status_code == 201
    assert sorted(r.uid for r in await rows(db_session)) == sorted([STUDENT["uid"], OTHER["uid"]])


async def test_another_question_is_another_report(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    assert (await post(http)).status_code == 201
    assert (await post(http, question_id="dub202526_1_03")).status_code == 201
    assert len(await rows(db_session)) == 2


@pytest.mark.parametrize("blank", ["", "   ", "\n\t"])
async def test_a_blank_note_is_no_note(
    blank: str, http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    assert (await post(http, note=blank)).status_code == 201
    [row] = await rows(db_session)
    assert row.note is None


async def test_a_note_is_kept_as_written_bangla_included(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    note = "  উত্তর C হবে, B নয়।  "
    assert (await post(http, note=note)).status_code == 201
    [row] = await rows(db_session)
    assert row.note == note.strip()


async def test_a_held_question_can_be_reported(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    held = await db_session.scalar(
        select(Question.id)
        .join(QuestionSetRelease, QuestionSetRelease.id == Question.release_id)
        .where(QuestionSetRelease.note_code == BN, QuestionSetRelease.release == RELEASE, Question.held.is_(True))
        .limit(1)
    )
    assert held is not None
    assert (await post(http, question_id=held)).status_code == 201


@pytest.mark.parametrize(
    "changes",
    [
        {"note_code": "DU_Z_1999-00"},
        {"release": "v9-2099-01-01"},
        {"question_id": "dub202526_9_99"},
    ],
    ids=["unknown set", "unknown release", "question not in the release"],
)
async def test_a_question_that_is_not_in_that_release_is_404(
    changes: dict[str, str], http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    response = await post(http, **changes)
    assert response.status_code == 404 and error(response)["code"] == "question_not_found"
    assert await rows(db_session) == []


@pytest.mark.parametrize(
    "changes",
    [
        {"reason": "spam"},
        {"reason": ...},
        {"note": "x" * 501},
        {"question_id": ""},
        {"note_code": ...},
        {"uid": STAFF["uid"]},
        {"status": "done"},
    ],
    ids=["unknown reason", "no reason", "note too long", "empty question id", "no set", "uid", "status"],
)
async def test_a_bad_report_is_422(
    changes: dict[str, Any], http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    response = await post(http, **changes)
    assert response.status_code == 422 and error(response)["code"] == "validation_error"
    assert await rows(db_session) == []


async def test_a_500_character_note_fits(http: httpx.AsyncClient, imported: None) -> None:
    assert (await post(http, note="ন" * 500)).status_code == 201


# --- auth -----------------------------------------------------------------------------------------------------------


async def test_without_a_token_is_401(http: httpx.AsyncClient, imported: None, db_session: AsyncSession) -> None:
    response = await http.post("/api/v1/reports", json=report())
    assert response.status_code == 401 and error(response)["code"] == "auth_required"
    assert await rows(db_session) == []


async def test_a_token_campus365_rejects_is_401(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    response = await post(http, headers={"Authorization": "Bearer not-a-token"})
    assert response.status_code == 401 and error(response)["code"] == "token_invalid"
    assert await rows(db_session) == []


async def test_campus365_timing_out_is_503(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession
) -> None:
    c365.get(ME).mock(side_effect=httpx.ConnectTimeout("timeout"))
    response = await post(http)
    assert response.status_code == 503 and error(response)["code"] == "identity_unavailable"
    assert await rows(db_session) == []


# --- privacy --------------------------------------------------------------------------------------------------------


async def test_the_note_uid_and_token_are_never_logged(
    http: httpx.AsyncClient, imported: None, logs: io.StringIO
) -> None:
    assert (await post(http)).status_code == 201
    out = logs.getvalue()
    assert "report" in out  # it is logged, without the private parts
    for secret in (NOTE, STUDENT["uid"], STUDENT["username"], "test-token"):
        assert secret not in out


async def test_deleting_my_course_data_deletes_my_reports_only(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    assert (await post(http)).status_code == 201
    assert (await post(http, headers=AS_OTHER)).status_code == 201
    assert (await http.delete("/api/v1/me", headers=AS_STUDENT)).status_code == 204
    assert [r.uid for r in await rows(db_session)] == [OTHER["uid"]]


# --- staff: the admin list and closing a report -------------------------------------------------------------------


async def admin_list(http: httpx.AsyncClient, query: str = "") -> httpx.Response:
    return await http.get(f"/api/v1/admin/reports{query}", headers=AS_STAFF)


async def test_staff_access_ends_at_once_when_campus365_ends_the_session(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    # The staff token is cached in this worker (a learner route used it); the sign-out happened elsewhere. The admin
    # routes ask Campus365 every time (D-065), so the list stops at once while learner routes stay cached.
    assert (await http.get("/api/v1/me", headers=AS_STAFF)).status_code == 200
    c365.get(ME).mock(return_value=httpx.Response(401, json={"message": "Unauthenticated"}))

    r = await admin_list(http)

    assert r.status_code == 401 and r.json()["error"]["code"] == "token_invalid"
    assert (await http.get("/api/v1/me", headers=AS_STAFF)).status_code == 200


async def test_staff_see_open_reports_newest_first_without_who_reported(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    first = (await post(http)).json()["report_id"]
    second = (await post(http, headers=AS_OTHER, question_id="dub202526_1_03", reason="typo", note=...)).json()
    response = await admin_list(http)
    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"
    items = response.json()["items"]
    assert [i["report_id"] for i in items] == [second["report_id"], first]
    num = await db_session.scalar(select(Question.num).where(Question.id == QID).limit(1))
    item = items[1]
    assert item["note_code"] == BN and item["release"] == RELEASE and item["question_id"] == QID
    assert item["num"] == num and item["reason"] == "wrong_answer" and item["note"] == NOTE
    assert item["status"] == "open" and item["done_by_username"] is None and item["done_at"] is None
    assert isinstance(item["subject_id"], str) and item["reporters"] == 1
    text = response.text
    for private in (STUDENT["uid"], OTHER["uid"], STUDENT["username"], OTHER["username"]):
        assert private not in text


async def test_reporters_counts_the_open_reports_on_that_question(http: httpx.AsyncClient, imported: None) -> None:
    await post(http)
    await post(http, headers=AS_OTHER, reason="typo")
    items = (await admin_list(http)).json()["items"]
    assert [i["reporters"] for i in items] == [2, 2]


async def test_staff_close_a_report_and_it_records_who_and_when(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    report_id = (await post(http)).json()["report_id"]
    done = await http.post(f"/api/v1/admin/reports/{report_id}/done", headers=AS_STAFF)
    assert done.status_code == 204, done.text
    assert done.headers["cache-control"] == "no-store"
    [row] = await rows(db_session)
    assert row.status == "done" and row.done_by == STAFF["uid"] and row.done_at is not None
    assert (await admin_list(http)).json()["items"] == []
    [item] = (await admin_list(http, "?status=done")).json()["items"]
    assert item["status"] == "done" and item["done_by_username"] == STAFF["username"] and item["done_at"]
    assert len((await admin_list(http, "?status=all")).json()["items"]) == 1


async def test_closing_it_again_keeps_who_closed_it_first(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    report_id = (await post(http)).json()["report_id"]
    assert (await http.post(f"/api/v1/admin/reports/{report_id}/done", headers=AS_STAFF)).status_code == 204
    [row] = await rows(db_session)
    first = row.done_at
    assert (await http.post(f"/api/v1/admin/reports/{report_id}/done", headers=AS_STAFF)).status_code == 204
    [row] = await rows(db_session)
    assert row.done_at == first


async def test_after_it_is_closed_the_student_can_report_that_question_again(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    report_id = (await post(http)).json()["report_id"]
    await http.post(f"/api/v1/admin/reports/{report_id}/done", headers=AS_STAFF)
    again = await post(http, reason="typo")
    assert again.status_code == 201 and again.json()["report_id"] != report_id
    assert sorted(r.status for r in await rows(db_session)) == ["done", "open"]


async def test_closing_an_unknown_report_is_404(http: httpx.AsyncClient, imported: None) -> None:
    response = await http.post(f"/api/v1/admin/reports/{uuid.UUID(int=7)}/done", headers=AS_STAFF)
    assert response.status_code == 404 and error(response)["code"] == "report_not_found"


@pytest.mark.parametrize("headers, status, code", [
    ({}, 401, "auth_required"),
    ({"Authorization": "Bearer not-a-token"}, 401, "token_invalid"),
    (AS_STUDENT, 403, "not_guide_admin"),
])  # fmt: skip
async def test_only_staff_can_list_or_close_reports(
    headers: dict[str, str], status: int, code: str, http: httpx.AsyncClient, imported: None,
    db_session: AsyncSession,
) -> None:  # fmt: skip
    report_id = (await post(http)).json()["report_id"]
    listed = await http.get("/api/v1/admin/reports", headers=headers)
    closed = await http.post(f"/api/v1/admin/reports/{report_id}/done", headers=headers)
    for response in (listed, closed):
        assert response.status_code == status and error(response)["code"] == code
        assert response.headers["cache-control"] == "no-store"
    [row] = await rows(db_session)
    assert row.status == "open"


async def test_an_unknown_status_filter_is_422(http: httpx.AsyncClient, imported: None) -> None:
    response = await admin_list(http, "?status=closed")
    assert response.status_code == 422


async def test_the_list_is_limited(http: httpx.AsyncClient, imported: None, db_session: AsyncSession) -> None:
    for qid in ("dub202526_1_01", "dub202526_1_03", "dub202526_1_04"):
        await post(http, question_id=qid)
    assert len((await admin_list(http, "?limit=2")).json()["items"]) == 2
    assert (await admin_list(http, "?limit=0")).status_code == 422
    assert await db_session.scalar(select(func.count()).select_from(QuestionReport)) == 3


# --- review round 1 ---------------------------------------------------------------------------------------------

# Conjuncts and vowel signs: few graphemes, many code points ("ক্ষ" is three code points, "ত্রি" four).
CONJUNCTS = "ক্ষত্রিয়"


async def test_the_note_limit_is_500_code_points_whatever_the_graphemes(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    long = (CONJUNCTS * 100)[:500]
    assert len(long) == 500
    assert (await post(http, note=long)).status_code == 201
    [row] = await rows(db_session)
    assert row.note == long
    over = await post(http, note=long + "ক")
    assert over.status_code == 422 and error(over)["code"] == "validation_error"


async def test_a_replaced_report_comes_back_to_the_top_of_the_staff_list(
    http: httpx.AsyncClient, imported: None
) -> None:
    first = (await post(http)).json()["report_id"]
    second = (await post(http, question_id="dub202526_1_03")).json()["report_id"]
    assert [i["report_id"] for i in (await admin_list(http)).json()["items"]] == [second, first]
    await post(http, reason="typo", note="Actually a typo.")
    items = (await admin_list(http)).json()["items"]
    assert [i["report_id"] for i in items] == [first, second]
    assert items[0]["updated_at"] > items[0]["created_at"] and items[0]["note"] == "Actually a typo."


async def test_a_learner_row_lost_to_a_delete_at_the_same_moment_is_tried_once_more(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    real = reports_repo.upsert_open
    calls = 0

    async def lost_once(session: AsyncSession, **kwargs: Any) -> tuple[uuid.UUID, Any, bool]:
        nonlocal calls
        calls += 1
        if calls == 1:
            raise IntegrityError("insert", {}, Exception("fk_question_report_uid_learner"))
        return await real(session, **kwargs)

    monkeypatch.setattr(reports_repo, "upsert_open", lost_once)
    assert (await post(http)).status_code == 201
    assert calls == 2 and len(await rows(db_session)) == 1


async def test_lost_twice_is_503_not_500(
    http: httpx.AsyncClient, imported: None, monkeypatch: pytest.MonkeyPatch
) -> None:
    async def always_lost(session: AsyncSession, **kwargs: Any) -> tuple[uuid.UUID, Any, bool]:
        raise IntegrityError("insert", {}, Exception("fk_question_report_uid_learner"))

    monkeypatch.setattr(reports_repo, "upsert_open", always_lost)
    response = await post(http)
    assert response.status_code == 503 and error(response)["code"] == "db_unavailable"


async def test_the_table_refuses_a_release_of_another_set(
    http: httpx.AsyncClient, imported: None, db_session: AsyncSession
) -> None:
    assert (await post(http)).status_code == 201  # makes the learner row
    release = await db_session.scalar(
        select(QuestionSetRelease.id).where(QuestionSetRelease.note_code == BN, QuestionSetRelease.release == RELEASE)
    )
    other_set = await db_session.scalar(select(QuestionSetRelease.note_code).where(QuestionSetRelease.note_code != BN))
    assert release is not None and other_set is not None
    with pytest.raises(IntegrityError, match="fk_question_report_release_id_question_set_release"):
        async with db_session.begin_nested():
            await db_session.execute(
                insert(QuestionReport).values(
                    uid=STUDENT["uid"], note_code=other_set, release_id=release, question_id=QID, reason="other"
                )
            )


NODE = shutil.which("node")
VIEW_HARNESS = Path(__file__).parent / "reports_view.js"
ADMIN_JS = Path(__file__).parents[3] / "app" / "modules" / "universities" / "admin_page" / "admin.js"


def test_the_admin_page_lists_reports_as_text_and_marks_one_done(tmp_path: Path) -> None:
    assert NODE is not None, "node is needed to run the admin page (Technical_Requirements §1)"
    item = {
        "note_code": BN, "release": RELEASE, "subject_id": "physics", "status": "open", "reporters": 2,
        "created_at": "2026-12-25T07:00:00Z", "updated_at": "2026-12-25T07:00:00Z",
        "done_by_username": None, "done_at": None,
    }  # fmt: skip
    reports = [
        {**item, "report_id": "r-1", "question_id": "q-1", "num": 1, "reason": "wrong_answer",
         "note": "<img src=x onerror=alert(1)> C, not B"},
        {**item, "report_id": "r-2", "question_id": "q-2", "num": 2, "reason": "image", "note": None},
    ]  # fmt: skip
    (tmp_path / "reports.json").write_text(json.dumps(reports), encoding="utf-8")
    run = subprocess.run(  # noqa: S603 - fixed arguments, test files only
        [NODE, str(VIEW_HARNESS), str(ADMIN_JS), str(tmp_path / "reports.json")],
        capture_output=True, text=True, timeout=60, check=True,
    )  # fmt: skip
    out = json.loads(run.stdout)
    auth = "Bearer test-admin-token"
    assert out["requests"] == [
        {"method": "GET", "url": "/api/v1/admin/reports?status=open&limit=500", "auth": auth},
        {"method": "POST", "url": "/api/v1/admin/reports/r-1/done", "auth": auth},
        {"method": "GET", "url": "/api/v1/admin/reports?status=open&limit=500", "auth": auth},
        {"method": "GET", "url": "/api/v1/admin/reports?status=done&limit=500", "auth": auth},
    ]
    assert out["open"]["heading"] == "Question reports (2)"
    first = out["open"]["cells"][0]
    assert first[1] == f"{BN}{RELEASE}" and first[2] == "Q1physics · q-1" and first[3] == "Wrong answer key"
    assert first[4] == "<img src=x onerror=alert(1)> C, not B" and first[5] == "2" and first[6] == "Mark done"
    assert out["open"]["cells"][1][3] == "Image or formula broken" and out["open"]["cells"][1][4] == "no note"
    assert out["noteNodes"][0] == ["Text_"], "a note is put on the page as text, never as HTML"
    assert out["afterDone"]["notice"] == f"Report on {BN} question 1 marked done."
    assert [c[2] for c in out["afterDone"]["cells"]] == ["Q2physics · q-2"]
    assert out["doneTab"]["heading"] == "Question reports (1)"
    assert out["doneTab"]["cells"][0][6].startswith("done ") and out["doneTab"]["cells"][0][6].endswith(
        " by test_admin"
    )


async def test_another_constraint_failing_is_not_retried(
    http: httpx.AsyncClient, imported: None, monkeypatch: pytest.MonkeyPatch
) -> None:
    calls = 0

    async def check_fails(session: AsyncSession, **kwargs: Any) -> tuple[uuid.UUID, Any, bool]:
        nonlocal calls
        calls += 1
        raise IntegrityError("insert", {}, Exception("ck_question_report_note_length"))

    monkeypatch.setattr(reports_repo, "upsert_open", check_fails)
    with pytest.raises(IntegrityError):  # the app answers it as 500 internal_error; this client re-raises it
        await post(http)
    assert calls == 1
