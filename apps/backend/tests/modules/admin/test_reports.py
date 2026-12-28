"""F084: question reports in the console. GET /api/v1/admin/reports/{id} gives one report with the question exactly as
imported in the release the student saw (its key included) and how the attempts of that release answered it; the
queue (GET /api/v1/admin/reports) and "mark done" (POST .../done) are F061's routes. Never who reported.

The paper is imported by the real importer from the recorded page (DU_B_2025-26); Campus365 /auth/me is mocked."""

import uuid
from collections.abc import AsyncIterator, Iterator
from datetime import UTC, datetime, timedelta
from decimal import Decimal
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import select, update
from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.importer.catalog import Catalog
from app.main import create_app
from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.content.models import QuestionSet, QuestionSetRelease
from app.modules.learners.models import Learner
from app.modules.reports import repo as reports_repo
from app.modules.reports.service import ReportedQuestionInvalidError, _question
from tests.importer.test_import_cli import CATALOG_FILE, run

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
BN = "DU_B_2025-26"
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_admin"}
EDITOR = {"uid": "00000000-0000-4000-8000-0000000000b1", "username": "test_editor"}
TOKENS = {"student-token": STUDENT, "admin-token": ADMIN, "editor-token": EDITOR}
AS_STUDENT = {"Authorization": "Bearer student-token"}
AS_ADMIN = {"Authorization": "Bearer admin-token"}
AS_EDITOR = {"Authorization": "Bearer editor-token"}
NOW = datetime(2026, 12, 25, 12, 0, tzinfo=UTC)
NOTE = "Option C is the right answer; the key says B."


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


@pytest.fixture
async def release(db_session: AsyncSession) -> QuestionSetRelease:
    """DU_B_2025-26 as the real importer stores it."""
    result = await run(db_session, Catalog.load(CATALOG_FILE))
    assert all(s.ok for s in result.sets), result.sets
    found = await db_session.scalar(select(QuestionSetRelease).where(QuestionSetRelease.note_code == BN))
    assert found is not None
    return found


def stored_question(release: QuestionSetRelease, num: int) -> dict[str, Any]:
    return next(q for q in release.bundle["questions"] if q["num"] == num)


async def report(http: httpx.AsyncClient, release: QuestionSetRelease, question_id: str) -> str:
    response = await http.post(
        "/api/v1/reports",
        headers=AS_STUDENT,
        json={"note_code": BN, "release": release.release, "question_id": question_id, "reason": "wrong_answer",
              "note": NOTE},
    )  # fmt: skip
    assert response.status_code == 201, response.text
    report_id: str = response.json()["report_id"]
    return report_id


async def attempt(
    db_session: AsyncSession, release_id: uuid.UUID, question_id: str, choice: str | None, outcome: str, uid: str
) -> None:
    attempt_id = uuid.uuid4()
    db_session.add(
        Attempt(
            attempt_id=attempt_id, uid=uid, note_code=BN, release_id=release_id, mode="mock",
            started_at=NOW - timedelta(minutes=30), submitted_at=NOW, time_taken_seconds=1800,
            mark=Decimal("1.00"), percent=Decimal("1.0"), scored_total=1,
            counts={"right": 0, "wrong": 0, "blank": 0, "bonus": 0, "held": 0}, by_subject={}, payload_hash="h",
        )
    )  # fmt: skip
    await db_session.flush()
    db_session.add(AttemptAnswer(attempt_id=attempt_id, question_id=question_id, choice=choice, outcome=outcome))
    await db_session.flush()


async def detail(http: httpx.AsyncClient, report_id: str, headers: dict[str, str] = AS_ADMIN) -> dict[str, Any]:
    response = await http.get(f"/api/v1/admin/reports/{report_id}", headers=headers)
    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"
    data: dict[str, Any] = response.json()
    return data


# --- the question as imported --------------------------------------------------------------------------------------


