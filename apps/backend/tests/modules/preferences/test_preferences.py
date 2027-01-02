"""F134: a student's choices kept with their account. Campus365 is mocked."""

# ruff: noqa: F401, F811  -- the attempts tests' fixtures are used by name

from typing import Any

import httpx
import pytest
import respx
from sqlalchemy import func, select
from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.preferences import repo
from app.modules.preferences.models import LearnerPreferences
from tests.modules.attempts.test_attempts import AUTH, OTHER, app, c365, committed, http, logs

PATH = "/api/v1/me/preferences"


async def save(http: httpx.AsyncClient, choices: dict[str, Any], headers: dict[str, str] = AUTH) -> int:
    return (await http.patch(PATH, json={"choices": choices}, headers=headers)).status_code


async def read(http: httpx.AsyncClient, headers: dict[str, str] = AUTH) -> Any:
    response = await http.get(PATH, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()["choices"]


async def test_they_come_back_as_they_were_and_only_to_their_student(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    assert (await http.get(PATH, headers=AUTH)).json() == {"saved": False, "choices": {}}
    mine = {
        "targetCourseId": "JU-D-bn",
        "savedPapers": '["JU_D_2021-22_S2"]',
        "language": "en",
        "reminderTime": "20:00",
    }
    assert await save(http, mine) == 204
    await committed(db_session)
    assert await read(http) == mine
    assert await read(http, OTHER) == {}


async def test_a_change_leaves_the_others_and_null_is_back_to_the_default(
    http: httpx.AsyncClient, c365: respx.MockRouter
) -> None:
    await save(http, {"language": "en", "theme": "dark"})
    await save(http, {"savedPapers": "[]"})
    assert await read(http) == {"language": "en", "theme": "dark", "savedPapers": "[]"}
    await save(http, {"theme": None})
    assert await read(http) == {"language": "en", "savedPapers": "[]"}
    await save(http, {"language": None}, OTHER)  # the first change of all can be a default
    assert (await http.get(PATH, headers=OTHER)).json() == {"saved": True, "choices": {}}


@pytest.mark.parametrize("choices", [{}, {"token": "x"}, {"language": ""}, {"theme": 1}, {"savedPapers": "x" * 20_001}])
async def test_nothing_else_is_ever_kept(
    choices: dict[str, Any], http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    assert await save(http, choices) == 422
    assert await db_session.scalar(select(func.count()).select_from(LearnerPreferences)) == 0


async def test_they_go_with_the_students_data(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter
) -> None:
    await save(http, {"language": "en"})
    assert (await http.delete("/api/v1/me", headers=AUTH)).status_code == 204
    assert await db_session.scalar(select(func.count()).select_from(LearnerPreferences)) == 0


async def test_a_token_is_needed_and_a_database_out_of_reach_is_a_503(
    http: httpx.AsyncClient, c365: respx.MockRouter, monkeypatch: pytest.MonkeyPatch
) -> None:
    assert (await http.get(PATH)).status_code == 401
    assert (await http.patch(PATH, json={"choices": {"language": "en"}})).status_code == 401

    async def down(*_: Any) -> None:
        raise OperationalError("select", {}, Exception("down"))

    monkeypatch.setattr(repo, "choices", down)
    monkeypatch.setattr(repo, "change", down)
    assert (await http.get(PATH, headers=AUTH)).status_code == 503
    assert await save(http, {"language": "en"}) == 503
