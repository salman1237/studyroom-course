"""F050 (FR-4.8, Q-23, D-060): ranked mocks. A ranked-only paper is started on the server (POST /ranked/{nc}/start:
its clock times it), served without answers (also by GET /sets/{nc}/bundle), graded only on the server
(POST /ranked/{nc}/submit), and its answers released in the submit's answer. Ranked (`on_time`) only if handed in by
the end (a minute's slack) and received within the grace window; a late one is still graded.

The paper is imported by the real importer from the recorded page (DU_B_2025-26); the test app lists it as ranked.
Expected marks come from the grading engine on the committed bundle, never typed by hand. Campus365 /auth/me is mocked
with respx (two learners by token)."""

import io
import json
import uuid
from collections.abc import AsyncIterator, Iterator
from datetime import UTC, datetime, timedelta
from decimal import Decimal
from pathlib import Path
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.core.logging import configure_logging
from app.domain.grading import GradedQuestion, grade, load_rules
from app.domain.ranked import RankedListError, RankedSets, load_ranked, withhold_answers
from app.importer.catalog import Catalog
from app.importer.paths import bundles_dir, content_dir
from app.main import RANKED_SETS, create_app
from app.modules.attempts.models import Attempt
from app.modules.content.models import QuestionSet
from app.modules.ranked.models import RankedAttempt
from tests.importer.test_import_cli import CATALOG_FILE, run

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
UID = "00000000-0000-4000-8000-000000000001"
OTHER_UID = "00000000-0000-4000-8000-000000000002"
AUTH = {"Authorization": "Bearer test-token"}
OTHER = {"Authorization": "Bearer other-token"}
BN, RELEASE = "DU_B_2025-26", "v1-2026-12-14"
START, SUBMIT = f"/api/v1/ranked/{BN}/start", f"/api/v1/ranked/{BN}/submit"
BUNDLE = f"/api/v1/sets/{BN}/bundle"
RULES = load_rules(content_dir() / "grading" / "rules.json")
GRACE = timedelta(hours=24)


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    application = create_app(Settings(_env_file=None, app_env="ci", c365_api_base=C365, c365_me_cache_seconds=60))
    application.state.ranked_sets = RankedSets(frozenset({BN}), GRACE)

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    return application


def _me(request: httpx.Request) -> httpx.Response:
    token = request.headers.get("authorization", "")
    if token == OTHER["Authorization"]:
        return httpx.Response(200, json={"uid": OTHER_UID, "username": "other"})
    if token == AUTH["Authorization"]:
        return httpx.Response(200, json={"uid": UID, "username": "test_student"})
    return httpx.Response(401, json={"message": "Unauthenticated"})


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
def catalog() -> Catalog:
    return Catalog.load(CATALOG_FILE)


@pytest.fixture
async def imported(db_session: AsyncSession, catalog: Catalog) -> None:
    result = await run(db_session, catalog)
    assert all(s.ok for s in result.sets), result.sets


@pytest.fixture
def logs() -> Iterator[io.StringIO]:
    stream = io.StringIO()
    configure_logging("DEBUG", stream=stream)
    yield stream
    configure_logging("INFO")


def full_bundle() -> dict[str, Any]:
    return dict(json.loads((bundles_dir() / f"{BN}@{RELEASE}.json").read_text(encoding="utf-8")))


def key() -> dict[str, str | None]:
    return {q["id"]: q["answer"] for q in full_bundle()["questions"]}


def some_answers() -> dict[str, str | None]:
    """The first ten questions right, the next five wrong, the rest blank."""
    answers: dict[str, str | None] = {}
    for i, (qid, right) in enumerate(key().items()):
        if right is None:
            continue
        if i < 10:
            answers[qid] = right
        elif i < 15:
            answers[qid] = next(c for c in "ABCD" if c != right)
    return answers


