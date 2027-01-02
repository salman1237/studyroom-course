"""F135: which questions go well and badly, from answers sent through the real routes. Campus365 is mocked."""

# ruff: noqa: F401, F811  -- other tests' fixtures are used by name

import copy
import uuid
from typing import Any

import httpx
import pytest
import respx
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.bank.models import BankQuestion
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from tests.modules.admin.test_learners import (
    AS_ADMIN,
    AS_EDITOR,
    AS_NAMELESS,
    AS_OTHER,
    AS_STUDENT,
    UID,
    app,
    c365,
    catalog,
    http,
    imported,
)
from tests.modules.attempts.test_attempts import BN, key, post, wrong
from tests.modules.bank.test_bank_api import bank
from tests.modules.xp.test_xp_api import scorable

PATH = "/api/v1/admin/insights/questions"
MINE = f"/api/v1/admin/insights/students/{UID}/questions"


async def drill(http: httpx.AsyncClient, who: dict[str, str], answers: dict[str, str | None], minute: int = 40) -> None:
    sent = await post(http, who, mode="drill", attempt_id=str(uuid.uuid4()), answers=answers, client_result=None,
                      submitted_at=f"2026-12-23T09:{minute}:00Z")  # fmt: skip
    assert sent.status_code == 200, sent.text


async def practise(http: httpx.AsyncClient, who: dict[str, str], answers: dict[str, str | None]) -> None:
    sent = {"practice_id": str(uuid.uuid4()), "answers": answers}
    assert (await http.post("/api/v1/bank/practices", json=sent, headers=who)).status_code == 200


async def get(http: httpx.AsyncClient, path: str = PATH, **params: Any) -> dict[str, Any]:
    response = await http.get(path, params=params, headers=AS_ADMIN)
    assert response.status_code == 200, response.text
    out: dict[str, Any] = response.json()
    return out


def shares(found: dict[str, Any]) -> list[tuple[str, int, str, str | None]]:
    return [(i["question"]["id"], i["students"], i["accuracy"], i["top_wrong"]) for i in found["items"]]


