"""F020: POST /api/v1/attempts grades on the server (idempotent by attempt_id: same payload 200, different payload
409, grade_matches_client), GET /api/v1/attempts and /api/v1/attempts/{id}.

The paper is imported by the real importer from the recorded page (DU_B_2025-26: 60 questions, 2 held, 0.25), and
expected marks come from the grading engine on the committed bundle, never typed by hand. Campus365 /auth/me is
mocked with respx (two learners by token); the app runs over ASGI on the per-test rolled-back `db_session`."""

import io
import json
import uuid
from collections.abc import AsyncIterator, Iterator
from decimal import Decimal
from pathlib import Path
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import delete, func, select, update
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

import app.main as main_module
from app.core.config import Settings
from app.core.db import get_session
from app.core.logging import configure_logging
from app.domain.grading import GradedQuestion, GradingError, grade, load_rules
from app.importer.catalog import Catalog
from app.importer.paths import bundles_dir, content_dir
from app.main import create_app
from app.modules.attempts import repo
from app.modules.attempts import service as attempt_service
from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.attempts.schemas import AttemptIn, ClientResult
from app.modules.content.models import Question, QuestionSetRelease
from app.modules.learners.models import Learner
from tests.importer.test_import_cli import CATALOG_FILE, page, run

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
UID = "00000000-0000-4000-8000-000000000001"
OTHER_UID = "00000000-0000-4000-8000-000000000002"
AUTH = {"Authorization": "Bearer test-token"}
OTHER = {"Authorization": "Bearer other-token"}
BN, RELEASE = "DU_B_2025-26", "v1-2026-12-14"
HELD = ("dub202526_1_02", "dub202526_3_06")
START = "2026-12-23T09:00:00Z"
RULES = load_rules(content_dir() / "grading" / "rules.json")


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


def _me(request: httpx.Request) -> httpx.Response:
    uid = OTHER_UID if request.headers["authorization"] == OTHER["Authorization"] else UID
    return httpx.Response(200, json={"uid": uid, "username": "other" if uid == OTHER_UID else "test_student"})


@pytest.fixture
def c365() -> Iterator[respx.MockRouter]:
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        router.get(ME).mock(side_effect=_me)
        yield router


@pytest.fixture
def logs() -> Iterator[io.StringIO]:
    stream = io.StringIO()
    configure_logging("DEBUG", stream=stream)
    yield stream
    configure_logging("INFO")


@pytest.fixture
def catalog() -> Catalog:
    return Catalog.load(CATALOG_FILE)


@pytest.fixture
async def imported(db_session: AsyncSession, catalog: Catalog) -> None:
    result = await run(db_session, catalog)
    assert all(s.ok for s in result.sets), result.sets


def bundle() -> dict[str, Any]:
    return dict(json.loads((bundles_dir() / f"{BN}@{RELEASE}.json").read_text(encoding="utf-8")))


def questions() -> list[dict[str, Any]]:
    return list(bundle()["questions"])


def key() -> dict[str, str | None]:
    return {q["id"]: q["answer"] for q in questions()}


def wrong(answer: str | None) -> str:
    return "B" if answer == "A" else "A"


def sheet(pattern: str = "rwb") -> dict[str, str | None]:
    """Right / wrong / blank in turn across the paper (held questions answered too)."""
    out: dict[str, str | None] = {}
    for i, (qid, answer) in enumerate(key().items()):
        kind = pattern[i % len(pattern)]
        out[qid] = (answer or "A") if kind == "r" else (wrong(answer) if kind == "w" else None)
    return out


def expected(answers: dict[str, str | None], only: set[str] | None = None, negative: str | None = None) -> Any:
    b = bundle()
    graded = [
        GradedQuestion(id=q["id"], subject=q["subject"], answer=q["answer"], held=q["held"],
                       bonus=q["bonus_reason"] is not None)
        for q in b["questions"] if only is None or q["id"] in only
    ]  # fmt: skip
    return grade(graded, answers, Decimal(negative or str(b["negative_marking"])), RULES)