def expected_mark(answers: dict[str, str | None]) -> str:
    b = full_bundle()
    graded = [
        GradedQuestion(id=q["id"], subject=q["subject"], answer=q["answer"], held=q["held"],
                       bonus=q["bonus_reason"] is not None)
        for q in b["questions"]
    ]  # fmt: skip
    return str(grade(graded, answers, Decimal(str(b["negative_marking"])), RULES).mark)


def error(response: httpx.Response) -> dict[str, Any]:
    data = response.json()
    assert set(data) == {"error"} and set(data["error"]) == {"code", "message", "details"}
    return dict(data["error"])


def iso(value: datetime) -> str:
    return value.astimezone(UTC).isoformat().replace("+00:00", "Z")


def parse(value: str) -> datetime:
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def submit_body(started: dict[str, Any], **changes: Any) -> dict[str, Any]:
    body: dict[str, Any] = {
        "attempt_id": started["attempt_id"],
        "release": started["release"],
        "submitted_at": iso(parse(started["started_at"]) + timedelta(minutes=30)),
        "answers": some_answers(),
        "flags": [],
    }
    body.update(changes)
    return body


async def start(http: httpx.AsyncClient, headers: dict[str, str] = AUTH) -> dict[str, Any]:
    response = await http.post(START, headers=headers)
    assert response.status_code in (200, 201), response.text
    return dict(response.json())


async def started_ago(
    http: httpx.AsyncClient, session: AsyncSession, ago: timedelta, headers: dict[str, str] = AUTH
) -> dict[str, Any]:
    """A ranked mock started [ago] (its row's times moved back), so a hand-in claimed before now can be tested."""
    started = await start(http, headers)
    await session.execute(
        update(RankedAttempt)
        .where(RankedAttempt.attempt_id == uuid.UUID(started["attempt_id"]))
        .values(
            started_at=RankedAttempt.started_at - ago,
            ends_at=RankedAttempt.ends_at - ago,
            upload_by=RankedAttempt.upload_by - ago,
        )
    )
    await session.commit()
    for field in ("started_at", "ends_at", "upload_by"):
        started[field] = iso(parse(started[field]) - ago)
    return started


def no_answers_in(bundle: dict[str, Any]) -> None:
    assert bundle["answers_withheld"] is True
    for q in bundle["questions"]:
        assert q["answer"] is None and q["explanation"] is None and q["bonus_reason"] is None, q["id"]


# --- the ranked list --------------------------------------------------------------------------------------------


def test_the_committed_ranked_list_starts_empty_with_a_24_hour_grace() -> None:
    ranked = load_ranked(RANKED_SETS)
    assert ranked.sets == frozenset() and ranked.grace == timedelta(hours=24)
    committed = json.loads((content_dir() / "ranked" / "ranked_sets.json").read_text(encoding="utf-8"))
    assert json.loads(RANKED_SETS.read_text(encoding="utf-8")) == committed


@pytest.mark.parametrize(
    "data",
    [
        [],
        {"sets": "DU_B_2025-26", "grace_hours": 24},
        {"sets": ["A", "A"], "grace_hours": 24},
        {"sets": [""], "grace_hours": 24},
        {"sets": [1], "grace_hours": 24},
        {"sets": [], "grace_hours": -1},
        {"sets": [], "grace_hours": 169},
        {"sets": [], "grace_hours": 1.5},
        {"sets": [], "grace_hours": True},
        {"sets": []},
    ],
)
def test_a_malformed_ranked_list_is_refused(data: object) -> None:
    with pytest.raises(RankedListError):
        RankedSets.from_mapping(data)


def test_an_unreadable_ranked_list_stops_start_up(tmp_path: Path) -> None:
    broken = tmp_path / "ranked_sets.json"
    broken.write_text("{not json", encoding="utf-8")
    with pytest.raises(RankedListError, match="cannot read"):
        load_ranked(broken)
    with pytest.raises(RankedListError):
        load_ranked(tmp_path / "missing.json")