async def test_the_reported_question_is_shown_exactly_as_imported_with_its_key(
    http: httpx.AsyncClient, release: QuestionSetRelease
) -> None:
    q = stored_question(release, 1)
    report_id = await report(http, release, q["id"])
    data = await detail(http, report_id)

    assert data["report"]["report_id"] == report_id
    assert (data["report"]["note_code"], data["report"]["release"], data["report"]["num"]) == (BN, release.release, 1)
    assert (data["report"]["reason"], data["report"]["note"], data["report"]["status"]) == (
        "wrong_answer",
        NOTE,
        "open",
    )
    assert data["current_release"] == release.release
    shown = data["question"]
    assert shown["id"] == q["id"] and shown["num"] == 1 and shown["subject"] == q["subject"]
    assert shown["stem"] == q["stem"]  # html and latex_ok, character for character
    assert shown["svg"] == q["svg"]
    assert {o["letter"]: o["field"] for o in shown["options"]} == q["options"]
    assert [o["letter"] for o in shown["options"]] == ["A", "B", "C", "D"]
    assert shown["answer"] == q["answer"] and shown["answer"] in "ABCD"
    assert shown["explanation"] == q["explanation"]
    assert (shown["held"], shown["bonus_reason"]) == (q["held"], q["bonus_reason"])
    assert shown["bonus"] == (q["bonus_reason"] is not None and not q["held"])


async def test_counts_how_the_attempts_of_that_release_answered_it(
    http: httpx.AsyncClient, db_session: AsyncSession, release: QuestionSetRelease
) -> None:
    q = stored_question(release, 3)
    key = q["answer"]
    assert key in ("A", "B", "C", "D")
    other = next(c for c in "ABCD" if c != key)
    report_id = await report(http, release, q["id"])
    for i, (choice, outcome) in enumerate([(key, "right"), (key, "right"), (other, "wrong"), (None, "blank")]):
        uid = f"learner-{i}"
        db_session.add(Learner(uid=uid, username=None, first_seen_at=NOW, last_seen_at=NOW))
        await db_session.flush()
        await attempt(db_session, release.id, q["id"], choice, outcome, uid)
    # another question of the same attempts' release, and the same question id in a later release: not counted
    await attempt(db_session, release.id, stored_question(release, 4)["id"], key, "right", "learner-0")
    later = QuestionSetRelease(
        note_code=BN, release="r-later", source_hash="later", duration_min=release.duration_min,
        negative_marking=release.negative_marking, total_questions=release.total_questions, bundle=release.bundle,
    )  # fmt: skip
    db_session.add(later)
    await db_session.flush()
    await attempt(db_session, later.id, q["id"], other, "wrong", "learner-1")

    answers = (await detail(http, report_id))["answers"]
    picked = dict.fromkeys("ABCD", 0) | {key: 2, other: 1}
    assert answers == {"attempts": 4, "picked": picked, "blank": 1, "right": 2, "wrong": 1}


async def test_a_question_without_a_key_shows_why(http: httpx.AsyncClient, release: QuestionSetRelease) -> None:
    q = stored_question(release, 2)  # held or bonus in the recorded paper: no key (D-018)
    assert q["answer"] is None
    shown = (await detail(http, await report(http, release, q["id"])))["question"]
    assert shown["answer"] is None
    assert (shown["held"], shown["bonus_reason"]) == (q["held"], q["bonus_reason"])
    assert shown["bonus"] == (q["bonus_reason"] is not None and not q["held"])
    assert shown["held"] or shown["bonus"]


async def test_no_attempts_yet_gives_zeros(http: httpx.AsyncClient, release: QuestionSetRelease) -> None:
    report_id = await report(http, release, stored_question(release, 1)["id"])
    answers = (await detail(http, report_id))["answers"]
    assert answers == {"attempts": 0, "picked": dict.fromkeys("ABCD", 0), "blank": 0, "right": 0, "wrong": 0}


