"""F085: students in the console. GET /api/v1/admin/students (search by username), GET .../students/{uid} (courses with
the progress the student's app shows, latest attempts, reports and ranked mocks), POST .../students/{uid}/deletion
(the same data as DELETE /api/v1/me, confirmed by typing the username, recorded with who and when) and
GET .../deletions. Console admins only.

Attempts go in through the real POST /api/v1/attempts on the imported DU_B paper; Campus365 /auth/me is mocked."""

# ruff: noqa: F401, F811  -- the attempts tests' fixtures (catalog, imported, logs) are imported and used by name

import io
import uuid
from collections.abc import AsyncIterator, Iterator
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import func, select, update
from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.main import create_app
from app.modules.admin import students_repo
from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.auth.service import uid_hash
from app.modules.content.models import QuestionSetRelease
from app.modules.corrections.models import AttemptCorrection
from app.modules.learners.models import Learner, LearnerDeletion
from app.modules.privacy import repo as privacy_repo
from app.modules.ranked.models import RankedAttempt
from app.modules.reports.models import QuestionReport
from tests.modules.attempts.test_attempts import BN, catalog, imported, logs, post

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_Student"}
OTHER = {"uid": "00000000-0000-4000-8000-000000000002", "username": "other_100%"}
NAMELESS = {"uid": "00000000-0000-4000-8000-000000000003", "username": "nameless"}
ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_admin"}
EDITOR = {"uid": "00000000-0000-4000-8000-0000000000b1", "username": "test_editor"}
TOKENS = {
    "student-token": STUDENT,
    "other-token": OTHER,
    "nameless-token": NAMELESS,
    "admin-token": ADMIN,
    "editor-token": EDITOR,
}
AS_STUDENT = {"Authorization": "Bearer student-token"}
AS_OTHER = {"Authorization": "Bearer other-token"}
AS_NAMELESS = {"Authorization": "Bearer nameless-token"}
AS_ADMIN = {"Authorization": "Bearer admin-token"}
AS_EDITOR = {"Authorization": "Bearer editor-token"}
STUDENTS = "/api/v1/admin/students"
DELETIONS = "/api/v1/admin/deletions"
UID = STUDENT["uid"]


def deletion(uid: str) -> str:
    return f"{STUDENTS}/{uid}/deletion"


def _me(request: httpx.Request) -> httpx.Response:
    user = TOKENS.get(request.headers.get("authorization", "").removeprefix("Bearer "))
    return httpx.Response(200, json=user) if user else httpx.Response(401, json={"message": "Unauthenticated"})


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    settings = Settings(
        _env_file=None, app_env="ci", c365_api_base=C365, admin_uids=ADMIN["uid"], guide_admin_uids=EDITOR["uid"]
    )
    application = create_app(settings)

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    return application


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


async def submit(http: httpx.AsyncClient, headers: dict[str, str], n: int, **changes: Any) -> uuid.UUID:
    attempt_id = uuid.UUID(int=n)
    response = await post(http, headers, attempt_id=str(attempt_id), **changes)
    assert response.status_code in (200, 201), response.text
    return attempt_id


async def seen(session: AsyncSession, uid: str, at: datetime) -> None:
    await session.execute(update(Learner).where(Learner.uid == uid).values(last_seen_at=at))
    await session.commit()


async def release_id(session: AsyncSession) -> uuid.UUID:
    found = await session.scalar(select(QuestionSetRelease.id).where(QuestionSetRelease.note_code == BN))
    assert found is not None
    return found


async def report_and_rank(session: AsyncSession, uid: str, n: int) -> None:
    """A question report and a ranked mock of [uid] (rows as their own routes store them)."""
    release = await release_id(session)
    start = datetime(2026, 12, 24, 9, 0, tzinfo=UTC)
    session.add(QuestionReport(uid=uid, note_code=BN, release_id=release, question_id="dub202526_1_01", reason="typo"))
    session.add(
        RankedAttempt(
            attempt_id=uuid.UUID(int=1000 + n),
            uid=uid,
            note_code=BN,
            release_id=release,
            started_at=start,
            ends_at=start + timedelta(hours=1),
            upload_by=start + timedelta(hours=25),
        )
    )
    await session.commit()