def test_withholding_answers_blanks_every_answer_explanation_and_bonus_reason_and_leaves_the_rest() -> None:
    bundle = full_bundle()
    withheld = withhold_answers(bundle)
    no_answers_in(withheld)
    assert bundle == full_bundle(), "the stored bundle is not changed"
    assert len(withheld["questions"]) == len(bundle["questions"])
    for q, w in zip(bundle["questions"], withheld["questions"], strict=True):
        assert {k: v for k, v in w.items() if k not in ("answer", "explanation", "bonus_reason")} == {
            k: v for k, v in q.items() if k not in ("answer", "explanation", "bonus_reason")
        }
    assert {k: v for k, v in withheld.items() if k not in ("questions", "answers_withheld")} == {
        k: v for k, v in bundle.items() if k != "questions"
    }


def test_withholding_also_drops_the_list_of_right_options() -> None:
    # F104: `accepted` names the right options, so it is withheld with the answer
    bundle = full_bundle()
    bundle["questions"][0] = {**bundle["questions"][0], "accepted": [bundle["questions"][0]["answer"], "D"]}
    withheld = withhold_answers(bundle)
    assert all("accepted" not in q for q in withheld["questions"])
    assert bundle["questions"][0]["accepted"], "the stored bundle is not changed"


# --- starting a ranked mock -------------------------------------------------------------------------------------


