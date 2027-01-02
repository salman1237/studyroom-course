"""F129: XP for stored work, practice from the question bank handed in, and the leaderboards. Campus365 is mocked;
attempts go in through the real POST /api/v1/attempts."""

# ruff: noqa: F401, F811  -- the attempts tests' fixtures (app, http, c365, catalog, imported) are used by name

import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import func, select, update
from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.domain.ranked import RankedSets
from app.modules.attempts.models import Attempt
from app.modules.content.models import QuestionSet
from app.modules.learners.models import Learner
from app.modules.xp import repo
from app.modules.xp.models import BankPractice, BankPracticeAnswer, XpEvent
from tests.modules.attempts.test_attempts import (
    AUTH,
    OTHER,
    OTHER_UID,
    UID,
    app,
    body,
    c365,
    catalog,
    committed,
    http,
    imported,
    key,
    logs,
    post,
    wrong,
)
from tests.modules.bank.test_bank_api import bank

COURSE = "DU-B-bn"


def scorable() -> list[str]:
    return [qid for qid, answer in key().items() if answer is not None][10:40]  # well past the held ones


async def drill(http: httpx.AsyncClient, answers: dict[str, str | None], **changes: Any) -> int:
    response = await post(http, mode="drill", answers=answers, client_result=None,
                          attempt_id=str(uuid.uuid4()), **changes)  # fmt: skip
    assert response.status_code == 200, response.text
    xp: int = response.json()["xp"]
    return xp


async def mock(http: httpx.AsyncClient, answers: dict[str, str | None], **changes: Any) -> dict[str, Any]:
    response = await post(http, answers=answers, client_result=None, attempt_id=str(uuid.uuid4()), **changes)
    assert response.status_code == 200, response.text
    out: dict[str, Any] = response.json()
    return out


async def practise(
    http: httpx.AsyncClient, answers: dict[str, str | None], headers: dict[str, str] = AUTH, **changes: Any
) -> httpx.Response:
    payload = {"practice_id": str(uuid.uuid4()), "answers": answers, "seconds": 60, **changes}
    return await http.post("/api/v1/bank/practices", json=payload, headers=headers)


async def board(http: httpx.AsyncClient, headers: dict[str, str] = AUTH, **params: Any) -> dict[str, Any]:
    response = await http.get("/api/v1/leaderboard", params=params, headers=headers)
    assert response.status_code == 200, response.text
    out: dict[str, Any] = response.json()
    return out


async def give(session: AsyncSession, name: str, points: int, unit: str | None = None, days_ago: int = 0) -> None:
    uid = f"uid-{name}"
    if await session.get(Learner, uid) is None:
        session.add(Learner(uid=uid, username=name))
        await session.flush()
    at = datetime.now(UTC) - timedelta(days=days_ago)
    session.add(XpEvent(uid=uid, ref=str(uuid.uuid4()), kind="mock", points=points, unit=unit,
                        source_id=uuid.uuid4(), at=at))  # fmt: skip
    await session.flush()


# --- papers