async def correct(session: AsyncSession, attempt_id: uuid.UUID) -> None:
    releases = list((await session.scalars(select(QuestionSetRelease.id).limit(2))).all())
    session.add(
        AttemptCorrection(
            attempt_id=attempt_id, from_release_id=releases[0], to_release_id=releases[1], corrected_question_ids=[]
        )
    )
    await session.commit()


async def count(session: AsyncSession, model: Any, uid: str) -> int:
    session.expunge_all()
    if model is AttemptAnswer:
        stmt = select(func.count()).select_from(AttemptAnswer).join(Attempt).where(Attempt.uid == uid)
    elif model is AttemptCorrection:
        stmt = select(func.count()).select_from(AttemptCorrection).join(Attempt).where(Attempt.uid == uid)
    else:
        stmt = select(func.count()).select_from(model).where(model.uid == uid)
    return int(await session.scalar(stmt) or 0)


async def everything(session: AsyncSession, uid: str) -> dict[str, int]:
    models = (Learner, Attempt, AttemptAnswer, AttemptCorrection, QuestionReport, RankedAttempt)
    return {m.__name__: await count(session, m, uid) for m in models}


@pytest.fixture
async def students(http: httpx.AsyncClient, db_session: AsyncSession, imported: None) -> dict[str, uuid.UUID]:
    """STUDENT: 2 mocks (one re-graded) and a practice, a report and a ranked mock; OTHER: 1 drill; the guide editor
    also took a mock (staff). STUDENT seen last."""
    ids = {
        "mock1": await submit(http, AS_STUDENT, 1),
        "mock2": await submit(http, AS_STUDENT, 2, submitted_at="2026-12-23T09:50:00Z"),
        "practice": await submit(http, AS_STUDENT, 3, mode="practice", submitted_at="2026-12-23T09:20:00Z"),
        "drill": await submit(http, AS_OTHER, 4, mode="drill"),
        "staff": await submit(http, AS_EDITOR, 5),
    }
    await correct(db_session, ids["mock1"])
    await report_and_rank(db_session, UID, 1)
    await seen(db_session, OTHER["uid"], datetime(2026, 12, 24, tzinfo=UTC))
    await seen(db_session, UID, datetime(2026, 12, 25, tzinfo=UTC))
    return ids


# --- who may ---------------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("method", "path"),
    [("GET", STUDENTS), ("GET", f"{STUDENTS}/{UID}"), ("POST", deletion(UID)), ("GET", DELETIONS)],
)
async def test_console_admins_only(
    http: httpx.AsyncClient, students: dict[str, uuid.UUID], method: str, path: str
) -> None:
    body = {"confirm": STUDENT["username"]} if method == "POST" else None
    assert (await http.request(method, path, json=body)).status_code == 401
    bad = await http.request(method, path, json=body, headers={"Authorization": "Bearer unknown"})
    assert bad.status_code == 401
    for headers in (AS_STUDENT, AS_EDITOR):  # a guide editor isn't a console admin (D-068)
        response = await http.request(method, path, json=body, headers=headers)
        assert response.status_code == 403, (path, headers)
        assert response.json()["error"]["code"] == "not_admin"


async def test_refused_deletion_deletes_nothing(
    http: httpx.AsyncClient, db_session: AsyncSession, students: dict[str, uuid.UUID]
) -> None:
    before = await everything(db_session, UID)
    for headers in ({}, AS_STUDENT, AS_EDITOR):
        assert (await http.post(deletion(UID), json={"confirm": STUDENT["username"]}, headers=headers)).status_code in (
            401,
            403,
        )
    assert await everything(db_session, UID) == before
    assert await db_session.scalar(select(func.count()).select_from(LearnerDeletion)) == 0


async def test_campus365_down_is_503(
    http: httpx.AsyncClient, c365: respx.MockRouter, students: dict[str, uuid.UUID]
) -> None:
    c365.get(ME).mock(side_effect=httpx.ConnectTimeout("timeout"))
    response = await http.get(STUDENTS, headers=AS_ADMIN)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "identity_unavailable"