async def test_after_a_correction_it_still_shows_the_release_the_student_saw(
    http: httpx.AsyncClient, db_session: AsyncSession, release: QuestionSetRelease
) -> None:
    q = stored_question(release, 1)
    report_id = await report(http, release, q["id"])
    db_session.add(
        QuestionSetRelease(
            note_code=BN, release="r-corrected", source_hash="corrected", duration_min=release.duration_min,
            negative_marking=release.negative_marking, total_questions=release.total_questions, bundle={},
        )
    )  # fmt: skip
    await db_session.flush()
    await db_session.execute(
        update(QuestionSet).where(QuestionSet.note_code == BN).values(current_release="r-corrected")
    )
    data = await detail(http, report_id)
    assert (data["report"]["release"], data["current_release"]) == (release.release, "r-corrected")
    assert data["question"]["stem"] == q["stem"]


async def test_never_says_who_reported(http: httpx.AsyncClient, release: QuestionSetRelease) -> None:
    report_id = await report(http, release, stored_question(release, 1)["id"])
    response = await http.get(f"/api/v1/admin/reports/{report_id}", headers=AS_ADMIN)
    assert STUDENT["uid"] not in response.text and STUDENT["username"] not in response.text
    assert "uid" not in response.json()["report"]


async def test_marking_done_shows_who_closed_it(http: httpx.AsyncClient, release: QuestionSetRelease) -> None:
    report_id = await report(http, release, stored_question(release, 1)["id"])
    done = await http.post(f"/api/v1/admin/reports/{report_id}/done", headers=AS_ADMIN)
    assert done.status_code == 204
    data = await detail(http, report_id)
    assert (data["report"]["status"], data["report"]["done_by_username"]) == ("done", ADMIN["username"])
    assert data["report"]["done_at"] is not None


# --- every field of the bundle, held over bonus, and stored data that doesn't match ------------------------------

RICH = {"html": "<p>x <tex>a^2</tex></p>", "latex_ok": True}
FULL = {
    "id": "q7", "num": 7, "subject": "physics", "stem": {"html": "<p>Stem</p>", "latex_ok": False},
    "options": {c: {"html": f"<b>{c}</b>", "latex_ok": c != "D"} for c in "ABCD"},
    "answer": None, "explanation": RICH, "svg": "<svg><circle r=\"2\"/></svg>", "held": False,
    "bonus_reason": "Two options are right as printed",
}  # fmt: skip


def test_every_bundle_field_is_passed_through_unchanged() -> None:
    q = _question(FULL)
    assert (q.id, q.num, q.subject, q.svg, q.answer) == ("q7", 7, "physics", FULL["svg"], None)
    assert q.stem.model_dump() == {"html": "<p>Stem</p>", "latex_ok": False}
    assert [(o.letter, o.field.model_dump()) for o in q.options] == [
        (c, {"html": f"<b>{c}</b>", "latex_ok": c != "D"}) for c in "ABCD"
    ]
    assert q.explanation is not None and q.explanation.model_dump() == RICH
    assert (q.held, q.bonus, q.bonus_reason) == (False, True, "Two options are right as printed")


def test_held_wins_over_bonus() -> None:
    q = _question({**FULL, "held": True})
    assert (q.held, q.bonus, q.bonus_reason) == (True, False, "Two options are right as printed")


@pytest.mark.parametrize(
    "broken",
    [
        {**FULL, "answer": "E"},  # not a choice
        {**FULL, "answer": None, "bonus_reason": None},  # no key, neither held nor bonus (D-018)
        {**FULL, "options": {c: RICH for c in "ABC"}},  # an option missing
        {**FULL, "stem": {"html": "x"}},  # latex_ok missing
        {**FULL, "num": 0},
        {**FULL, "extra": 1},
        {k: v for k, v in FULL.items() if k != "id"},
    ],
)
def test_a_stored_question_that_doesnt_match_the_bundle_schema_is_an_error_not_a_guess(broken: dict[str, Any]) -> None:
    with pytest.raises(ReportedQuestionInvalidError):
        _question(broken)


async def test_a_question_missing_from_its_release_is_a_500_not_a_guess(
    http: httpx.AsyncClient, db_session: AsyncSession, release: QuestionSetRelease, monkeypatch: pytest.MonkeyPatch
) -> None:
    report_id = await report(http, release, stored_question(release, 1)["id"])

    async def other_bundle(session: AsyncSession, release_id: uuid.UUID) -> dict[str, Any]:
        return {"questions": [FULL]}  # the release's bundle without the reported question

    monkeypatch.setattr(reports_repo, "release_bundle", other_bundle)
    response = await http.get(f"/api/v1/admin/reports/{report_id}", headers=AS_ADMIN)
    assert response.status_code == 500
    assert response.json()["error"]["code"] == "reported_question_missing"