def body(**changes: Any) -> dict[str, Any]:
    payload: dict[str, Any] = {
        "attempt_id": str(uuid.UUID(int=1)),
        "note_code": BN,
        "release": RELEASE,
        "mode": "mock",
        "started_at": START,
        "submitted_at": "2026-12-23T09:40:00Z",
        "answers": sheet(),
        "flags": [],
    }
    payload.update(changes)
    return payload


async def post(http: httpx.AsyncClient, headers: dict[str, str] = AUTH, **changes: Any) -> httpx.Response:
    return await http.post("/api/v1/attempts", json=body(**changes), headers=headers)


async def committed(session: AsyncSession) -> None:
    """Only committed work survives this rollback (savepoint mode): rows seen afterwards were really stored."""
    await session.rollback()
    session.expunge_all()


async def count(session: AsyncSession, model: Any) -> int:
    return int(await session.scalar(select(func.count()).select_from(model)) or 0)


def error(response: httpx.Response) -> dict[str, Any]:
    data = response.json()
    assert set(data) == {"error"} and set(data["error"]) == {"code", "message", "details"}
    return dict(data["error"])


# --- auth -----------------------------------------------------------------------------------------------------------


@pytest.mark.parametrize("method, path", [("POST", "/api/v1/attempts"), ("GET", "/api/v1/attempts"),
                                          ("GET", f"/api/v1/attempts/{uuid.UUID(int=1)}")])  # fmt: skip