# --- the list ---------------------------------------------------------------------------------------------------


async def test_lists_students_last_seen_first_with_modes_and_courses_and_no_staff(
    http: httpx.AsyncClient, students: dict[str, uuid.UUID]
) -> None:
    response = await http.get(STUDENTS, headers=AS_ADMIN)

    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"
    page = response.json()
    assert (page["page"], page["per_page"], page["total"]) == (1, 20, 2)
    first, second = page["items"]
    assert first == {
        "uid": UID,
        "username": "test_Student",
        "first_seen_at": first["first_seen_at"],
        "last_seen_at": "2026-12-25T00:00:00Z",
        "attempts": {"mock": 2, "practice": 1, "drill": 0, "ranked": 0},
        "courses": [{"id": "DU-B-bn", "title": first["courses"][0]["title"]}],
    }
    assert set(first["courses"][0]["title"]) == {"en", "bn"}
    assert second["uid"] == OTHER["uid"]
    assert second["attempts"] == {"mock": 0, "practice": 0, "drill": 1, "ranked": 0}
    assert EDITOR["uid"] not in {item["uid"] for item in page["items"]}  # staff: as in the overview's count


async def test_no_email_name_or_phone_anywhere(http: httpx.AsyncClient, students: dict[str, uuid.UUID]) -> None:
    for path in (STUDENTS, f"{STUDENTS}/{UID}"):
        text = (await http.get(path, headers=AS_ADMIN)).text.lower()
        for word in ("email", "phone", "first_name", "last_name", "password", "token"):
            assert word not in text, (path, word)


@pytest.mark.parametrize(
    ("q", "found"),
    [
        ("student", [UID]),  # any case
        ("TEST_s", [UID]),
        ("_", [UID, OTHER["uid"]]),  # literal underscore, both usernames have one
        ("100%", [OTHER["uid"]]),  # literal percent
        ("%", [OTHER["uid"]]),
        ("0000-4000", []),  # part of a uid is not a match
        (OTHER["uid"], [OTHER["uid"]]),  # a whole uid is
        ("  student  ", [UID]),
        ("nobody", []),
        ("test_editor", []),  # staff stay out of search too
    ],
)
async def test_search_by_username(
    http: httpx.AsyncClient, students: dict[str, uuid.UUID], q: str, found: list[str]
) -> None:
    page = (await http.get(STUDENTS, params={"q": q}, headers=AS_ADMIN)).json()
    assert [item["uid"] for item in page["items"]] == found
    assert page["total"] == len(found)


async def test_pages(http: httpx.AsyncClient, students: dict[str, uuid.UUID]) -> None:
    one = (await http.get(STUDENTS, params={"per_page": 1}, headers=AS_ADMIN)).json()
    two = (await http.get(STUDENTS, params={"per_page": 1, "page": 2}, headers=AS_ADMIN)).json()
    three = (await http.get(STUDENTS, params={"per_page": 1, "page": 3}, headers=AS_ADMIN)).json()
    assert [i["uid"] for i in one["items"]] == [UID]
    assert [i["uid"] for i in two["items"]] == [OTHER["uid"]]
    assert three["items"] == [] and three["total"] == 2


@pytest.mark.parametrize("params", [{"page": 0}, {"per_page": 0}, {"per_page": 101}, {"q": "x" * 101}, {"page": "one"}])
async def test_bad_query_is_422(
    http: httpx.AsyncClient, students: dict[str, uuid.UUID], params: dict[str, Any]
) -> None:
    assert (await http.get(STUDENTS, params=params, headers=AS_ADMIN)).status_code == 422


async def test_no_students_is_an_empty_page(http: httpx.AsyncClient, imported: None) -> None:
    page = (await http.get(STUDENTS, headers=AS_ADMIN)).json()
    assert page == {"items": [], "page": 1, "per_page": 20, "total": 0}


# --- one student -------------------------------------------------------------------------------------------------