async def test_the_database_down_is_503(
    http: httpx.AsyncClient, release: QuestionSetRelease, monkeypatch: pytest.MonkeyPatch
) -> None:
    report_id = await report(http, release, stored_question(release, 1)["id"])

    async def down(*args: Any) -> None:
        raise OperationalError("select", {}, Exception("connection refused"))

    monkeypatch.setattr(reports_repo, "one", down)
    response = await http.get(f"/api/v1/admin/reports/{report_id}", headers=AS_ADMIN)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "db_unavailable"


# --- who may look ----------------------------------------------------------------------------------------------------


async def test_a_console_admin_and_a_guide_editor_may_look_a_student_may_not(
    http: httpx.AsyncClient, release: QuestionSetRelease
) -> None:
    report_id = await report(http, release, stored_question(release, 1)["id"])
    await detail(http, report_id, AS_ADMIN)
    await detail(http, report_id, AS_EDITOR)  # report staff are GUIDE_ADMIN_UIDS with ADMIN_UIDS (Q-39)
    refused = await http.get(f"/api/v1/admin/reports/{report_id}", headers=AS_STUDENT)
    assert refused.status_code == 403
    assert (await http.get(f"/api/v1/admin/reports/{report_id}")).status_code == 401


async def test_campus365_down_is_503(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    c365.get(ME).mock(side_effect=httpx.ConnectTimeout("timeout"))
    assert (await http.get(f"/api/v1/admin/reports/{uuid.uuid4()}", headers=AS_ADMIN)).status_code == 503


async def test_an_unknown_report_is_404_and_a_bad_id_422(http: httpx.AsyncClient) -> None:
    response = await http.get(f"/api/v1/admin/reports/{uuid.uuid4()}", headers=AS_ADMIN)
    assert response.status_code == 404
    assert response.json()["error"]["code"] == "report_not_found"
    assert (await http.get("/api/v1/admin/reports/nope", headers=AS_ADMIN)).status_code == 422


def test_a_report_is_never_edited_here(app: FastAPI) -> None:
    paths = {p: set(ops) for p, ops in app.openapi()["paths"].items() if p.startswith("/api/v1/admin/reports")}
    assert paths == {
        "/api/v1/admin/reports": {"get"},
        "/api/v1/admin/reports/{report_id}": {"get"},
        "/api/v1/admin/reports/{report_id}/done": {"post"},  # the only change: open → done
    }


def test_a_five_option_question_lists_e_and_counts_it(release: QuestionSetRelease) -> None:
    # F105: option E and its count appear only on a five-option question
    from app.modules.reports.service import _counts

    entry = dict(stored_question(release, 3))
    entry["options"] = {**entry["options"], "E": {"html": "a fifth option", "latex_ok": True}}
    shown = _question(entry)
    assert [o.letter for o in shown.options] == ["A", "B", "C", "D", "E"]
    counts = _counts([("E", "wrong", 3), ("A", "right", 1), (None, "blank", 1)], [o.letter for o in shown.options])
    assert counts.picked == {"A": 1, "B": 0, "C": 0, "D": 0, "E": 3}
    four = _question(stored_question(release, 3))
    assert [o.letter for o in four.options] == ["A", "B", "C", "D"]
    assert _counts([("A", "right", 1)], [o.letter for o in four.options]).picked == dict.fromkeys("ABCD", 0) | {"A": 1}


def test_a_question_not_scored_shows_as_held(release: QuestionSetRelease) -> None:
    # F106: the admin sees it as course-service grades it (held), whatever the source's flag
    entry = {**stored_question(release, 3), "not_scored": "figure_missing"}
    assert entry["held"] is False
    shown = _question(entry)
    assert (shown.held, shown.bonus) == (True, False)
