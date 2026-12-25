"""F021: GET /api/v1/me/progress?course_id=: accuracy by subject, mock count, best and last mark per set, readiness
components A (last 3 mocks) and C (coverage).

Attempts are submitted through the real POST /api/v1/attempts on the imported DU_B paper (60 questions, 2 held), so
every number comes from stored attempts (FR-7.1). Expected readiness comes from the shared engine; the clock is
fixed."""

# ruff: noqa: F401, F811  -- the attempts tests' fixtures (c365, catalog, imported) are imported and used by name

import json
import uuid
from collections.abc import AsyncIterator
from datetime import UTC, datetime
from decimal import Decimal
from fractions import Fraction
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI, Request
from sqlalchemy import update
from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import SessionDep, get_session
from app.domain.readiness import readiness
from app.importer.paths import bundles_dir
from app.main import create_app
from app.modules.content.models import Question, QuestionSet
from app.modules.courses.models import Course
from app.modules.progress import repo
from app.modules.progress.service import ProgressService, get_progress_service, percent_text
from tests.importer.test_import_cli import page, run
from tests.modules.attempts.test_attempts import (
    AUTH,
    BN,
    C365,
    HELD,
    OTHER,
    c365,
    catalog,
    expected,
    imported,
    key,
    post,
    sheet,
    wrong,
)

EN = "DU_A_2025-26_EN"
NOW = datetime(2026, 12, 23, 12, 0, tzinfo=UTC)
PROGRESS = "/api/v1/me/progress?course_id=DU-B-bn"


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    application = create_app(Settings(_env_file=None, app_env="ci", c365_api_base=C365, c365_me_cache_seconds=60))

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    def fixed_clock(request: Request, session: SessionDep) -> ProgressService:
        return ProgressService(session, request.app.state.readiness_rules, clock=lambda: NOW)

    application.dependency_overrides[get_session] = same_session
    application.dependency_overrides[get_progress_service] = fixed_clock
    return application


@pytest.fixture
async def http(app: FastAPI) -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://course.test") as client:
        yield client
    await app.state.c365_client.aclose()


def full_key() -> dict[str, str | None]:
    return {qid: (a or "A") for qid, a in key().items()}


async def mock(http: httpx.AsyncClient, n: int, answers: dict[str, str | None], start: str, end: str,
               headers: dict[str, str] = AUTH, **changes: Any) -> dict[str, Any]:  # fmt: skip
    response = await post(http, headers, attempt_id=str(uuid.UUID(int=n)), answers=answers, started_at=start,
                          submitted_at=end, **changes)  # fmt: skip
    assert response.status_code == 200, response.text
    return dict(response.json())


async def progress(http: httpx.AsyncClient, path: str = PROGRESS) -> dict[str, Any]:
    response = await http.get(path, headers=AUTH)
    assert response.status_code == 200, response.text
    return dict(response.json())


def readiness_of(app: FastAPI, percents: list[str], coverage: str, minutes: int) -> int | None:
    return readiness([Decimal(p) for p in percents], Decimal(coverage), minutes, app.state.readiness_rules)


# --- access ---------------------------------------------------------------------------------------------------------