@pytest.mark.usefixtures("imported")
async def test_start_gives_the_paper_without_answers_and_the_servers_times(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    before = datetime.now(UTC)
    response = await http.post(START, headers=AUTH)
    assert response.status_code == 201, response.text
    got = response.json()
    assert set(got) == {"attempt_id", "note_code", "release", "started_at", "ends_at", "upload_by", "server_time",
                        "bundle"}  # fmt: skip
    assert got["note_code"] == BN and got["release"] == RELEASE
    started, ends, upload_by = parse(got["started_at"]), parse(got["ends_at"]), parse(got["upload_by"])
    assert before - timedelta(seconds=1) <= started <= parse(got["server_time"]) <= datetime.now(UTC)
    assert ends - started == timedelta(minutes=full_bundle()["duration_min"])
    assert upload_by - ends == GRACE
    no_answers_in(got["bundle"])
    assert [q["id"] for q in got["bundle"]["questions"]] == list(key())
    row = await db_session.get(RankedAttempt, uuid.UUID(got["attempt_id"]))
    assert row is not None and row.uid == UID and row.submitted_at is None and row.on_time is None
    assert await db_session.scalar(select(func.count()).select_from(Attempt)) == 0, "nothing graded yet"


@pytest.mark.usefixtures("imported")
async def test_starting_again_resumes_the_same_attempt_and_its_clock(http: httpx.AsyncClient) -> None:
    first = await start(http)
    again = await http.post(START, headers=AUTH)
    assert again.status_code == 200
    second = again.json()
    for field in ("attempt_id", "release", "started_at", "ends_at", "upload_by"):
        assert second[field] == first[field], field
    other = await start(http, OTHER)
    assert other["attempt_id"] != first["attempt_id"], "each learner has their own"


@pytest.mark.usefixtures("imported")
async def test_a_paper_that_isnt_ranked_cannot_be_started(http: httpx.AsyncClient) -> None:
    for note_code in ("DU_A_2024-25", "NOPE"):
        response = await http.post(f"/api/v1/ranked/{note_code}/start", headers=AUTH)
        assert response.status_code == 404 and error(response)["code"] == "ranked_set_not_found"


async def test_a_ranked_paper_that_isnt_imported_cannot_be_started(http: httpx.AsyncClient) -> None:
    response = await http.post(START, headers=AUTH)
    assert response.status_code == 404 and error(response)["code"] == "ranked_set_not_found"


@pytest.mark.usefixtures("imported")
async def test_ranked_routes_need_a_valid_token(http: httpx.AsyncClient) -> None:
    for headers in ({}, {"Authorization": "Bearer wrong"}):
        assert (await http.post(START, headers=headers)).status_code == 401
        body = {"attempt_id": str(uuid.uuid4()), "release": RELEASE, "submitted_at": iso(datetime.now(UTC)),
                "answers": {}}  # fmt: skip
        assert (await http.post(SUBMIT, json=body, headers=headers)).status_code == 401


# --- the answers stay on the server until the hand-in -----------------------------------------------------------


@pytest.mark.usefixtures("imported")
async def test_the_bundle_route_withholds_answers_until_i_have_handed_in(http: httpx.AsyncClient) -> None:
    withheld = await http.get(BUNDLE, headers=AUTH)
    assert withheld.status_code == 200
    no_answers_in(withheld.json())
    etag = withheld.headers["etag"]
    assert etag.startswith('"W-')
    assert (await http.get(BUNDLE, headers={**AUTH, "If-None-Match": etag})).status_code == 304

    started = await start(http)
    assert (await http.post(SUBMIT, json=submit_body(started), headers=AUTH)).status_code == 200

    full = await http.get(BUNDLE, headers={**AUTH, "If-None-Match": etag})
    assert full.status_code == 200, "the withheld copy's etag never answers for the full one"
    assert full.json() == full_bundle()
    assert not full.headers["etag"].startswith('"W-')
    still = await http.get(BUNDLE, headers=OTHER)
    no_answers_in(still.json())


@pytest.mark.usefixtures("imported")
async def test_a_ranked_paper_cannot_be_sent_as_a_mock_practice_or_drill(http: httpx.AsyncClient) -> None:
    for mode in ("mock", "practice", "drill"):
        body = {"attempt_id": str(uuid.uuid4()), "note_code": BN, "release": RELEASE, "mode": mode,
                "started_at": "2026-12-23T09:00:00Z", "submitted_at": "2026-12-23T09:30:00Z",
                "answers": some_answers()}  # fmt: skip
        response = await http.post("/api/v1/attempts", json=body, headers=AUTH)
        assert response.status_code == 409 and error(response)["code"] == "ranked_only", mode


@pytest.mark.usefixtures("imported")
async def test_the_public_attempts_route_refuses_the_ranked_mode(http: httpx.AsyncClient) -> None:
    body = {"attempt_id": str(uuid.uuid4()), "note_code": "DU_A_2024-25", "release": "v1-2026-12-14",
            "mode": "ranked", "started_at": "2026-12-23T09:00:00Z", "submitted_at": "2026-12-23T09:30:00Z",
            "answers": {}}  # fmt: skip
    response = await http.post("/api/v1/attempts", json=body, headers=AUTH)
    assert response.status_code == 422


@pytest.mark.usefixtures("imported")
async def test_the_course_marks_the_ranked_paper(http: httpx.AsyncClient) -> None:
    sets = (await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)).json()["sets"]
    ranked = {s["note_code"]: s["ranked"] for s in sets}
    assert ranked[BN] is True
    assert not any(v for k, v in ranked.items() if k != BN)


# --- handing in -------------------------------------------------------------------------------------------------


