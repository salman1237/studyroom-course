"""F111: practice from the question bank. Only ready questions leave it, each with its answer and whether that answer is
verified; the file's own row never does; a ranked-only paper's questions are left out; nothing is stored."""

import json
from collections.abc import AsyncIterator, Iterator
from datetime import timedelta
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.domain.ranked import RankedSets
from app.main import create_app
from app.modules.bank.models import BankAppearance, BankExam, BankQuestion
from app.modules.bank.policy import places
from app.modules.content.models import QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course, University

C365 = "https://c365.test"
AUTH = {"Authorization": "Bearer test-token"}
UNIVERSITIES, SUBJECTS, QUESTIONS = "/api/v1/bank/universities", "/api/v1/bank/subjects", "/api/v1/bank/questions"
SECRET = "the file calls it verified"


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


@pytest.fixture
def c365() -> Iterator[respx.MockRouter]:
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        router.get("/api/v1/auth/me").respond(
            200, json={"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
        )
        yield router


def rich(text: str) -> dict[str, Any]:
    return {"html": text, "latex_ok": True}


def question(qid: str, **changes: Any) -> BankQuestion:
    values: dict[str, Any] = {
        "id": qid, "source": "campus365", "subject_id": "physics", "subject_code": "PHY", "chapter": "Vector",
        "language": "bn", "stem": f"Stem {qid}", "options": {"A": "1", "B": "2", "C": "3", "D": "4"}, "answer": "B",
        "key_raw": "C", "verification": "verified_gold", "verified": True, "problems": [], "in_papers": False,
        "content": {"stem": rich(f"Stem {qid}"), "options": {k: rich(k) for k in "ABCD"}, "passage": None,
                    "explanation": None},
        "raw": {"note": SECRET},
    }  # fmt: skip
    return BankQuestion(**{**values, **changes})


@pytest.fixture
async def bank(db_session: AsyncSession) -> None:
    db_session.add_all([
        BankExam(id=f"{u}-{s}", university=u, unit="A", session=s, exam_type="MCQ", source="campus365", raw={})
        for u, s in (("DU", "2023-24"), ("DU", "2024-25"), ("RU", "2024-25"))
    ])  # fmt: skip
    db_session.add_all(
        [
            question("Q1", times_asked=3),
            question("Q2", chapter="Waves", verified=False, source="web"),
            question("Q3", subject_id="bangla", chapter=None, language="en"),
            question("Q4", in_papers=True, answer="B", accepted=["B", "C"]),
            question("HELD", problems=["held"], content=None),
            question("BROKEN", problems=["maths_flattened"]),
        ]
    )
    await db_session.flush()
    asked = [("Q1", "DU-2023-24"), ("Q1", "DU-2024-25"), ("Q1", "RU-2024-25"), ("Q2", "RU-2024-25"),
             ("Q3", "DU-2024-25"), ("Q4", "DU-2024-25"), ("HELD", "DU-2024-25"), ("BROKEN", "RU-2024-25")]  # fmt: skip
    db_session.add_all([
        BankAppearance(id=i, question_id=q, exam_id=e, question_no=1, raw={}) for i, (q, e) in enumerate(asked, 1)
    ])  # fmt: skip
    await db_session.flush()


async def get(http: httpx.AsyncClient, path: str, **params: Any) -> Any:
    response = await http.get(path, params=params, headers=AUTH)
    assert response.status_code == 200, response.text
    return response.json()


async def test_the_universities_with_their_ready_questions(http: Any, c365: Any, bank: None) -> None:
    body = await get(http, UNIVERSITIES)
    assert [(u["code"], u["questions"], u["verified"]) for u in body["items"]] == [("DU", 3, 3), ("RU", 2, 1)]
    assert body["items"][0]["name"]["en"] == "University of Dhaka"
    assert body["questions"] == 4  # Q1 was asked at both and counts once


async def test_the_subjects_and_chapters_of_one_university_or_all(http: Any, c365: Any, bank: None) -> None:
    everywhere = (await get(http, SUBJECTS))["items"]
    assert [(s["id"], s["questions"], s["verified"]) for s in everywhere] == [("physics", 3, 2), ("bangla", 1, 1)]
    assert everywhere[0]["chapters"] == [{"name": "Vector", "questions": 2}, {"name": "Waves", "questions": 1}]
    assert everywhere[1]["chapters"] == []  # not sorted into one
    at_ru = (await get(http, SUBJECTS, university="RU"))["items"]
    assert [(s["id"], s["questions"]) for s in at_ru] == [("physics", 2)]


async def test_a_question_with_all_the_app_needs_and_nothing_of_the_files_own_row(
    http: Any, c365: Any, bank: None
) -> None:
    body = await get(http, QUESTIONS, seed="s", university="RU", chapter="Vector")
    assert body["items"] == [{
        "id": "Q1", "subject": "physics", "chapter": "Vector", "language": "bn", "stem": rich("Stem Q1"),
        "passage": None, "options": {k: rich(k) for k in "ABCD"}, "answer": "B", "accepted": None,
        "explanation": None, "verified": True, "times_asked": 3,
        "asked": [{"university": "DU", "unit": "A", "session": "2024-25"},
                  {"university": "RU", "unit": "A", "session": "2024-25"},
                  {"university": "DU", "unit": "A", "session": "2023-24"}],
    }]  # fmt: skip
    everything = json.dumps(await get(http, QUESTIONS, seed="s", per_page=50))
    assert SECRET not in everything
    assert "verified_gold" not in everything


async def test_an_unverified_answer_says_so_and_can_be_left_out(http: Any, c365: Any, bank: None) -> None:
    items = {q["id"]: q for q in (await get(http, QUESTIONS, seed="s"))["items"]}
    assert set(items) == {"Q1", "Q2", "Q3", "Q4"}  # never one that is kept back
    assert items["Q2"]["verified"] is False
    assert items["Q4"]["accepted"] == ["B", "C"]
    checked = await get(http, QUESTIONS, seed="s", verified_only=True)
    assert {q["id"] for q in checked["items"]} == {"Q1", "Q3", "Q4"}


async def test_filters_narrow_together(http: Any, c365: Any, bank: None) -> None:
    async def ids(**params: Any) -> set[str]:
        return {q["id"] for q in (await get(http, QUESTIONS, seed="s", **params))["items"]}

    assert await ids(subject="physics", university="DU") == {"Q1", "Q4"}
    assert await ids(language="en") == {"Q3"}
    assert await ids(subject="physics", chapter="Waves") == {"Q2"}
    assert await ids(subject="nothing") == set()


async def test_only_the_repeated_or_only_the_once_asked_ones(http: Any, c365: Any, bank: None) -> None:
    async def ids(**params: Any) -> dict[str, int]:
        return {q["id"]: q["times_asked"] for q in (await get(http, QUESTIONS, seed="s", **params))["items"]}

    assert await ids(asked="repeated") == {"Q1": 3}
    assert await ids(asked="once") == {"Q2": 1, "Q3": 1, "Q4": 1}
    assert await ids(asked="once", university="DU", subject="physics") == {"Q4": 1}
    assert await ids(asked="repeated", university="RU") == {"Q1": 3}  # asked there, and elsewhere too
    both = {s["id"]: s["questions"] for s in (await get(http, SUBJECTS))["items"]}
    again = {s["id"]: s["questions"] for s in (await get(http, SUBJECTS, asked="repeated"))["items"]}
    once = {s["id"]: s["questions"] for s in (await get(http, SUBJECTS, asked="once"))["items"]}
    assert again == {"physics": 1}
    assert {s: again.get(s, 0) + once.get(s, 0) for s in both} == both
    for path in (SUBJECTS, QUESTIONS):
        response = await http.get(path, params={"seed": "s", "asked": "often"}, headers=AUTH)
        assert response.status_code == 422


async def test_a_question_without_a_known_test_is_neither_repeated_nor_once(
    http: Any, c365: Any, bank: None, db_session: AsyncSession
) -> None:
    db_session.add(question("LOST", times_asked=0))
    await db_session.flush()
    found = {k: {q["id"] for q in (await get(http, QUESTIONS, seed="s", **p))["items"]} for k, p in (
        ("all", {}), ("repeated", {"asked": "repeated"}), ("once", {"asked": "once"})
    )}  # fmt: skip
    assert "LOST" in found["all"]
    assert "LOST" not in found["repeated"] | found["once"]


async def test_the_tests_shown_are_the_ones_counted(http: Any, c365: Any, bank: None, db_session: AsyncSession) -> None:
    """Another set of the same test adds no tag, nor does a second name of it, which the importer leaves untagged."""
    for i, (exam, session) in enumerate((("DU-2024-25-SET2", "2024-25"), ("DU-2025", "2025")), 100):
        db_session.add(
            BankExam(id=exam, university="DU", unit="A", session=session, exam_type="MCQ", source="campus365", raw={})
        )
        await db_session.flush()
        db_session.add(
            BankAppearance(id=i, question_id="Q4", exam_id=exam, question_no=1, raw={}, tagged=session != "2025")
        )
    await db_session.flush()
    [q4] = [q for q in (await get(http, QUESTIONS, seed="s"))["items"] if q["id"] == "Q4"]
    assert q4["asked"] == [{"university": "DU", "unit": "A", "session": "2024-25"}]
    assert q4["times_asked"] == 1


async def test_a_test_that_had_another_question_with_the_same_stem_is_never_named(
    http: Any, c365: Any, bank: None, db_session: AsyncSession
) -> None:
    db_session.add(
        BankAppearance(
            id=300, question_id="Q4", exam_id="RU-2024-25", question_no=9, raw={}, same_question=False, tagged=False
        )
    )
    await db_session.flush()
    assert "Q4" not in {q["id"] for q in (await get(http, QUESTIONS, seed="s", university="RU"))["items"]}
    [q4] = [q for q in (await get(http, QUESTIONS, seed="s"))["items"] if q["id"] == "Q4"]
    assert [a["university"] for a in q4["asked"]] == ["DU"]
    assert [(u["code"], u["questions"]) for u in (await get(http, UNIVERSITIES))["items"]] == [("DU", 3), ("RU", 2)]


async def test_the_pages_of_one_seed_never_repeat_a_question(http: Any, c365: Any, bank: None) -> None:
    async def order(seed: str) -> list[str]:
        pages = [await get(http, QUESTIONS, seed=seed, per_page=1, page=p) for p in range(1, 6)]
        assert {p["total"] for p in pages} == {4}
        return [q["id"] for p in pages for q in p["items"]]

    first = await order("one")
    assert sorted(first) == ["Q1", "Q2", "Q3", "Q4"]
    assert await order("one") == first
    others = [await order(seed) for seed in ("two", "three", "four")]
    assert any(other != first for other in others)


def rank(app: FastAPI, *codes: str) -> None:
    app.state.ranked_sets = RankedSets(sets=frozenset(codes), grace=timedelta(hours=24))


async def ready_ids(http: httpx.AsyncClient) -> set[str]:
    listed = await get(http, UNIVERSITIES)
    items = (await get(http, QUESTIONS, seed="s"))["items"]
    assert listed["questions"] == len(items)
    return {q["id"] for q in items}


async def test_a_ranked_paper_never_imported_hides_what_was_asked_there(
    http: Any, app: FastAPI, c365: Any, bank: None
) -> None:
    rank(app, "DU_A_2024-25")  # listed before its first import: the bank's flags can't know it
    assert await ready_ids(http) == {"Q2"}
    rank(app, "JU_A_2030-31_S1")
    assert await ready_ids(http) == {"Q1", "Q2", "Q3", "Q4"}


async def test_a_ranked_papers_question_is_hidden_wherever_it_was_asked_and_however_its_options_look(
    http: Any, app: FastAPI, c365: Any, bank: None, db_session: AsyncSession
) -> None:
    rank(app, "JU_A_2030-31")
    assert await ready_ids(http) == {"Q1", "Q2", "Q3", "Q4"}
    # imported after the bank was loaded, with its question written in another way
    db_session.add(University(code="JU", name_en="JU", name_bn="JU", negative_marking_default=0))
    await db_session.flush()
    db_session.add(Course(id="JU-A-bn", university_code="JU", unit_code="A", language="bn", title_en="A", title_bn="A"))
    await db_session.flush()
    for code, twin, stem in (
        ("JU_A_2030-31", "JU_A_2030-31_EN", "<b>STEM</b> q2"),
        ("JU_A_2030-31_EN", "JU_A_2030-31", "stem Q3!"),
    ):
        db_session.add(
            QuestionSet(
                note_code=code, course_id="JU-A-bn", academic_year="2030-31", current_release="v1",
                status="PUBLISHED", twin_note_code=twin,
            )
        )  # fmt: skip
        await db_session.flush()
        paper = {"questions": [{"stem": {"html": stem}, "options": {"A": {"html": "other"}}, "answer": "A"}]}
        db_session.add(
            QuestionSetRelease(
                note_code=code, release="v1", source_hash=code, duration_min=1, negative_marking=0,
                total_questions=1, bundle=paper,
            )
        )  # fmt: skip
        await db_session.flush()
    assert await ready_ids(http) == {"Q1", "Q4"}  # its twin's question too


def test_the_places_of_a_ranked_paper() -> None:
    assert places(frozenset({"JU_A_2022-23_S1"})) == {("JU", "2022-23"), ("JU", "2022"), ("JU", "2023")}
    with pytest.raises(ValueError, match="names no university and session"):
        places(frozenset({"MODEL_TEST"}))


async def test_an_unknown_university_and_wrong_values(http: Any, c365: Any, bank: None) -> None:
    for path in (SUBJECTS, QUESTIONS):
        response = await http.get(path, params={"university": "NOPE", "seed": "s"}, headers=AUTH)
        assert (response.status_code, response.json()["error"]["code"]) == (404, "bank_university_not_found")
    wrong: list[dict[str, Any]] = [
        {"per_page": 51},
        {"page": 0},
        {"language": "fr"},
        {"seed": ""},
        {"seed": "a\x00b"},
        {"chapter": "\x00"},
    ]
    for params in ({}, *({"seed": "s", **w} for w in wrong)):
        assert (await http.get(QUESTIONS, params=params, headers=AUTH)).status_code == 422, params


@pytest.mark.parametrize("path", [UNIVERSITIES, SUBJECTS, QUESTIONS + "?seed=s"])
async def test_a_student_must_be_signed_in(http: Any, c365: respx.MockRouter, path: str) -> None:
    assert (await http.get(path)).status_code == 401
    c365.get("/api/v1/auth/me").respond(401)
    assert (await http.get(path, headers=AUTH)).status_code == 401
    c365.get("/api/v1/auth/me").mock(side_effect=httpx.ConnectTimeout("slow"))
    assert (await http.get(path, headers=AUTH)).status_code == 503


async def test_every_university_of_the_bank_has_a_name_in_both_languages() -> None:
    from app.modules.bank.service import names

    assert len(names()) == 51
    assert all(name.en and name.bn for name in names().values())
