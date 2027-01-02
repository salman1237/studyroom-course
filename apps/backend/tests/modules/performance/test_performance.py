"""F133: GET /api/v1/me/performance, one student over everything stored. Attempts and practices go in through the real
routes; Campus365 is mocked."""

# ruff: noqa: F401, F811  -- other tests' fixtures are used by name

import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import pytest
import respx
from sqlalchemy import update
from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.domain.xp import day_of
from app.modules.performance import repo
from app.modules.xp.models import BankPractice
from tests.modules.attempts.test_attempts import AUTH, OTHER, app, c365, catalog, http, imported, key, logs, wrong
from tests.modules.bank.test_bank_api import bank
from tests.modules.xp.test_xp_api import drill, mock, practise, scorable

PATH = "/api/v1/me/performance"


async def mine(http: httpx.AsyncClient, headers: dict[str, str] = AUTH) -> dict[str, Any]:
    response = await http.get(PATH, headers=headers)
    assert response.status_code == 200, response.text
    out: dict[str, Any] = response.json()
    return out


def today(hour_ago: int = 1) -> dict[str, str]:
    end = datetime.now(UTC) - timedelta(minutes=hour_ago)
    return {"started_at": (end - timedelta(minutes=10)).isoformat(), "submitted_at": end.isoformat()}


async def test_nothing_done_yet(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    empty = await mine(http)
    assert (empty["answered"], empty["accuracy"], empty["minutes"], empty["active_days"]) == (0, None, 0, 0)
    assert empty["mocks"] == {"count": 0, "average": None, "best": None}
    assert empty["by_subject"] == [] and empty["days"] == [] and empty["xp"] == 0


async def test_mocks_drills_and_bank_practice_add_up(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, bank: None
) -> None:
    a, b, c = scorable()[:3]
    await drill(http, {a: key()[a], b: wrong(key()[b]), c: None}, **today())
    full = await mock(http, key(), **today())
    answered_in_mock = full["counts"]["right"]
    # Q1 right, Q2 not verified, Q3 (bangla) wrong, Q4 skipped
    await practise(http, {"Q1": "B", "Q2": "B", "Q3": "A", "Q4": None}, seconds=120)
    found = await mine(http)
    assert found["answered"] == answered_in_mock + 2 + 2
    assert found["right"] == answered_in_mock + 1 + 1
    assert found["unverified"] == 1
    assert (found["mocks"]["count"], found["mocks"]["best"]) == (1, "100.0")
    assert (found["drills"], found["bank_practices"]) == (1, 1)
    assert found["minutes"] == 22
    subjects = {s["subject"]: s for s in found["by_subject"]}
    assert subjects["physics"]["answered"] == subjects["physics"]["right"] == 1  # only in the bank
    assert sum(s["answered"] for s in found["by_subject"]) == found["answered"]
    answers = [s["answered"] for s in found["by_subject"]]
    assert answers == sorted(answers, reverse=True)
    assert found["active_days"] in (1, 2)  # two when this runs just after midnight in Dhaka
    assert sum(d["answered"] for d in found["days"]) == found["answered"] + 1  # a day counts the unverified one too
    assert found["xp"] > 0
    assert (await mine(http, OTHER))["answered"] == 0


async def test_days_are_bangladeshs_and_the_last_thirty(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, bank: None
) -> None:
    now = datetime.now(UTC)
    for days_ago in (0, 29, 31):
        practice = str(uuid.uuid4())
        await practise(http, {"Q1": "B"}, practice_id=practice)
        at = now - timedelta(days=days_ago)
        await db_session.execute(
            update(BankPractice).where(BankPractice.id == uuid.UUID(practice)).values(created_at=at)
        )
    found = await mine(http)
    assert [d["day"] for d in found["days"]] == [
        (day_of(now) - timedelta(days=29)).isoformat(), day_of(now).isoformat(),
    ]  # fmt: skip
    assert found["active_days"] == 2 and found["answered"] == 3


async def test_a_long_open_practice_counts_three_hours_at_most(
    http: httpx.AsyncClient, c365: respx.MockRouter, bank: None
) -> None:
    await practise(http, {"Q1": "B"}, seconds=80_000)
    assert (await mine(http))["minutes"] == 180


async def test_it_needs_a_token_and_says_when_the_database_is_out_of_reach(
    http: httpx.AsyncClient, c365: respx.MockRouter, monkeypatch: pytest.MonkeyPatch
) -> None:
    assert (await http.get(PATH)).status_code == 401

    async def down(*_: Any) -> None:
        raise OperationalError("select", {}, Exception("down"))

    monkeypatch.setattr(repo, "mocks", down)
    assert (await http.get(PATH, headers=AUTH)).status_code == 503