async def test_every_route_needs_a_campus365_token(
    method: str, path: str, http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    response = await http.request(method, path, json=body() if method == "POST" else None)
    assert response.status_code == 401 and error(response)["code"] == "auth_required"


# --- grading a mock -------------------------------------------------------------------------------------------------


async def test_a_mock_is_graded_by_the_server_and_stored(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    answers = sheet("rwb")
    want = expected(answers)

    response = await post(http, answers=answers, flags=["dub202526_1_01"])

    assert response.status_code == 200, response.text
    got = response.json()
    assert {k: got[k] for k in ("mark", "percent", "scored_total", "counts", "by_subject")} == want.as_dict()
    assert got["mark"] == want.mark_text and got["scored_total"] == 58  # 60 questions, 2 held
    assert got["counts"]["held"] == 2 and got["grade_matches_client"] is None
    assert (got["attempt_id"], got["note_code"], got["release"], got["mode"]) == (str(uuid.UUID(int=1)), BN, RELEASE,
                                                                                  "mock")  # fmt: skip
    assert got["time_taken_seconds"] == 40 * 60
    await committed(db_session)
    stored = await db_session.get(Attempt, uuid.UUID(int=1))
    assert stored is not None and stored.uid == UID and stored.mark == want.mark
    rows = {a.question_id: a for a in await db_session.scalars(select(AttemptAnswer))}
    assert len(rows) == 60  # every question of the paper, blank ones too
    assert all(rows[qid].choice == answers[qid] for qid in rows)
    assert rows["dub202526_1_01"].flagged and sum(a.flagged for a in rows.values()) == 1
    assert {rows[h].outcome for h in HELD} == {"held"}


async def test_the_answer_key_scores_full_marks_and_held_questions_never_count(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    answers = {qid: (a or "A") for qid, a in key().items()}  # held questions get an answer too
    got = (await post(http, answers=answers)).json()
    assert (got["mark"], got["percent"], got["scored_total"]) == ("58.00", "100.0", 58)
    assert got["full_marks"] is None  # 1 each, as on every paper that says nothing else
    assert got["counts"] == {"right": 58, "wrong": 0, "blank": 0, "bonus": 0, "held": 2}


async def test_a_papers_own_mark_per_right_answer_counts_and_says_out_of_how_many(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    await db_session.execute(
        update(QuestionSetRelease).where(QuestionSetRelease.note_code == BN).values(mark_per_correct=Decimal("1.25"))
    )
    await db_session.commit()
    answers = {qid: (a or "A") for qid, a in key().items()}
    first = next(qid for qid in answers if qid not in HELD)
    answers[first] = wrong(answers[first])
    got = (await post(http, answers=answers)).json()
    # 57 right of 58 scored: 57 x 1.25 - 0.25 = 71.00 of 72.50
    assert (got["mark"], got["full_marks"], got["scored_total"], got["percent"]) == ("71.00", "72.50", 58, "97.9")
    again = (await http.get(f"/api/v1/attempts/{uuid.UUID(int=1)}", headers=AUTH)).json()
    assert (again["mark"], again["full_marks"]) == ("71.00", "72.50")


async def test_a_missing_answer_is_blank(http: httpx.AsyncClient, c365: respx.MockRouter, imported: None) -> None:
    first = next(iter(key()))
    got = (await post(http, answers={first: key()[first]})).json()
    assert got["counts"]["right"] == 1 and got["counts"]["blank"] == 57 and got["mark"] == "1.00"


@pytest.mark.parametrize("pattern", ["w", "b", "rrw", "rwwb", "wbr"])
async def test_server_marks_equal_the_engine_on_the_committed_bundle(
    pattern: str, http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    answers = sheet(pattern)
    got = (await post(http, answers=answers)).json()
    assert {k: got[k] for k in ("mark", "percent", "scored_total", "counts", "by_subject")} == expected(
        answers
    ).as_dict()


@pytest.mark.parametrize(
    "submitted, seconds",
    [("2026-12-23T09:44:59Z", 44 * 60 + 59), ("2026-12-23T09:45:00Z", 45 * 60), ("2026-12-23T13:00:00Z", 45 * 60),
     ("2026-12-23T09:00:00Z", 0)],
)  # fmt: skip
async def test_mock_time_taken_stops_at_the_papers_end_time(
    submitted: str, seconds: int, http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    got = (await post(http, submitted_at=submitted)).json()
    assert got["time_taken_seconds"] == seconds  # 45-minute paper; a late upload is not "time taken"


async def test_a_0_2_paper_is_graded_with_the_exact_stored_marking_not_the_bundles_float(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    # The column says 0.20, the stored bundle still says 0.25: only the column may grade (D-025). JU-style 0.2 is also
    # not exact as a float (Decimal(0.2) = 0.2000000000000000111...), which the engine refuses.
    await db_session.execute(
        update(QuestionSetRelease).where(QuestionSetRelease.note_code == BN).values(negative_marking=Decimal("0.20"))
    )
    await db_session.commit()
    answers = sheet("rwwb")

    got = await post(http, answers=answers)

    assert got.status_code == 200, got.text
    want = expected(answers, negative="0.2")
    assert got.json()["mark"] == want.mark_text and got.json()["percent"] == want.percent_text
    assert want.mark_text != expected(answers).mark_text  # 0.2 really differs from 0.25 on this sheet


async def test_a_bonus_question_gives_the_bonus_mark_whatever_the_choice(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    # No demo paper has a bonus question; the stored `question.bonus` column must still reach grading.
    first, second, third = [qid for qid in key() if qid not in HELD][:3]  # held would win over bonus
    await db_session.execute(update(Question).where(Question.id.in_([first, second])).values(bonus=True))
    await db_session.commit()
    answers = {first: wrong(key()[first]), third: key()[third]}  # bonus answered wrongly, bonus blank, one right

    got = (await post(http, answers=answers)).json()

    assert got["mark"] == "3.00"  # +1 (bonus, wrong), +1 (bonus, blank), +1 (right)
    assert got["counts"]["bonus"] == 2 and got["counts"]["wrong"] == 1 and got["counts"]["right"] == 1


async def test_subjects_come_back_in_paper_order(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    order = list(dict.fromkeys(q["subject"] for q in questions()))  # first appearance in the paper
    posted = (await post(http)).json()
    detail = (await http.get(f"/api/v1/attempts/{uuid.UUID(int=1)}", headers=AUTH)).json()
    listed = (await http.get("/api/v1/attempts", headers=AUTH)).json()["items"][0]
    replay = (await post(http)).json()
    for result in (posted, detail, listed, replay):
        assert list(result["by_subject"]) == order  # JSONB reorders keys; the response must not


# --- client result ----------------------------------------------------------------------------------------------------


async def test_grade_matches_client_when_the_app_got_the_same_mark(
    http: httpx.AsyncClient, c365: respx.MockRouter, logs: io.StringIO, imported: None
) -> None:
    want = expected(sheet())
    got = (await post(http, client_result={"mark": want.mark_text, "percent": want.percent_text})).json()
    assert got["grade_matches_client"] is True
    assert "grade_mismatch" not in logs.getvalue()


async def test_a_different_client_mark_is_reported_and_logged_without_answers(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, logs: io.StringIO, imported: None
) -> None:
    want = expected(sheet())
    got = (await post(http, client_result={"mark": "99.50"})).json()

    assert got["grade_matches_client"] is False and got["mark"] == want.mark_text  # the server wins
    events = [json.loads(line) for line in logs.getvalue().splitlines() if line.startswith("{")]
    mismatch = [e for e in events if e["event"] == "grade_mismatch"]
    assert mismatch and set(mismatch[0]) >= {"attempt_id", "note_code", "release"}
    text = logs.getvalue()
    assert "99.50" not in text and '"answers"' not in text and "test-token" not in text
    await committed(db_session)
    stored = await db_session.get(Attempt, uuid.UUID(int=1))
    assert stored is not None and stored.client_mark == Decimal("99.50")


async def test_a_different_client_percent_is_a_mismatch_too(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    want = expected(sheet())
    got = (await post(http, client_result={"mark": want.mark_text, "percent": "99.9"})).json()
    assert got["grade_matches_client"] is False  # e.g. a percent-rounding bug in the app's engine


@pytest.mark.parametrize("client", [{"mark": 61.75}, {"mark": "61.755"}, {"mark": "abc"}, {"mark": "1", "x": 1},
                                    {"mark": "1.00", "percent": "100.05"}])  # fmt: skip
async def test_a_client_result_that_is_not_a_decimal_string_is_refused(
    client: dict[str, Any], http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    response = await post(http, client_result=client)
    assert response.status_code == 422 and error(response)["code"] == "validation_error"


# --- idempotency ----------------------------------------------------------------------------------------------------


async def test_the_same_attempt_twice_returns_the_stored_result(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, logs: io.StringIO, imported: None
) -> None:
    first = await post(http)
    second = await post(http)

    assert first.status_code == second.status_code == 200
    assert first.json() == second.json()
    assert '"attempt_replayed"' in logs.getvalue()
    await committed(db_session)
    assert await count(db_session, Attempt) == 1 and await count(db_session, AttemptAnswer) == 60


async def test_times_come_back_in_utc_on_the_first_post_the_replay_and_the_read(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    dhaka: dict[str, Any] = {"started_at": "2026-12-23T15:00:00+06:00", "submitted_at": "2026-12-23T15:40:00+06:00"}
    first = (await post(http, AUTH, **dhaka)).json()
    replay = (await post(http, AUTH, **dhaka)).json()
    read = (await http.get(f"/api/v1/attempts/{uuid.UUID(int=1)}", headers=AUTH)).json()
    assert (first["started_at"], first["submitted_at"]) == ("2026-12-23T09:00:00Z", "2026-12-23T09:40:00Z")
    assert replay == first and {k: v for k, v in read.items() if k != "answers"} == first


def test_the_hash_names_every_field_that_makes_an_attempt() -> None:
    base = AttemptIn.model_validate(body())
    digest = attempt_service.payload_hash(base)
    changes: list[dict[str, Any]] = [
        {"note_code": "DU_A_2025-26_EN"},
        {"release": "v2-2026-12-20"},
        {"attempt_id": uuid.UUID(int=2)},
        {"mode": "drill"},
    ]
    for change in changes:
        assert attempt_service.payload_hash(base.model_copy(update=change)) != digest, change
    no_nulls = AttemptIn.model_validate(body(answers={qid: "A" for qid in list(key())[:3]}))
    as_practice = no_nulls.model_copy(update={"mode": "practice"})  # same answers; only the mode differs
    assert attempt_service.payload_hash(as_practice) != attempt_service.payload_hash(no_nulls)
    zero = base.model_copy(update={"client_result": ClientResult(mark="-0.00", percent="0")})
    same = base.model_copy(update={"client_result": ClientResult(mark="0", percent="0.0")})
    assert attempt_service.payload_hash(zero) == attempt_service.payload_hash(same)


async def test_an_equivalent_payload_is_the_same_attempt(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    flags = ["dub202526_1_03", "dub202526_1_01"]
    first = await post(http, flags=flags)
    shuffled = dict(reversed(list(sheet().items())))
    same = await post(http, flags=list(reversed(flags)), answers=shuffled, started_at="2026-12-23T15:00:00+06:00",
                      submitted_at="2026-12-23T15:40:00+06:00")  # fmt: skip  # Dhaka time = the same instants
    assert same.status_code == 200 and same.json() == first.json()


async def test_null_and_missing_mock_answers_and_decimal_spelling_are_the_same_attempt(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    answers = sheet("rb")
    without_nulls = {qid: c for qid, c in answers.items() if c is not None}
    first = await post(http, answers=without_nulls, client_result={"mark": "1.5", "percent": "2"})
    again = await post(http, answers=answers, client_result={"mark": "1.50", "percent": "2.0"})
    assert first.status_code == again.status_code == 200 and again.json() == first.json()


async def test_practice_null_answers_still_count_as_shown(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    a, b = list(key())[:2]
    first = await post(http, mode="practice", answers={a: key()[a], b: None})
    other = await post(http, mode="practice", answers={a: key()[a]})  # b was not shown: a different attempt
    assert first.status_code == 200 and other.status_code == 409


async def test_a_new_attempt_id_is_a_new_attempt(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    await post(http)
    assert (await post(http, attempt_id=str(uuid.UUID(int=2)))).status_code == 200
    await committed(db_session)
    assert await count(db_session, Attempt) == 2


async def test_the_same_id_for_another_release_or_set_is_a_conflict(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, catalog: Catalog, imported: None
) -> None:
    newer = page(BN, '"release_version": "v1 (14 Dec 2026)"', '"release_version": "v2 (20 Dec 2026)"')
    await run(db_session, catalog, pages={BN: newer})
    await post(http)
    v2 = await post(http, release="v2-2026-12-20")
    other_set = await post(http, note_code="DU_A_2025-26_EN", answers={})
    assert v2.status_code == other_set.status_code == 409


@pytest.mark.parametrize(
    "change",
    [{"answers": sheet("rrw")}, {"flags": ["dub202526_1_01"]}, {"submitted_at": "2026-12-23T09:41:00Z"},
     {"started_at": "2026-12-23T08:59:00Z"}, {"mode": "practice"}, {"client_result": {"mark": "1.00"}}],
)  # fmt: skip
async def test_a_different_payload_under_the_same_id_is_a_conflict(
    change: dict[str, Any], http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    first = await post(http)
    response = await post(http, **change)

    assert response.status_code == 409 and error(response)["code"] == "attempt_conflict"
    assert (await http.get(f"/api/v1/attempts/{uuid.UUID(int=1)}", headers=AUTH)).json()["mark"] == first.json()["mark"]


async def test_another_learners_attempt_id_is_a_conflict_that_reveals_nothing(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    mine = await post(http)
    theirs = await post(http, headers=OTHER)
    assert theirs.status_code == 409 and error(theirs)["details"] == {}
    assert mine.json()["mark"] not in theirs.text


@pytest.mark.parametrize("same", [True, False])
async def test_a_concurrent_submit_that_wins_the_insert_is_answered_as_a_replay(
    same: bool,
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    monkeypatch: pytest.MonkeyPatch,
    imported: None,
) -> None:
    first = await post(http, answers=sheet() if same else sheet("w"))
    real = repo.get_attempt
    calls = [0]

    async def not_yet_stored(session: AsyncSession, attempt_id: uuid.UUID) -> Attempt | None:
        calls[0] += 1
        return None if calls[0] == 1 else await real(session, attempt_id)  # the other request commits in between

    monkeypatch.setattr(repo, "get_attempt", not_yet_stored)
    response = await post(http)

    if same:
        assert response.status_code == 200 and response.json() == first.json()
    else:
        assert response.status_code == 409
    await committed(db_session)
    assert await count(db_session, Attempt) == 1 and await count(db_session, AttemptAnswer) == 60


# --- practice and drill ---------------------------------------------------------------------------------------------


@pytest.mark.parametrize("mode", ["practice", "drill"])
async def test_practice_is_graded_over_the_questions_shown_without_a_mark(
    mode: str, http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    shown = list(key())[:5]
    answers: dict[str, str | None] = {qid: (key()[qid] or "A") for qid in shown[:3]}
    answers[shown[3]] = wrong(key()[shown[3]])
    answers[shown[4]] = None
    want = expected(answers, only=set(shown))

    response = await post(http, mode=mode, answers=answers, submitted_at="2026-12-23T11:00:00Z",
                          client_result={"mark": "3.00"})  # fmt: skip

    assert response.status_code == 200, response.text
    got = response.json()
    assert (got["mark"], got["percent"], got["grade_matches_client"]) == (None, None, None)
    assert got["counts"] == want.counts.as_dict() and got["scored_total"] == want.scored_total
    assert all(s["mark"] is None and s["percent"] is None for s in got["by_subject"].values())
    assert got["time_taken_seconds"] == 2 * 3600  # untimed: not capped at the paper's 45 minutes
    await committed(db_session)
    assert await count(db_session, AttemptAnswer) == 5


async def test_practice_needs_a_question_and_flags_among_them(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    empty = await post(http, mode="practice", answers={})
    assert empty.status_code == 422 and error(empty)["code"] == "validation_error"
    first, second = list(key())[:2]
    outside = await post(http, mode="practice", answers={first: "A"}, flags=[second])
    assert outside.status_code == 422 and error(outside)["details"] == {"question_ids": [second]}


# --- refused input --------------------------------------------------------------------------------------------------


async def test_an_unknown_question_id_is_refused_and_named(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    response = await post(http, answers={**sheet(), "du25a_01": "A"})  # a question of another paper
    assert response.status_code == 422 and error(response)["code"] == "validation_error"
    assert error(response)["details"] == {"unknown_question_ids": ["du25a_01"]}
    flagged = await post(http, flags=["nope"])
    assert flagged.status_code == 422
    await committed(db_session)
    assert await count(db_session, Attempt) == 0


async def test_e_on_a_four_option_question_is_refused_and_named(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    # F105: the schema takes A-E (five-option papers); E on a question with options A-D only is refused, not graded
    response = await post(http, answers={**sheet(), "dub202526_1_01": "E"})
    assert response.status_code == 422 and error(response)["code"] == "validation_error"
    assert error(response)["details"] == {"question_ids": ["dub202526_1_01"]}
    await committed(db_session)
    assert await count(db_session, Attempt) == 0


@pytest.mark.parametrize(
    "change",
    [{"answers": {"dub202526_1_01": "E"}}, {"answers": {"dub202526_1_01": "a"}}, {"answers": {"dub202526_1_01": 1}},
     {"started_at": "2026-12-23T09:00:00"}, {"submitted_at": "2026-12-23T08:59:59Z"}, {"mode": "ranked_mock"},
     {"attempt_id": "not-a-uuid"}, {"flags": ["dub202526_1_01", "dub202526_1_01"]}, {"extra": 1},
     {"answers": {f"q{i}": None for i in range(501)}}, {"note_code": ""},
     {"mode": "practice", "submitted_at": "9999-12-31T00:00:00Z"}, {"started_at": "9999-12-31T23:59:00Z",
      "submitted_at": "9999-12-31T23:59:30Z"}, {"started_at": "2019-12-31T23:59:59Z"},
     {"mode": "practice", "submitted_at": "2026-12-30T09:00:01Z"}],
)  # fmt: skip
async def test_malformed_attempts_are_refused(
    change: dict[str, Any], http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    response = await post(http, **change)
    assert response.status_code == 422 and error(response)["code"] == "validation_error"


async def test_an_unknown_set_or_release_is_404(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    no_set = await post(http, note_code="DU_Z_1999-00")
    assert no_set.status_code == 404 and error(no_set)["code"] == "set_not_found"
    no_release = await post(http, release="v9-2030-01-01")
    assert no_release.status_code == 404 and error(no_release)["code"] == "release_not_found"


async def test_an_older_release_is_graded_against_that_release(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, catalog: Catalog, imported: None
) -> None:
    newer = page(BN, '"release_version": "v1 (14 Dec 2026)"', '"release_version": "v2 (20 Dec 2026)"')
    assert [s.outcome for s in (await run(db_session, catalog, pages={BN: newer})).sets][1] == "new_release"

    got = await post(http)  # the phone downloaded v1 before v2 was imported

    assert got.status_code == 200 and got.json()["release"] == RELEASE
    await committed(db_session)
    stored = await db_session.get(Attempt, uuid.UUID(int=1))
    v1 = await repo.get_release(db_session, BN, RELEASE)
    assert stored is not None and v1 is not None and stored.release_id == v1.id


# --- reading attempts -----------------------------------------------------------------------------------------------


async def test_an_attempt_reads_back_with_per_question_outcomes_in_paper_order(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    answers = sheet("rwb")
    posted = (await post(http, answers=answers, flags=["dub202526_1_05"])).json()

    response = await http.get(f"/api/v1/attempts/{uuid.UUID(int=1)}", headers=AUTH)

    assert response.status_code == 200
    detail = response.json()
    assert {k: v for k, v in detail.items() if k != "answers"} == posted
    rows = detail["answers"]
    assert [r["num"] for r in rows] == list(range(1, 61))
    assert [r["question_id"] for r in rows] == [q["id"] for q in sorted(questions(), key=lambda q: q["num"])]
    outcomes = expected(answers).outcomes
    assert all(r["outcome"] == outcomes[r["question_id"]] and r["choice"] == answers[r["question_id"]] for r in rows)
    assert [r["question_id"] for r in rows if r["flagged"]] == ["dub202526_1_05"]


async def test_someone_elses_or_an_unknown_attempt_is_not_found(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    await post(http)
    for headers, attempt_id in [(OTHER, uuid.UUID(int=1)), (AUTH, uuid.UUID(int=2))]:
        response = await http.get(f"/api/v1/attempts/{attempt_id}", headers=headers)
        assert response.status_code == 404 and error(response)["code"] == "attempt_not_found"


async def test_the_list_holds_only_my_attempts_newest_first_and_filters(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    for n, minute in [(1, 10), (2, 30), (3, 20)]:
        await post(http, attempt_id=str(uuid.UUID(int=n)), submitted_at=f"2026-12-23T09:{minute}:00Z")
    await post(http, headers=OTHER, attempt_id=str(uuid.UUID(int=9)))

    listed = (await http.get("/api/v1/attempts", headers=AUTH)).json()
    assert [i["attempt_id"] for i in listed["items"]] == [str(uuid.UUID(int=n)) for n in (2, 3, 1)]
    assert listed["total"] == 3
    assert {i["course_id"] for i in listed["items"]} == {"DU-B-bn"}  # so a phone can bring them back (F132)
    paged = (await http.get("/api/v1/attempts?per_page=1&page=2", headers=AUTH)).json()
    assert [i["attempt_id"] for i in paged["items"]] == [str(uuid.UUID(int=3))] and paged["total"] == 3
    for query, total in [("course_id=DU-B-bn", 3), ("course_id=DU-A-en", 0), (f"note_code={BN}", 3),
                         ("note_code=DU_A_2025-26_EN", 0)]:  # fmt: skip
        assert (await http.get(f"/api/v1/attempts?{query}", headers=AUTH)).json()["total"] == total
    assert (await http.get("/api/v1/attempts?per_page=101", headers=AUTH)).status_code == 422
    assert (await http.get("/api/v1/attempts?page=10001", headers=AUTH)).status_code == 422


async def test_review_rows_follow_the_paper_number_not_the_id(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    # Real ids sort in paper order, which would hide ordering by id: swap the first two questions' numbers.
    first, second = list(key())[:2]
    for qid, num in [(first, 999), (second, 1), (first, 2)]:
        await db_session.execute(update(Question).where(Question.id == qid).values(num=num))
    await db_session.commit()
    await post(http)
    rows = (await http.get(f"/api/v1/attempts/{uuid.UUID(int=1)}", headers=AUTH)).json()["answers"]
    assert [r["question_id"] for r in rows[:2]] == [second, first] and [r["num"] for r in rows[:2]] == [1, 2]


# --- robustness -----------------------------------------------------------------------------------------------------


async def test_a_cached_learner_whose_row_is_gone_can_still_submit(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    assert (await http.get("/api/v1/me", headers=AUTH)).status_code == 200  # identity now cached
    await db_session.execute(delete(Learner).where(Learner.uid == UID))
    await db_session.commit()

    response = await post(http)

    assert response.status_code == 200, response.text
    await committed(db_session)
    assert await db_session.get(Learner, UID) is not None


async def test_a_database_outage_is_503_and_stores_nothing(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    monkeypatch: pytest.MonkeyPatch,
    imported: None,
) -> None:
    async def down(*_: Any) -> bool:
        raise OperationalError("INSERT", {}, ConnectionResetError("gone"))

    monkeypatch.setattr(repo, "insert_attempt", down)
    response = await post(http)
    assert response.status_code == 503 and error(response)["code"] == "db_unavailable"
    await committed(db_session)
    assert await count(db_session, Attempt) == 0


async def test_a_constraint_error_is_a_500_not_a_retryable_503(
    app: FastAPI, c365: respx.MockRouter, monkeypatch: pytest.MonkeyPatch, imported: None
) -> None:
    async def bug(*_: Any) -> bool:
        raise IntegrityError("INSERT", {}, ValueError("check violated"))

    monkeypatch.setattr(repo, "insert_attempt", bug)
    transport = httpx.ASGITransport(app=app, raise_app_exceptions=False)
    async with httpx.AsyncClient(transport=transport, base_url="http://course.test") as client:
        response = await client.post("/api/v1/attempts", json=body(), headers=AUTH)
    assert response.status_code == 500 and error(response)["code"] == "internal_error"


@pytest.mark.parametrize("target", ["list_attempts", "get_attempt"])
async def test_a_database_outage_on_reads_is_503(
    target: str, http: httpx.AsyncClient, c365: respx.MockRouter, monkeypatch: pytest.MonkeyPatch, imported: None
) -> None:
    assert (await http.get("/api/v1/me", headers=AUTH)).status_code == 200  # identity cached: only reads remain

    async def down(*_: Any, **__: Any) -> Any:
        raise OperationalError("SELECT", {}, ConnectionResetError("gone"))

    monkeypatch.setattr(repo, target, down)
    path = "/api/v1/attempts" if target == "list_attempts" else f"/api/v1/attempts/{uuid.UUID(int=1)}"
    response = await http.get(path, headers=AUTH)
    assert response.status_code == 503 and error(response)["code"] == "db_unavailable"


async def test_a_paper_that_cannot_be_graded_is_a_server_error_and_stores_nothing(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    monkeypatch: pytest.MonkeyPatch,
    logs: io.StringIO,
    imported: None,
) -> None:
    def broken(*_: Any) -> Any:
        raise GradingError("negative_marking 0.333 has more than 2 decimal places")

    monkeypatch.setattr(attempt_service, "grade", broken)
    response = await post(http)
    assert response.status_code == 500 and error(response)["code"] == "internal_error"  # not 422: keep it queued
    assert '"grading_failed"' in logs.getvalue() and "0.333" not in logs.getvalue()  # no message text in logs
    await committed(db_session)
    assert await count(db_session, Attempt) == 0


def test_the_app_will_not_start_with_rules_it_cannot_use(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    rules = json.loads((content_dir() / "grading" / "rules.json").read_text(encoding="utf-8"))
    bad = tmp_path / "rules.json"
    bad.write_text(json.dumps({**rules, "rounding": "half_even"}), encoding="utf-8")
    monkeypatch.setattr(main_module, "GRADING_RULES", bad)
    with pytest.raises(GradingError, match="rounding"):
        create_app(Settings(_env_file=None, app_env="ci"))
    bad.write_text(json.dumps({**rules, "mark_decimals": 3}), encoding="utf-8")
    with pytest.raises(GradingError, match=r"attempt\.mark stores 2"):
        create_app(Settings(_env_file=None, app_env="ci"))
    monkeypatch.setattr(main_module, "GRADING_RULES", tmp_path / "missing.json")
    with pytest.raises(FileNotFoundError):
        create_app(Settings(_env_file=None, app_env="ci"))


def test_the_service_grades_with_the_checked_copy_of_the_rules() -> None:
    assert main_module.GRADING_RULES.read_bytes() == (content_dir() / "grading" / "rules.json").read_bytes()