async def test_a_papers_questions_hardest_first_each_student_once_with_their_first_answer(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    a, b, c = scorable()[:3]
    bad = wrong(key()[b])
    await drill(http, AS_STUDENT, {a: key()[a], b: bad, c: None}, minute=10)
    await drill(http, AS_STUDENT, {b: key()[b]}, minute=20)  # right now: the first answer still counts
    await drill(http, AS_OTHER, {a: key()[a], b: bad})
    await drill(http, AS_NAMELESS, {a: wrong(key()[a]), b: key()[b]})
    found = await get(http)
    assert shares(found) == [(b, 3, "33.3", bad), (a, 3, "66.7", wrong(key()[a]))]
    assert found["total"] == 2
    first = found["items"][0]
    assert first["picked"] == {bad: 2, str(key()[b]): 1}
    question = first["question"]
    assert (question["note_code"], question["source"], question["verified"]) == (BN, "papers", True)
    assert question["right"] == [key()[b]] and question["stem"]["html"] and len(question["options"]) == 4
    assert [i[0] for i in shares(await get(http, order="easiest"))] == [a, b]
    assert (await get(http, at_least=4))["total"] == 0
    assert (await get(http, university="DU"))["total"] == 2
    elsewhere = await get(http, university="JU")
    assert (elsewhere["total"], elsewhere["subjects"]) == (0, [])
    subject = question["subject"]
    assert all(i["question"]["subject"] == subject for i in (await get(http, subject=subject))["items"])
    assert subject in found["subjects"] and found["universities"] == ["DU"]
    assert question["svg"] is None and question["passage"] is None
    assert len((await get(http, per_page=1, page=2))["items"]) == 1


async def test_a_question_put_under_review_is_left_out(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    a = scorable()[0]
    await drill(http, AS_STUDENT, {a: key()[a]})
    await db_session.execute(update(Question).where(Question.id == a).values(held=True))
    await db_session.flush()
    assert (await get(http))["items"] == []


async def test_the_question_bank(http: httpx.AsyncClient, c365: respx.MockRouter, bank: None) -> None:
    await practise(http, AS_STUDENT, {"Q1": "A", "Q2": "B", "Q4": "C"})
    await practise(http, AS_OTHER, {"Q1": "A", "Q4": None})
    found = await get(http, source="bank")
    assert shares(found) == [("Q1", 2, "0.0", "A"), ("Q2", 1, "100.0", None), ("Q4", 1, "100.0", None)]
    shown = {i["question"]["id"]: i["question"] for i in found["items"]}
    assert shown["Q2"]["verified"] is False and shown["Q4"]["right"] == ["B", "C"]
    assert (await get(http, source="bank", university="RU"))["total"] == 2  # Q1 and Q2


async def test_a_corrected_bank_key_marks_the_old_answers_too(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, bank: None
) -> None:
    for who in (AS_STUDENT, AS_OTHER):
        await practise(http, who, {"Q1": "A"})
    assert shares(await get(http, source="bank")) == [("Q1", 2, "0.0", "A")]
    await db_session.execute(update(BankQuestion).where(BankQuestion.id == "Q1").values(answer="A"))
    await db_session.flush()
    found = await get(http, source="bank")
    assert shares(found) == [("Q1", 2, "100.0", None)]
    assert found["items"][0]["question"]["right"] == ["A"]
    assert (await get(http, MINE, source="bank"))["total"] == 0


async def test_a_bank_question_kept_back_since_is_in_neither_list(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, bank: None
) -> None:
    await practise(http, AS_STUDENT, {"Q1": "A", "Q3": "A"})
    await db_session.execute(update(BankQuestion).where(BankQuestion.id == "Q1").values(problems=["reviewed"]))
    await db_session.flush()
    for path in (PATH, MINE):
        found = await get(http, path, source="bank")
        assert ([i["question"]["id"] for i in found["items"]], found["total"]) == (["Q3"], 1)


async def test_answers_to_a_question_that_read_differently_then_are_left_out(
    http: httpx.AsyncClient, db_session: AsyncSession, c365: respx.MockRouter, imported: None
) -> None:
    a, b = scorable()[:2]
    await drill(http, AS_STUDENT, {a: key()[a], b: wrong(key()[b])})
    old = await db_session.scalar(select(QuestionSetRelease).where(QuestionSetRelease.note_code == BN))
    assert old is not None
    bundle = copy.deepcopy(old.bundle)
    reworded = next(q for q in bundle["questions"] if q["id"] == b)
    reworded["options"]["A"], reworded["options"]["B"] = reworded["options"]["B"], reworded["options"]["A"]
    values = {c.name: getattr(old, c.name) for c in QuestionSetRelease.__table__.columns if c.name != "imported_at"}
    new = QuestionSetRelease(**{**values, "id": uuid.uuid4(), "release": "v9-test", "bundle": bundle})
    db_session.add(new)
    await db_session.flush()
    for q in (await db_session.scalars(select(Question).where(Question.release_id == old.id))).all():
        row = {c.name: getattr(q, c.name) for c in Question.__table__.columns}
        db_session.add(Question(**{**row, "release_id": new.id}))
    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == BN).values(current_release="v9-test"))
    await db_session.flush()
    assert [i[0] for i in shares(await get(http))] == [a]  # unchanged: the older answer still counts
    assert (await get(http, MINE))["total"] == 0


async def test_staffs_own_answers_are_not_students(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    a = scorable()[0]
    await drill(http, AS_ADMIN, {a: wrong(key()[a])})
    assert (await get(http))["total"] == 0


async def test_one_students_mistakes_those_still_wrong_first(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    a, b, c = scorable()[:3]
    await drill(http, AS_STUDENT, {a: wrong(key()[a]), b: wrong(key()[b]), c: key()[c]}, minute=10)
    await drill(http, AS_STUDENT, {a: wrong(key()[a])}, minute=20)
    await drill(http, AS_STUDENT, {a: key()[a]}, minute=30)
    await drill(http, AS_OTHER, {c: wrong(key()[c])})
    found = await get(http, MINE)
    assert [(i["question"]["id"], i["wrong"], i["correct"], i["mastered"]) for i in found["items"]] == [
        (b, 1, 0, False),
        (a, 2, 1, True),
    ]
    assert found["total"] == 2
    assert (await get(http, MINE, source="bank"))["items"] == []
    assert (await get(http, MINE.replace(UID, "nobody")))["items"] == []


@pytest.mark.parametrize("path", [PATH, MINE])
async def test_console_admins_only_and_no_student_is_named(
    path: str, http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    a = scorable()[0]
    await drill(http, AS_STUDENT, {a: wrong(key()[a])})
    assert (await http.get(path)).status_code == 401
    for who in (AS_STUDENT, AS_EDITOR):
        assert (await http.get(path, headers=who)).status_code == 403
    answer = await http.get(path, headers=AS_ADMIN)
    assert UID not in answer.text and "test_Student" not in answer.text
    assert answer.headers["cache-control"] == "no-store"