async def test_progress_needs_a_token_and_a_known_course(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    assert (await http.get(PROGRESS)).status_code == 401
    missing = await http.get("/api/v1/me/progress", headers=AUTH)
    assert missing.status_code == 422 and missing.json()["error"]["code"] == "validation_error"
    unknown = await http.get("/api/v1/me/progress?course_id=NOPE", headers=AUTH)
    assert unknown.status_code == 404 and unknown.json()["error"]["code"] == "course_not_found"


async def test_a_new_student_has_no_readiness_and_empty_progress(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    assert await progress(http) == {
        "course_id": "DU-B-bn",
        "mock_count": 0,
        "readiness": None,  # shown as "—", never 0 (Exam_Engine_Spec §6)
        "readiness_inputs": {"accuracy": None, "coverage": "0.0", "minutes_last_7_days": 0},
        "by_subject": [],
        "sets": [],
    }


# --- numbers from stored attempts -----------------------------------------------------------------------------------


async def test_two_mocks_give_counts_best_last_coverage_minutes_and_readiness(
    app: FastAPI,
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    mixed = sheet("rwb")
    first = await mock(http, 1, mixed, "2026-12-23T09:00:00Z", "2026-12-23T09:40:00Z")
    second = await mock(http, 2, full_key(), "2026-12-23T10:00:00Z", "2026-12-23T10:30:00Z")

    got = await progress(http)

    assert got["mock_count"] == 2
    assert got["sets"] == [{"note_code": BN, "mock_count": 2,
                            "best": {k: second[k] for k in ("attempt_id", "release", "mark", "percent",
                                                              "submitted_at")},
                            "last": {k: second[k] for k in ("attempt_id", "release", "mark", "percent",
                                                              "submitted_at")}}]  # fmt: skip
    mean = (Fraction(Decimal(first["percent"])) + Fraction(Decimal(second["percent"]))) / 2
    assert got["readiness_inputs"] == {
        "accuracy": percent_text(mean),
        "coverage": "100.0",  # the second mock answered all 58 scorable questions right
        "minutes_last_7_days": 70,
    }
    assert got["readiness"] == readiness_of(app, [first["percent"], second["percent"]], "100.0", 70)
    want = expected(mixed)
    by_subject = {s["subject"]: s for s in got["by_subject"]}
    for subject, result in want.by_subject.items():
        scorable = result.scored_total
        right = result.right + scorable  # the full-key mock got every scorable question right
        wrong = result.wrong
        assert by_subject[subject] == {
            "subject": subject, "right": right, "wrong": wrong, "answered": right + wrong,
            "accuracy": percent_text(Fraction(right * 100, right + wrong)),
        }  # fmt: skip
    assert [s["subject"] for s in got["by_subject"]] == sorted(by_subject)


async def test_best_is_the_highest_mark_latest_on_a_tie_and_last_is_the_latest(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    top = await mock(http, 1, full_key(), "2026-12-20T09:00:00Z", "2026-12-20T09:40:00Z")
    await mock(http, 2, sheet("w"), "2026-12-21T09:00:00Z", "2026-12-21T09:40:00Z")
    tie = await mock(http, 3, full_key(), "2026-12-22T09:00:00Z", "2026-12-22T09:40:00Z")
    low = await mock(http, 4, sheet("b"), "2026-12-23T09:00:00Z", "2026-12-23T09:40:00Z")

    s = (await progress(http))["sets"][0]

    assert s["mock_count"] == 4
    assert s["best"]["attempt_id"] == tie["attempt_id"] != top["attempt_id"]
    assert s["last"]["attempt_id"] == low["attempt_id"] and s["last"]["mark"] == "0.00"


async def test_accuracy_a_uses_only_the_last_three_mocks(
    app: FastAPI,
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    percents = []
    for n, answers in enumerate([full_key(), sheet("w"), sheet("rw"), sheet("rrw")], start=1):
        result = await mock(http, n, answers, f"2026-12-2{n}T09:00:00Z", f"2026-12-2{n}T09:10:00Z")
        percents.append(result["percent"])

    got = await progress(http)

    last3 = sum((Fraction(Decimal(p)) for p in percents[1:]), Fraction(0)) / 3
    assert got["readiness_inputs"]["accuracy"] == percent_text(last3)  # the 100% first mock no longer counts
    assert got["readiness"] == readiness_of(app, percents, got["readiness_inputs"]["coverage"],
                                            got["readiness_inputs"]["minutes_last_7_days"])  # fmt: skip


async def test_held_and_blank_answers_are_not_answers(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    answers: dict[str, str | None] = {h: "A" for h in HELD}  # only held questions answered, the rest blank
    await mock(http, 1, answers, "2026-12-23T09:00:00Z", "2026-12-23T09:40:00Z")
    got = await progress(http)
    assert got["by_subject"] == [] and got["readiness_inputs"]["coverage"] == "0.0"


async def test_coverage_counts_each_question_answered_right_once(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    first = next(qid for qid in key() if qid not in HELD)
    for n in (1, 2):  # the same question right twice counts once
        await mock(http, n, {first: key()[first]}, "2026-12-23T09:00:00Z", "2026-12-23T09:01:00Z")
    assert (await progress(http))["readiness_inputs"]["coverage"] == percent_text(Fraction(100, 58))  # 1.7


async def test_a_bonus_question_without_a_key_is_left_out_of_coverage(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    imported: None,
) -> None:
    """Q-14, F078: it can never be answered right, so it is not in the denominator (58 scorable → 57); the catalog
    reports it as bonus only."""
    first, other = [qid for qid in key() if qid not in HELD][:2]
    await db_session.execute(update(Question).where(Question.id == other).values(bonus=True, answer=None))
    await db_session.commit()
    await mock(http, 1, {first: key()[first]}, "2026-12-23T09:00:00Z", "2026-12-23T09:01:00Z")

    assert (await progress(http))["readiness_inputs"]["coverage"] == percent_text(Fraction(100, 57))  # 1.8
    detail = (await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)).json()
    assert detail["sets"][0]["bonus_only_count"] == 1


async def test_practice_counts_for_accuracy_and_coverage_but_is_not_a_mock(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    a, b = [qid for qid in key() if qid not in HELD][:2]
    await mock(http, 1, {a: key()[a], b: wrong(key()[b])}, "2026-12-23T06:00:00Z", "2026-12-23T11:00:00Z",
               mode="practice")  # fmt: skip

    got = await progress(http)

    assert got["mock_count"] == 0 and got["readiness"] is None and got["sets"] == []
    assert sum(s["right"] for s in got["by_subject"]) == 1 and sum(s["wrong"] for s in got["by_subject"]) == 1
    assert got["readiness_inputs"]["coverage"] == percent_text(Fraction(100, 58))
    assert got["readiness_inputs"]["minutes_last_7_days"] == 180  # a 5-hour practice counts 180 minutes (Q-15)


async def test_minutes_count_only_the_last_7_days(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    await mock(http, 1, sheet(), "2026-12-16T11:00:00Z", "2026-12-16T11:59:59Z")  # just over 7 days before NOW
    await mock(http, 2, sheet(), "2026-12-16T11:40:00Z", "2026-12-16T12:00:00Z")  # exactly 7 days before: counts
    got = await progress(http)
    assert got["mock_count"] == 2 and got["readiness_inputs"]["minutes_last_7_days"] == 20


async def test_only_my_attempts_and_only_this_course_count(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    await mock(http, 9, full_key(), "2026-12-23T09:00:00Z", "2026-12-23T09:40:00Z", headers=OTHER)
    en = EN
    await mock(http, 1, {}, "2026-12-23T09:00:00Z", "2026-12-23T09:40:00Z", note_code=en, release="v2-2026-12-13")

    mine = await progress(http)
    other_course = await progress(http, "/api/v1/me/progress?course_id=DU-A-en")

    assert mine["mock_count"] == 0 and mine["by_subject"] == []
    # another learner's all-right mock covers nothing of mine
    assert mine["readiness_inputs"]["coverage"] == "0.0" and mine["readiness"] is None
    assert (
        mine["readiness_inputs"]["minutes_last_7_days"] == 0
        and other_course["readiness_inputs"]["minutes_last_7_days"] == 40
    )
    assert other_course["mock_count"] == 1 and other_course["sets"][0]["note_code"] == en


async def test_a_question_right_on_an_older_release_still_counts_for_coverage(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    catalog: Any,
    imported: None,
) -> None:
    first = next(qid for qid in key() if qid not in HELD)
    await mock(http, 1, {first: key()[first]}, "2026-12-23T09:00:00Z", "2026-12-23T09:01:00Z")  # on v1
    newer = page(BN, '"release_version": "v1 (14 Dec 2026)"', '"release_version": "v2 (20 Dec 2026)"')
    await run(db_session, catalog, pages={BN: newer})  # v2 is current now, same question ids

    got = await progress(http)

    assert got["readiness_inputs"]["coverage"] == percent_text(Fraction(100, 58))
    assert got["sets"][0]["best"]["release"] == "v1-2026-12-14"
    # the old release's answer still counts once, with its subject from that release's question row
    assert sum(s["right"] for s in got["by_subject"]) == 1 and sum(s["wrong"] for s in got["by_subject"]) == 0


async def test_a_mock_on_a_set_hidden_later_still_counts(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    imported: None,
) -> None:
    await mock(http, 1, sheet(), "2026-12-23T09:00:00Z", "2026-12-23T09:40:00Z")
    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == BN).values(status="DRAFT"))

    got = await progress(http)

    assert got["mock_count"] == 1 and got["sets"][0]["note_code"] == BN
    assert got["readiness_inputs"]["minutes_last_7_days"] == 40
    assert got["readiness_inputs"]["coverage"] == "0.0"  # no visible set, so no scorable questions to cover


async def test_an_inactive_course_is_404(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    imported: None,
) -> None:
    await db_session.execute(update(Course).where(Course.id == "DU-B-bn").values(is_active=False))
    response = await http.get(PROGRESS, headers=AUTH)
    assert response.status_code == 404 and response.json()["error"]["code"] == "course_not_found"


async def test_a_submitted_at_after_now_is_not_minutes_studied(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
) -> None:
    await mock(http, 1, sheet(), "2026-12-24T09:00:00Z", "2026-12-24T09:40:00Z")  # a phone clock a day ahead
    got = await progress(http)
    assert got["mock_count"] == 1 and got["readiness_inputs"]["minutes_last_7_days"] == 0


async def test_coverage_of_a_two_set_course_is_over_both_sets(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    imported: None,
) -> None:
    # one course holding both fixture sets, like DU-A-bn holds 2024-25 and 2025-26 (the importer refuses a set in a
    # course of another unit or language, so the second set is moved after import)
    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == EN).values(course_id="DU-B-bn"))
    scorable = 0
    for note_code in (BN, EN):
        (path,) = bundles_dir().glob(f"{note_code}@*.json")
        scorable += sum(1 for q in json.loads(path.read_text(encoding="utf-8"))["questions"] if not q["held"])
    first = next(qid for qid in key() if qid not in HELD)
    await mock(http, 1, {first: key()[first]}, "2026-12-23T09:00:00Z", "2026-12-23T09:05:00Z", mode="practice")

    got = await progress(http)

    assert scorable == 58 + 86  # held excluded in both sets
    assert got["readiness_inputs"]["coverage"] == percent_text(Fraction(100, scorable)) == "0.7"


async def test_a_database_outage_is_503(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    monkeypatch: pytest.MonkeyPatch,
    imported: None,
) -> None:
    assert (await http.get("/api/v1/me", headers=AUTH)).status_code == 200

    async def down(*_: Any, **__: Any) -> Any:
        raise OperationalError("SELECT", {}, ConnectionResetError("gone"))

    monkeypatch.setattr(repo, "mocks", down)
    response = await http.get(PROGRESS, headers=AUTH)
    assert response.status_code == 503 and response.json()["error"]["code"] == "db_unavailable"