async def test_detail_shows_the_progress_the_students_app_shows(
    http: httpx.AsyncClient, students: dict[str, uuid.UUID]
) -> None:
    detail = (await http.get(f"{STUDENTS}/{UID}", headers=AS_ADMIN)).json()
    own = (await http.get("/api/v1/me/progress", params={"course_id": "DU-B-bn"}, headers=AS_STUDENT)).json()

    assert detail["uid"] == UID and detail["username"] == "test_Student"
    assert detail["staff"] is False
    assert detail["attempts"] == {"mock": 2, "practice": 1, "drill": 0, "ranked": 0}
    (course,) = detail["courses"]
    assert course["course"]["id"] == "DU-B-bn"
    assert course["progress"] == own
    assert detail["reports"] == {"open": 1, "total": 1}
    assert detail["ranked"] == 1


async def test_detail_lists_latest_attempts_with_marks_counts_and_regrades(
    http: httpx.AsyncClient, db_session: AsyncSession, students: dict[str, uuid.UUID]
) -> None:
    detail = (await http.get(f"{STUDENTS}/{UID}", headers=AS_ADMIN)).json()
    recent = detail["recent_attempts"]

    assert [a["attempt_id"] for a in recent] == [
        str(students["mock2"]),
        str(students["mock1"]),
        str(students["practice"]),
    ]
    by_id = {a["attempt_id"]: a for a in recent}
    for attempt in (await db_session.scalars(select(Attempt).where(Attempt.uid == UID))).all():
        shown = by_id[str(attempt.attempt_id)]
        assert shown["mode"] == attempt.mode
        assert shown["mark"] == (None if attempt.mark is None else format(attempt.mark, "f"))
        assert shown["percent"] == (None if attempt.percent is None else format(attempt.percent, "f"))
        assert shown["counts"] == {k: attempt.counts[k] for k in ("right", "wrong", "blank", "bonus", "held")}
        assert shown["note_code"] == BN and shown["course_id"] == "DU-B-bn"
    assert by_id[str(students["mock1"])]["corrected"] is True
    assert by_id[str(students["mock2"])]["corrected"] is False
    assert by_id[str(students["practice"])]["mark"] is None


async def test_detail_keeps_at_most_20_attempts(http: httpx.AsyncClient, imported: None) -> None:
    for n in range(1, 23):
        await submit(http, AS_STUDENT, n, mode="practice", submitted_at=f"2026-12-23T09:{n + 10:02d}:00Z")
    detail = (await http.get(f"{STUDENTS}/{UID}", headers=AS_ADMIN)).json()
    assert len(detail["recent_attempts"]) == 20
    assert detail["recent_attempts"][0]["attempt_id"] == str(uuid.UUID(int=22))
    assert detail["attempts"]["practice"] == 22


async def test_detail_of_staff_is_marked(http: httpx.AsyncClient, students: dict[str, uuid.UUID]) -> None:
    detail = (await http.get(f"{STUDENTS}/{EDITOR['uid']}", headers=AS_ADMIN)).json()
    assert detail["staff"] is True


async def test_detail_of_a_course_no_longer_offered_has_no_progress(
    http: httpx.AsyncClient, db_session: AsyncSession, students: dict[str, uuid.UUID]
) -> None:
    from app.modules.courses.models import Course

    await db_session.execute(update(Course).where(Course.id == "DU-B-bn").values(is_active=False))
    await db_session.commit()
    detail = (await http.get(f"{STUDENTS}/{UID}", headers=AS_ADMIN)).json()
    assert detail["courses"][0]["progress"] is None
    assert len(detail["recent_attempts"]) == 3


async def test_unknown_student_is_404(http: httpx.AsyncClient, students: dict[str, uuid.UUID]) -> None:
    response = await http.get(f"{STUDENTS}/nobody", headers=AS_ADMIN)
    assert response.status_code == 404
    assert response.json()["error"]["code"] == "student_not_found"


# --- deleting a student's course data ----------------------------------------------------------------------------