@pytest.mark.usefixtures("imported")
async def test_submit_grades_on_the_server_and_releases_the_answers(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    started = await started_ago(http, db_session, timedelta(hours=1))
    body = submit_body(started)
    response = await http.post(SUBMIT, json=body, headers=AUTH)
    assert response.status_code == 200, response.text
    got = response.json()
    assert got["mode"] == "ranked" and got["on_time"] is True
    assert got["attempt_id"] == started["attempt_id"] and got["release"] == RELEASE
    assert got["mark"] == expected_mark(body["answers"])
    assert parse(got["started_at"]) == parse(started["started_at"])
    assert got["time_taken_seconds"] == 30 * 60
    assert got["grade_matches_client"] is None
    assert got["bundle"] == full_bundle()

    db_session.expire_all()
    row = await db_session.get(RankedAttempt, uuid.UUID(started["attempt_id"]))
    assert row is not None and row.submitted_at is not None and row.on_time is True
    stored = await db_session.get(Attempt, uuid.UUID(started["attempt_id"]))
    assert stored is not None and stored.mode == "ranked" and str(stored.mark) == got["mark"]

    listed = (await http.get("/api/v1/attempts", headers=AUTH)).json()
    assert [a["mode"] for a in listed["items"]] == ["ranked"]
    detail = await http.get(f"/api/v1/attempts/{started['attempt_id']}", headers=AUTH)
    assert detail.status_code == 200 and detail.json()["mode"] == "ranked"


@pytest.mark.usefixtures("imported")
async def test_the_same_submit_again_returns_the_stored_result_and_a_different_one_is_refused(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    started = await start(http)
    body = submit_body(started)
    first = (await http.post(SUBMIT, json=body, headers=AUTH)).json()
    again = await http.post(SUBMIT, json=body, headers=AUTH)
    assert again.status_code == 200 and again.json() == first
    changed = await http.post(SUBMIT, json={**body, "answers": {}}, headers=AUTH)
    assert changed.status_code == 409 and error(changed)["code"] == "attempt_conflict"
    assert await db_session.scalar(select(func.count()).select_from(Attempt)) == 1


@pytest.mark.usefixtures("imported")
async def test_a_ranked_mock_is_taken_once(http: httpx.AsyncClient) -> None:
    started = await start(http)
    await http.post(SUBMIT, json=submit_body(started), headers=AUTH)
    response = await http.post(START, headers=AUTH)
    assert response.status_code == 409
    assert error(response)["code"] == "ranked_already_taken"
    assert error(response)["details"] == {"attempt_id": started["attempt_id"], "note_code": BN}


@pytest.mark.usefixtures("imported")
async def test_a_hand_in_after_the_end_is_graded_but_not_ranked(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    started = await started_ago(http, db_session, timedelta(hours=2))
    late = parse(started["ends_at"]) + timedelta(minutes=2)
    response = await http.post(SUBMIT, json=submit_body(started, submitted_at=iso(late)), headers=AUTH)
    assert response.status_code == 200
    got = response.json()
    assert got["on_time"] is False and got["mark"] is not None


@pytest.mark.usefixtures("imported")
async def test_a_hand_in_within_the_minutes_slack_is_ranked(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    started = await started_ago(http, db_session, timedelta(hours=2))
    just = parse(started["ends_at"]) + timedelta(seconds=50)
    got = (await http.post(SUBMIT, json=submit_body(started, submitted_at=iso(just)), headers=AUTH)).json()
    assert got["on_time"] is True


@pytest.mark.usefixtures("imported")
async def test_an_upload_received_after_the_grace_window_is_graded_but_not_ranked(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    started = await started_ago(http, db_session, timedelta(days=2))  # its upload window has closed
    handed_in = parse(started["started_at"]) + timedelta(minutes=30)  # on time, uploaded late
    response = await http.post(SUBMIT, json=submit_body(started, submitted_at=iso(handed_in)), headers=AUTH)
    assert response.status_code == 200
    got = response.json()
    assert got["on_time"] is False and got["mark"] == expected_mark(some_answers())
    assert got["time_taken_seconds"] == 30 * 60


@pytest.mark.usefixtures("imported")
async def test_a_hand_in_claimed_after_it_was_received_counts_only_until_its_receipt(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    started = await start(http)  # just now: a hand-in 30 min later would be in the future
    body = submit_body(started)
    got = (await http.post(SUBMIT, json=body, headers=AUTH)).json()
    assert got["time_taken_seconds"] < 60 and got["on_time"] is True
    stored = await db_session.get(Attempt, uuid.UUID(started["attempt_id"]))
    assert stored is not None and stored.submitted_at - stored.created_at < timedelta(seconds=5)  # its receipt
    assert stored.submitted_at <= datetime.now(UTC)
    again = await http.post(SUBMIT, json=body, headers=AUTH)
    assert again.status_code == 200 and again.json() == got, "a retry is the stored hand-in, whenever it arrives"


@pytest.mark.usefixtures("imported")
async def test_a_hand_in_before_the_start_counts_from_the_start(http: httpx.AsyncClient) -> None:
    started = await start(http)
    early = parse(started["started_at"]) - timedelta(hours=1)
    got = (await http.post(SUBMIT, json=submit_body(started, submitted_at=iso(early)), headers=AUTH)).json()
    assert got["time_taken_seconds"] == 0 and got["on_time"] is True


@pytest.mark.usefixtures("imported")
async def test_only_my_own_ranked_attempt_of_that_paper_can_be_handed_in(http: httpx.AsyncClient) -> None:
    mine = await start(http)
    response = await http.post(SUBMIT, json=submit_body(mine), headers=OTHER)
    assert response.status_code == 404 and error(response)["code"] == "ranked_attempt_not_found"
    unknown = await http.post(SUBMIT, json=submit_body(mine, attempt_id=str(uuid.uuid4())), headers=AUTH)
    assert unknown.status_code == 404 and error(unknown)["code"] == "ranked_attempt_not_found"
    other_paper = await http.post("/api/v1/ranked/DU_A_2024-25/submit", json=submit_body(mine), headers=AUTH)
    assert other_paper.status_code == 404 and error(other_paper)["code"] == "ranked_attempt_not_found"


@pytest.mark.usefixtures("imported")
async def test_a_submit_on_another_release_or_with_unknown_fields_is_refused(http: httpx.AsyncClient) -> None:
    started = await start(http)
    wrong = await http.post(SUBMIT, json=submit_body(started, release="v9-2027-01-01"), headers=AUTH)
    assert wrong.status_code == 422
    extra = await http.post(SUBMIT, json={**submit_body(started), "mode": "mock"}, headers=AUTH)
    assert extra.status_code == 422
    naive = await http.post(SUBMIT, json=submit_body(started, submitted_at="2026-12-23T09:30:00"), headers=AUTH)
    assert naive.status_code == 422
    bad_choice = await http.post(SUBMIT, json=submit_body(started, answers={"dub202526_1_01": "E"}), headers=AUTH)
    assert bad_choice.status_code == 422


@pytest.mark.usefixtures("imported")
async def test_a_ranked_mock_counts_in_my_progress(http: httpx.AsyncClient) -> None:
    started = await start(http)
    result = (await http.post(SUBMIT, json=submit_body(started), headers=AUTH)).json()
    progress = (await http.get("/api/v1/me/progress?course_id=DU-B-bn", headers=AUTH)).json()
    assert progress["mock_count"] == 1
    assert progress["sets"][0]["note_code"] == BN and progress["sets"][0]["last"]["mark"] == result["mark"]


@pytest.mark.usefixtures("imported")
async def test_deleting_my_course_data_deletes_my_ranked_attempts(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    started = await start(http)
    await http.post(SUBMIT, json=submit_body(started), headers=AUTH)
    await start(http, OTHER)
    assert (await http.delete("/api/v1/me", headers=AUTH)).status_code == 204
    db_session.expire_all()
    left = (await db_session.scalars(select(RankedAttempt.uid))).all()
    assert left == [OTHER_UID]


@pytest.mark.usefixtures("imported")
async def test_logs_hold_no_answers_token_or_uid(http: httpx.AsyncClient, logs: io.StringIO) -> None:
    started = await start(http)
    await http.post(SUBMIT, json=submit_body(started), headers=AUTH)
    text = logs.getvalue()
    assert "ranked_started" in text and "ranked_submitted" in text
    for secret in ("test-token", UID, '"A"', "dub202526_1_01"):
        assert secret not in text, secret


# --- a paper and its twin are one ranked mock (D-060) -------------------------------------------------------------

EN = "DU_A_2025-26_EN"


async def twins(session: AsyncSession) -> None:
    """DU_B_2025-26 (ranked) and DU_A_2025-26_EN become each other's twin: one paper in two languages."""
    for note_code, twin in ((BN, EN), (EN, BN)):
        await session.execute(update(QuestionSet).where(QuestionSet.note_code == note_code).values(twin_note_code=twin))
    await session.commit()


@pytest.mark.usefixtures("imported")
async def test_the_twin_of_a_ranked_paper_is_ranked_too(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    await twins(db_session)
    sets = (await http.get("/api/v1/courses/DU-A-en", headers=AUTH)).json()["sets"]
    assert {s["note_code"]: s["ranked"] for s in sets}[EN] is True
    no_answers_in((await http.get(f"/api/v1/sets/{EN}/bundle", headers=AUTH)).json())
    body = {"attempt_id": str(uuid.uuid4()), "note_code": EN, "release": "v1-2026-12-14", "mode": "practice",
            "started_at": "2026-12-23T09:00:00Z", "submitted_at": "2026-12-23T09:30:00Z", "answers": {}}  # fmt: skip
    refused = await http.post("/api/v1/attempts", json=body, headers=AUTH)
    assert refused.status_code == 409 and error(refused)["code"] == "ranked_only"


@pytest.mark.usefixtures("imported")
async def test_a_ranked_mock_is_taken_once_in_either_language(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    await twins(db_session)
    bangla = await start(http)
    english = await http.post(f"/api/v1/ranked/{EN}/start", headers=AUTH)
    assert english.status_code == 409 and error(english)["code"] == "ranked_already_taken"
    assert error(english)["details"] == {"attempt_id": bangla["attempt_id"], "note_code": BN}
    assert (await http.post(SUBMIT, json=submit_body(bangla), headers=AUTH)).status_code == 200
    full = (await http.get(f"/api/v1/sets/{EN}/bundle", headers=AUTH)).json()
    assert "answers_withheld" not in full, "handed in in Bangla: the English answers are theirs to see too"
    other = await http.post(f"/api/v1/ranked/{EN}/start", headers=OTHER)
    assert other.status_code == 201, "another learner may take it in English"


# --- the paper changes while a ranked mock runs -------------------------------------------------------------------


@pytest.mark.usefixtures("imported")
async def test_a_stored_release_is_withheld_too(http: httpx.AsyncClient) -> None:
    response = await http.get(f"{BUNDLE}?release={RELEASE}", headers=AUTH)
    assert response.status_code == 200
    no_answers_in(response.json())


@pytest.mark.usefixtures("imported")
async def test_a_key_corrected_during_the_mock_grades_it_on_the_new_release_and_releases_that_paper(
    http: httpx.AsyncClient, db_session: AsyncSession, catalog: Catalog
) -> None:
    from tests.modules.corrections.test_corrections import Q1, Q1_KEY, V2, import_v2

    started = await started_ago(http, db_session, timedelta(hours=1))
    await import_v2(db_session, catalog, Q1_KEY)  # the key of Q1 is corrected to C
    body = submit_body(started, answers={Q1: "C"})
    response = await http.post(SUBMIT, json=body, headers=AUTH)
    assert response.status_code == 200, response.text
    got = response.json()
    assert got["release"] == V2 and got["bundle"]["release"] == V2
    assert {q["id"]: q["answer"] for q in got["bundle"]["questions"]}[Q1] == "C"
    assert got["counts"]["right"] == 1
    again = await http.post(SUBMIT, json=body, headers=AUTH)
    assert again.status_code == 200 and again.json() == got


@pytest.mark.usefixtures("imported")
async def test_a_set_hidden_before_the_hand_in_is_still_graded_and_released(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    started = await start(http)
    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == BN).values(status="WITHDRAWN"))
    await db_session.commit()
    response = await http.post(SUBMIT, json=submit_body(started), headers=AUTH)
    assert response.status_code == 200, response.text
    assert response.json()["bundle"] == full_bundle()
    assert (await http.post(START, headers=AUTH)).status_code == 404, "and no one can start it any more"