async def test_a_drill_earns_for_each_question_right_for_the_first_time(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    a, b, c = scorable()[:3]
    answers = {a: key()[a], b: wrong(key()[b]), c: None}
    assert await drill(http, answers) == 2
    assert await drill(http, answers) == 0  # the same questions again
    assert await drill(http, {b: key()[b]}) == 3  # the mistake put right
    assert await drill(http, {b: key()[b]}) == 0


async def test_the_same_hand_in_twice_earns_once_and_says_the_same(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    a = scorable()[0]
    sent: dict[str, Any] = {"mode": "drill", "answers": {a: key()[a]}, "client_result": None}
    first, second = await post(http, **sent), await post(http, **sent)
    assert first.json()["xp"] == second.json()["xp"] == 2
    await committed(db_session)
    assert await repo.points(db_session, UID) == 2


async def test_a_mock_earns_20_and_half_its_percentage_then_10_once_a_day(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    first = await mock(http, key())
    assert first["percent"] == "100.0" and first["xp"] == 70
    assert (await mock(http, key()))["xp"] == 10
    assert (await mock(http, key()))["xp"] == 0


async def test_an_almost_empty_mock_earns_nothing_and_the_paper_can_still_earn(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    a = scorable()[0]
    assert (await mock(http, {a: key()[a]}))["xp"] == 0
    assert (await mock(http, key()))["xp"] == 70


async def test_a_mock_and_a_practice_on_one_day_earn_10_more(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, bank: None
) -> None:
    await mock(http, key())
    assert (await practise(http, {"Q1": "A"})).json()["xp"] == 10  # wrong: only the day's
    assert (await practise(http, {"Q1": "A"})).json()["xp"] == 0


async def test_a_failure_to_count_xp_never_costs_the_attempt(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None,
    monkeypatch: pytest.MonkeyPatch,
) -> None:  # fmt: skip
    async def broken(*_: Any, **__: Any) -> None:
        raise OperationalError("select", {}, Exception("down"))

    monkeypatch.setattr(repo, "add_events", broken)
    a = scorable()[0]
    assert await drill(http, {a: key()[a]}) == 0
    await committed(db_session)
    assert await db_session.scalar(select(func.count()).select_from(Attempt)) == 1


# --- the question bank


async def test_a_bank_practice_is_graded_here_stored_and_earns(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None, bank: None
) -> None:
    # Q1 right; Q2 right but its answer isn't verified; Q3 skipped; Q4 by its second accepted option; HELD left out
    sent = {"Q1": "B", "Q2": "B", "Q3": None, "Q4": "C", "HELD": "B"}
    response = await practise(http, sent, course_id=COURSE)
    assert response.status_code == 200, response.text
    out = response.json()
    assert (out["right"], out["wrong"], out["skipped"], out["xp"]) == (3, 0, 1, 4)
    await committed(db_session)
    stored = await db_session.scalar(select(BankPractice))
    assert stored is not None and (stored.uid, stored.course_id, stored.seconds) == (UID, COURSE, 60)
    assert set(await db_session.scalars(select(BankPracticeAnswer.question_id))) == {"Q1", "Q2", "Q3", "Q4"}
    assert set(await db_session.scalars(select(XpEvent.unit))) == {"DU-B"}


async def test_a_bank_practice_sent_again_is_stored_once_and_anothers_id_is_refused(
    http: httpx.AsyncClient, c365: respx.MockRouter, bank: None
) -> None:
    sent: dict[str, Any] = {"practice_id": str(uuid.uuid4())}
    first, again = await practise(http, {"Q1": "B"}, **sent), await practise(http, {"Q1": "B"}, **sent)
    assert first.json() == again.json() and first.json()["xp"] == 2
    other = await practise(http, {"Q1": "B"}, OTHER, **sent)
    assert other.status_code == 409 and other.json()["error"]["code"] == "practice_conflict"


async def test_a_bank_mistake_put_right_earns_3(http: httpx.AsyncClient, c365: respx.MockRouter, bank: None) -> None:
    assert (await practise(http, {"Q1": "A"})).json()["xp"] == 0
    assert (await practise(http, {"Q1": "B"})).json()["xp"] == 3


@pytest.mark.parametrize(
    "answers", [{}, {"Q1": "Z"}, {"Q1": "E"}, {"NOPE": "A"}, {"HELD": "A"}, {f"Q{i}": "A" for i in range(51)}]
)
async def test_a_bank_practice_that_makes_no_sense_is_refused(
    answers: dict[str, Any], http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, bank: None
) -> None:
    response = await practise(http, answers)
    assert response.status_code == 422, response.text
    assert await db_session.scalar(select(func.count()).select_from(BankPractice)) == 0


async def test_the_daily_limit_holds(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, bank: None
) -> None:
    await practise(http, {"Q1": "A"})
    db_session.add(XpEvent(uid=UID, ref="b:x", kind="right", points=298, source_id=uuid.uuid4()))
    await db_session.flush()
    assert (await practise(http, {"Q3": "B", "Q4": "B"})).json()["xp"] == 2  # only one of the two fits


async def test_what_the_limit_left_out_earns_on_another_day(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, bank: None
) -> None:
    await practise(http, {"Q3": "A"})
    today = XpEvent(uid=UID, ref="b:x", kind="right", points=300, source_id=uuid.uuid4())
    db_session.add(today)
    await db_session.flush()
    assert (await practise(http, {"Q1": "B", "Q3": "B"})).json()["xp"] == 0
    today.at = datetime.now(UTC) - timedelta(days=1)
    await db_session.flush()
    assert (await practise(http, {"Q1": "B", "Q3": "B"})).json()["xp"] == 5  # 2, and 3 for the old mistake


async def test_only_skipping_is_no_practice(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, bank: None
) -> None:
    await practise(http, {"Q1": None})
    assert (await mock(http, key()))["xp"] == 70


async def test_a_paper_and_its_twin_in_the_other_language_are_one(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    await db_session.execute(update(QuestionSet).values(twin_note_code="DU_A_2025-26"))
    db_session.add(Learner(uid=UID, username="test_student"))
    await db_session.flush()
    first = XpEvent(uid=UID, ref="mock:DU_A_2025-26", kind="mock", points=50, source_id=uuid.uuid4())
    db_session.add(first)
    await db_session.flush()
    assert (await mock(http, key()))["xp"] == 10


async def test_a_database_out_of_reach_is_a_503(
    http: httpx.AsyncClient, c365: respx.MockRouter, monkeypatch: pytest.MonkeyPatch
) -> None:
    async def down(*_: Any, **__: Any) -> None:
        raise OperationalError("select", {}, Exception("down"))

    for name in ("board", "points", "get_practice", "set_on_board"):
        monkeypatch.setattr(repo, name, down)
    sent: list[tuple[str, str, dict[str, Any] | None]] = [
        ("GET", "/leaderboard", None),
        ("GET", "/me/xp", None),
        ("POST", "/bank/practices", {"practice_id": str(uuid.uuid4()), "answers": {"Q1": "A"}}),
        ("POST", "/me/leaderboard", {"visible": False}),
    ]
    for method, path, body_ in sent:
        response = await http.request(method, f"/api/v1{path}", json=body_, headers=AUTH)
        assert response.status_code == 503, path


# --- the boards


async def test_the_boards_by_week_month_and_all_time(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    await give(db_session, "new", 30)
    await give(db_session, "old", 500, days_ago=40)
    week = (await board(http))["entries"]
    assert [(e["rank"], e["username"], e["total_points"]) for e in week] == [
        (1, "new", 30), (2, "old", 0), (2, "test_student", 0),
    ]  # fmt: skip
    assert [e["total_points"] for e in (await board(http, timeframe="monthly"))["entries"]] == [30, 0, 0]
    everything = await board(http, timeframe="all")
    assert [(e["rank"], e["username"]) for e in everything["entries"]] == [(1, "old"), (2, "new"), (3, "test_student")]
    assert everything["total_participants"] == 3


async def test_everyone_who_signed_in_is_listed_before_any_xp_and_sees_what_the_next_place_needs(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    await board(http, OTHER)  # signed in, and did nothing
    await give(db_session, "busy", 12)
    found = await board(http)
    assert [(e["username"], e["total_points"]) for e in found["entries"]] == [
        ("busy", 12), ("other", 0), ("test_student", 0),
    ]  # fmt: skip
    assert (found["current_user_entry"]["rank"], found["points_to_next"]) == (2, 12)


async def test_equal_xp_shares_a_place_and_mine_says_how_far_the_next_is(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, bank: None
) -> None:
    await practise(http, {"Q1": "B"})  # 2 for me
    for name, points in (("b", 9), ("a", 9), ("top", 40)):
        await give(db_session, name, points)
    found = await board(http, per_page=2)
    assert [(e["rank"], e["username"]) for e in found["entries"]] == [(1, "top"), (2, "a")]
    mine = found["current_user_entry"]
    assert (mine["rank"], mine["total_points"], mine["is_current_user"]) == (4, 2, True)
    assert found["points_to_next"] == 7
    second = await board(http, per_page=2, page=2)
    assert [(e["rank"], e["is_current_user"]) for e in second["entries"]] == [(2, False), (4, True)]


async def test_console_staff_are_listed_only_once_they_earned_xp(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, app: FastAPI, bank: None
) -> None:
    app.state.guide_admin_uids = frozenset({OTHER_UID})
    await board(http, OTHER)  # has a learner row, as from a console sign-in
    assert [e["username"] for e in (await board(http))["entries"]] == ["test_student"]
    await practise(http, {"Q1": "B"}, OTHER)
    assert [e["username"] for e in (await board(http))["entries"]] == ["other", "test_student"]


async def test_the_board_of_a_unit_counts_only_its_own_xp(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    await give(db_session, "both", 5, unit="DU-B")
    await give(db_session, "both", 50, unit="JU-D")
    found = await board(http, course_id=COURSE)
    assert found["unit"] == "DU-B" and [e["total_points"] for e in found["entries"]] == [5]
    missing = await http.get("/api/v1/leaderboard", params={"course_id": "XX-Z-bn"}, headers=AUTH)
    assert missing.status_code == 404


async def test_a_student_can_leave_the_boards_and_come_back(
    http: httpx.AsyncClient, c365: respx.MockRouter, bank: None
) -> None:
    await practise(http, {"Q1": "B"})
    assert [e["username"] for e in (await board(http, OTHER))["entries"]] == ["test_student", "other"]
    gone = await http.post("/api/v1/me/leaderboard", json={"visible": False}, headers=AUTH)
    assert gone.status_code == 204
    assert [e["username"] for e in (await board(http, OTHER))["entries"]] == ["other"]
    mine = await board(http)
    assert mine["current_user_entry"] is None and mine["visible"] is False
    assert (await http.get("/api/v1/me/xp", headers=AUTH)).json()["total"] == 2  # still counted for them
    await http.post("/api/v1/me/leaderboard", json={"visible": True}, headers=AUTH)
    assert (await board(http))["current_user_entry"]["rank"] == 1


async def test_a_board_shows_no_user_id_and_no_email(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    await give(db_session, "test@example.com", 5)
    response = await http.get("/api/v1/leaderboard", headers=AUTH)
    assert response.json()["entries"][0]["username"] == "te…"
    assert "example.com" not in response.text and "uid-" not in response.text


async def test_my_xp_says_what_earns_how_much(http: httpx.AsyncClient, c365: respx.MockRouter, bank: None) -> None:
    await practise(http, {"Q1": "B"})
    mine = (await http.get("/api/v1/me/xp", headers=AUTH)).json()
    assert (mine["total"], mine["week"], mine["today"], mine["visible"]) == (2, 2, 2, True)
    assert mine["rules"] == {"right": 2, "fixed": 3, "mock": 20, "mock_again": 10, "both": 10, "practice_a_day": 300}


async def test_deleting_my_data_deletes_my_xp_and_bank_practice(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, bank: None
) -> None:
    await practise(http, {"Q1": "B"})
    assert (await http.delete("/api/v1/me", headers=AUTH)).status_code == 204
    for table in (XpEvent, BankPractice, BankPracticeAnswer):
        assert await db_session.scalar(select(func.count()).select_from(table)) == 0
    assert (await board(http))["visible"] is True  # they didn't leave the board


@pytest.mark.parametrize(
    ("method", "path"),
    [("POST", "/bank/practices"), ("GET", "/leaderboard"), ("GET", "/me/xp"), ("POST", "/me/leaderboard")],
)
async def test_every_xp_route_needs_a_token(
    method: str, path: str, http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    assert (await http.request(method, f"/api/v1{path}", json={})).status_code == 401