async def test_deletion_removes_what_delete_me_removes_and_records_who_and_when(
    http: httpx.AsyncClient, db_session: AsyncSession, students: dict[str, uuid.UUID], logs: io.StringIO
) -> None:
    other_before = await everything(db_session, OTHER["uid"])
    before = await everything(db_session, UID)
    assert before["AttemptAnswer"] > 0  # answers really exist, so "deleted" below means something
    assert {k: v for k, v in before.items() if k != "AttemptAnswer"} == {
        "Learner": 1,
        "Attempt": 3,
        "AttemptCorrection": 1,
        "QuestionReport": 1,
        "RankedAttempt": 1,
    }

    response = await http.post(deletion(UID), json={"confirm": "test_Student"}, headers=AS_ADMIN)

    assert response.status_code == 201, response.text
    record = response.json()
    assert record == {
        "id": record["id"],
        "uid_hash": uid_hash(UID),
        "by_uid": ADMIN["uid"],
        "by_username": "test_admin",
        "at": record["at"],
        "attempts": 3,
        "reports": 1,
        "ranked": 1,
    }
    assert all(n == 0 for n in (await everything(db_session, UID)).values())
    assert await everything(db_session, OTHER["uid"]) == other_before  # another student's data stays
    stored = (await db_session.scalars(select(LearnerDeletion))).one()
    assert (stored.uid_hash, stored.by_uid, stored.attempts) == (uid_hash(UID), ADMIN["uid"], 3)
    assert "test_Student" not in str(vars(stored)) and UID not in str(vars(stored))  # the student isn't kept
    # gone from the console too
    assert (await http.get(f"{STUDENTS}/{UID}", headers=AS_ADMIN)).status_code == 404
    assert UID not in (await http.get(STUDENTS, headers=AS_ADMIN)).text
    # the log has hashes and counts only
    text = logs.getvalue()
    assert "admin_course_data_deleted" in text and uid_hash(UID) in text
    for secret in (UID, "test_Student", ADMIN["uid"], "admin-token"):
        assert secret not in text


async def test_listed_in_deletions_newest_first(http: httpx.AsyncClient, students: dict[str, uuid.UUID]) -> None:
    assert (
        await http.post(deletion(OTHER["uid"]), json={"confirm": "other_100%"}, headers=AS_ADMIN)
    ).status_code == 201
    assert (await http.post(deletion(UID), json={"confirm": "test_Student"}, headers=AS_ADMIN)).status_code == 201

    page = (await http.get(DELETIONS, headers=AS_ADMIN)).json()

    assert page["total"] == 2 and (page["page"], page["per_page"]) == (1, 20)
    assert {i["uid_hash"] for i in page["items"]} == {uid_hash(UID), uid_hash(OTHER["uid"])}
    assert page["items"][0]["at"] >= page["items"][1]["at"]
    assert [i["attempts"] for i in page["items"] if i["uid_hash"] == uid_hash(OTHER["uid"])] == [1]
    one = (await http.get(DELETIONS, params={"per_page": 1, "page": 2}, headers=AS_ADMIN)).json()
    assert len(one["items"]) == 1 and one["total"] == 2


@pytest.mark.parametrize("confirm", ["test_student", "test_Student ", "TEST_STUDENT", UID, "other_100%"])
async def test_wrong_confirmation_is_422_and_deletes_nothing(
    http: httpx.AsyncClient, db_session: AsyncSession, students: dict[str, uuid.UUID], confirm: str
) -> None:
    before = await everything(db_session, UID)
    response = await http.post(deletion(UID), json={"confirm": confirm}, headers=AS_ADMIN)
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "confirmation_mismatch"
    assert await everything(db_session, UID) == before
    assert await db_session.scalar(select(func.count()).select_from(LearnerDeletion)) == 0


@pytest.mark.parametrize("body", [{}, {"confirm": ""}, {"confirm": "test_Student", "uid": UID}, {"username": "x"}])
async def test_bad_body_is_422(
    http: httpx.AsyncClient, db_session: AsyncSession, students: dict[str, uuid.UUID], body: dict[str, Any]
) -> None:
    before = await everything(db_session, UID)
    assert (await http.post(deletion(UID), json=body, headers=AS_ADMIN)).status_code == 422
    assert await everything(db_session, UID) == before


async def test_a_student_without_a_username_is_confirmed_by_uid(
    http: httpx.AsyncClient, db_session: AsyncSession, imported: None
) -> None:
    await submit(http, AS_NAMELESS, 9)
    # a learner row without a username (Learner.username is nullable; Campus365 itself always sends one)
    await db_session.execute(update(Learner).where(Learner.uid == NAMELESS["uid"]).values(username=None))
    await db_session.commit()
    listed = (await http.get(STUDENTS, params={"q": NAMELESS["uid"]}, headers=AS_ADMIN)).json()
    assert listed["items"][0]["username"] is None
    assert (
        await http.post(deletion(NAMELESS["uid"]), json={"confirm": "nameless"}, headers=AS_ADMIN)
    ).status_code == 422
    response = await http.post(deletion(NAMELESS["uid"]), json={"confirm": NAMELESS["uid"]}, headers=AS_ADMIN)
    assert response.status_code == 201
    assert await count(db_session, Learner, NAMELESS["uid"]) == 0


async def test_unknown_student_deletion_is_404_and_not_recorded(
    http: httpx.AsyncClient, db_session: AsyncSession, students: dict[str, uuid.UUID]
) -> None:
    assert (await http.post(deletion(UID), json={"confirm": "test_Student"}, headers=AS_ADMIN)).status_code == 201
    again = await http.post(deletion(UID), json={"confirm": "test_Student"}, headers=AS_ADMIN)
    assert again.status_code == 404
    assert again.json()["error"]["code"] == "student_not_found"
    assert await db_session.scalar(select(func.count()).select_from(LearnerDeletion)) == 1


async def test_database_failure_mid_delete_is_503_and_deletes_nothing(
    http: httpx.AsyncClient,
    db_session: AsyncSession,
    students: dict[str, uuid.UUID],
    monkeypatch: pytest.MonkeyPatch,
    logs: io.StringIO,
) -> None:
    before = await everything(db_session, UID)
    real = privacy_repo.delete_attempts

    async def then_fail(session: AsyncSession, uid: str) -> int:
        await real(session, uid)
        raise OperationalError("DELETE", {}, Exception("connection lost"))

    monkeypatch.setattr(privacy_repo, "delete_attempts", then_fail)
    response = await http.post(deletion(UID), json={"confirm": "test_Student"}, headers=AS_ADMIN)

    assert response.status_code == 503
    assert response.json()["error"]["code"] == "db_unavailable"
    assert await everything(db_session, UID) == before
    assert await db_session.scalar(select(func.count()).select_from(LearnerDeletion)) == 0
    assert UID not in logs.getvalue()


@pytest.mark.parametrize(
    ("path", "broken"),
    [(STUDENTS, "students"), (f"{STUDENTS}/{UID}", "learner"), (DELETIONS, "deletions")],
)
async def test_database_down_on_the_read_routes_is_503(
    http: httpx.AsyncClient,
    students: dict[str, uuid.UUID],
    monkeypatch: pytest.MonkeyPatch,
    path: str,
    broken: str,
) -> None:
    async def down(*_args: Any, **_kwargs: Any) -> Any:
        raise OperationalError("SELECT", {}, Exception("connection lost"))

    monkeypatch.setattr(students_repo, broken, down)
    response = await http.get(path, headers=AS_ADMIN)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "db_unavailable"


async def test_after_deletion_the_student_can_start_again(
    http: httpx.AsyncClient, db_session: AsyncSession, students: dict[str, uuid.UUID]
) -> None:
    """Identity stays with Campus365: the next attempt brings a fresh learner row back (as after DELETE /me)."""
    assert (await http.post(deletion(UID), json={"confirm": "test_Student"}, headers=AS_ADMIN)).status_code == 201
    await submit(http, AS_STUDENT, 50)
    assert await count(db_session, Attempt, UID) == 1
    assert await count(db_session, Learner, UID) == 1


async def test_only_these_routes_and_methods(app: FastAPI) -> None:
    paths = app.openapi()["paths"]
    assert set(paths[STUDENTS]) == {"get"}
    assert set(paths[f"{STUDENTS}/{{uid}}"]) == {"get"}
    assert set(paths[f"{STUDENTS}/{{uid}}/deletion"]) == {"post"}
    assert set(paths[DELETIONS]) == {"get"}
