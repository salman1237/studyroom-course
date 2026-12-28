"""F083: courses & papers in the console, read-only (console admins only, ADMIN_UIDS).

GET /api/v1/admin/courses, /courses/{id}, /import-runs, /import-runs/{id} and /ranked. The papers come from the real
importer and its recorded pages; Campus365 /auth/me is mocked with respx. Nothing here changes content: questions,
options and answer keys are never served or editable, and the ranked list lives in git (D-060)."""

import uuid
from collections.abc import AsyncIterator, Iterator
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.domain.ranked import RankedSets
from app.importer.catalog import Catalog
from app.importer.models import ImportRun
from app.main import create_app
from app.modules.admin.content import ContentService, get_content_service
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course
from tests.importer.test_import_all import make_catalog, run_all
from tests.importer.test_import_cli import CATALOG_FILE, run
from tests.importer.test_withdraw import GONE, run_with, without

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_admin"}
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
TOKENS = {"admin-token": ADMIN, "student-token": STUDENT}
AS_ADMIN = {"Authorization": "Bearer admin-token"}
NOW = datetime(2026, 12, 25, 12, 0, tzinfo=UTC)
BN, EN = "DU_B_2025-26", "DU_A_2025-26_EN"
EN_TWIN = "DU_A_2025-26"  # EN's twin in the test demo list; never imported here
F083_PATHS = ("/api/v1/admin/courses", "/api/v1/admin/import-runs", "/api/v1/admin/ranked")


def _me(request: httpx.Request) -> httpx.Response:
    user = TOKENS.get(request.headers.get("authorization", "").removeprefix("Bearer "))
    return httpx.Response(200, json=user) if user else httpx.Response(401, json={"message": "Unauthenticated"})


@pytest.fixture
def ranked() -> list[RankedSets]:
    return [RankedSets(sets=frozenset(), grace=timedelta(hours=24))]


@pytest.fixture
def app(db_session: AsyncSession, ranked: list[RankedSets]) -> FastAPI:
    settings = Settings(_env_file=None, app_env="ci", c365_api_base=C365, admin_uids=ADMIN["uid"])
    application = create_app(settings)

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    application.dependency_overrides[get_content_service] = lambda: ContentService(db_session, ranked[0])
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
async def imported(db_session: AsyncSession) -> dict[str, uuid.UUID]:
    """Two papers in two courses (DU-B-bn, DU-A-en), imported by the real importer. Returns each release id."""
    result = await run(db_session, Catalog.load(CATALOG_FILE))
    assert all(s.ok for s in result.sets), result.sets
    rows = (await db_session.execute(select(QuestionSetRelease.note_code, QuestionSetRelease.id))).all()
    return {code: release_id for code, release_id in rows}


async def get(http: httpx.AsyncClient, path: str) -> Any:
    response = await http.get(f"/api/v1/admin{path}", headers=AS_ADMIN)
    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"
    return response.json()


async def flagged(db_session: AsyncSession, release_id: uuid.UUID, column: Any) -> list[int]:
    rows = await db_session.scalars(
        select(Question.num).where(Question.release_id == release_id, column).order_by(Question.num)
    )
    return list(rows.all())


async def unflagged(db_session: AsyncSession, release_id: uuid.UUID, n: int) -> list[int]:
    """[n] question numbers of a release that are neither held nor bonus as imported."""
    rows = await db_session.scalars(
        select(Question.num)
        .where(Question.release_id == release_id, ~Question.held, ~Question.bonus)
        .order_by(Question.num.desc())
        .limit(n)
    )
    return list(rows.all())


async def mark(db_session: AsyncSession, release_id: uuid.UUID, nums: list[int], **flags: bool) -> None:
    """Test data only: flags questions of a test release held or bonus, as an importer release would."""
    await db_session.execute(
        update(Question).where(Question.release_id == release_id, Question.num.in_(nums)).values(**flags)
    )
    await db_session.flush()


# --- courses -------------------------------------------------------------------------------------------------------


async def test_no_courses_gives_an_empty_list(http: httpx.AsyncClient) -> None:
    assert await get(http, "/courses") == {"items": []}


async def test_courses_count_live_and_hidden_papers_and_held_questions(
    http: httpx.AsyncClient, db_session: AsyncSession, imported: dict[str, uuid.UUID]
) -> None:
    held_before = len(await flagged(db_session, imported[BN], Question.held))
    await mark(db_session, imported[BN], await unflagged(db_session, imported[BN], 2), held=True)
    en_held = len(await flagged(db_session, imported[EN], Question.held))
    data = await get(http, "/courses")
    by_id = {c["id"]: c for c in data["items"]}
    assert list(by_id) == ["DU-A-en", "DU-B-bn"]
    assert by_id["DU-B-bn"] == {
        "id": "DU-B-bn",
        "title": {"en": "DU Unit-B", "bn": "ঢাবি খ ইউনিট"},
        "university_code": "DU",
        "unit_code": "B",
        "language": "bn",
        "is_demo": True,  # imported as a demo set
        "is_active": True,
        "papers_live": 1,
        "papers_hidden": 0,
        "held_questions": held_before + 2,
    }
    assert (by_id["DU-A-en"]["papers_live"], by_id["DU-A-en"]["held_questions"]) == (1, en_held)

    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == BN).values(status="WITHDRAWN"))
    await db_session.execute(update(Course).where(Course.id == "DU-A-en").values(is_active=False))
    by_id = {c["id"]: c for c in (await get(http, "/courses"))["items"]}
    assert (by_id["DU-B-bn"]["papers_live"], by_id["DU-B-bn"]["papers_hidden"]) == (0, 1)
    assert by_id["DU-B-bn"]["held_questions"] == held_before + 2  # still stored, still counted
    assert (by_id["DU-A-en"]["is_active"], by_id["DU-A-en"]["papers_live"]) == (False, 0)


async def test_a_course_lists_its_papers_and_every_release_without_questions(
    http: httpx.AsyncClient, db_session: AsyncSession, imported: dict[str, uuid.UUID]
) -> None:
    held = sorted(await unflagged(db_session, imported[BN], 2))
    await mark(db_session, imported[BN], held, held=True)
    bonus = await unflagged(db_session, imported[BN], 1)
    await mark(db_session, imported[BN], bonus, bonus=True)
    held_nums = await flagged(db_session, imported[BN], Question.held)
    n_bonus = len(await flagged(db_session, imported[BN], Question.bonus))
    assert set(held) <= set(held_nums) and n_bonus >= 1
    first = await db_session.get(QuestionSetRelease, imported[BN])
    assert first is not None
    # a later release, as a correction would add (no questions: only the release row matters here)
    db_session.add(
        QuestionSetRelease(
            note_code=BN, release="r-later", source_hash="later", duration_min=first.duration_min,
            negative_marking=first.negative_marking, total_questions=first.total_questions, bundle={},
            imported_at=first.imported_at + timedelta(days=1),
        )
    )  # fmt: skip
    await db_session.flush()
    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == BN).values(current_release="r-later"))

    response = await http.get("/api/v1/admin/courses/DU-B-bn", headers=AS_ADMIN)
    assert response.status_code == 200, response.text
    for private in ('"answer"', '"options"', '"explanation"', '"bundle"', '"stem"'):
        assert private not in response.text  # answer keys and question content are never served here
    data = response.json()
    assert data["course"]["id"] == "DU-B-bn"
    assert data["course"]["papers_live"] == 1
    assert data["course"]["held_questions"] == 0  # the current release (r-later) has no held questions
    [paper] = data["papers"]
    assert {k: paper[k] for k in ("note_code", "status", "visible", "ranked")} == {
        "note_code": BN,
        "status": "PUBLISHED",
        "visible": True,
        "ranked": False,
    }
    later, original = paper["releases"]
    assert (later["release"], later["current"], later["held_nums"]) == ("r-later", True, [])
    assert original["release"] == first.release and original["current"] is False
    assert (original["held"], original["held_nums"], original["bonus"]) == (len(held_nums), held_nums, n_bonus)
    assert original["total_questions"] == first.total_questions
    assert original["negative_marking"] == format(first.negative_marking, "f")
    assert set(original) == {
        "release", "current", "imported_at", "total_questions", "duration_min", "negative_marking", "held",
        "bonus", "held_nums",
    }  # fmt: skip


async def test_a_withdrawn_paper_shows_as_not_visible(
    http: httpx.AsyncClient, db_session: AsyncSession, imported: dict[str, uuid.UUID]
) -> None:
    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == BN).values(status="WITHDRAWN"))
    [paper] = (await get(http, "/courses/DU-B-bn"))["papers"]
    assert (paper["status"], paper["visible"]) == ("WITHDRAWN", False)


async def test_an_unknown_course_is_404(http: httpx.AsyncClient) -> None:
    response = await http.get("/api/v1/admin/courses/NOPE-x", headers=AS_ADMIN)
    assert response.status_code == 404
    assert response.json()["error"]["code"] == "course_not_found"


# --- ranked --------------------------------------------------------------------------------------------------------


async def test_the_ranked_list_names_each_listed_paper_and_marks_twins_ranked(
    http: httpx.AsyncClient, ranked: list[RankedSets], imported: dict[str, uuid.UUID]
) -> None:
    ranked[0] = RankedSets(sets=frozenset({EN_TWIN, BN}), grace=timedelta(hours=24))
    data = await get(http, "/ranked")
    assert data == {
        "source": "content/ranked/ranked_sets.json",
        "grace_hours": 24,
        "items": [
            # not imported in Bangla, but its English twin is (the link is stored on the twin's side only)
            {
                "note_code": EN_TWIN,
                "stored": False,
                "course_id": None,
                "status": None,
                "twin_note_code": EN,
                "twin_stored": True,
                "twin_status": "PUBLISHED",
            },
            {
                "note_code": BN,
                "stored": True,
                "course_id": "DU-B-bn",
                "status": "PUBLISHED",
                "twin_note_code": None,
                "twin_stored": False,
                "twin_status": None,
            },
        ],
    }
    # EN isn't listed, but its twin is: one paper in two languages, so it is ranked too (Q-24)
    [paper] = (await get(http, "/courses/DU-A-en"))["papers"]
    assert (paper["note_code"], paper["ranked"]) == (EN, True)


async def test_an_empty_ranked_list(http: httpx.AsyncClient) -> None:
    assert await get(http, "/ranked") == {"source": "content/ranked/ranked_sets.json", "grace_hours": 24, "items": []}


# --- import runs ---------------------------------------------------------------------------------------------------


# F089: the importer's detail lines for a set, empty when the stored report has none
NO_DETAIL = {"twin_note_code": None, "latex_fallbacks": [], "html_removed": [], "notes": [], "regraded": 0,
             "regrade_not_comparable": 0, "regrade_failed": 0, "regrade_reasons": []}  # fmt: skip


def _run(started: datetime, report: object, *, ok: int = 0, failed: int = 0, done: bool = True) -> ImportRun:
    return ImportRun(
        mode="all", started_at=started, finished_at=started + timedelta(minutes=40) if done else None,
        sets_ok=ok, sets_failed=failed, report=report,
    )  # fmt: skip


async def test_import_runs_are_listed_newest_first_a_page_at_a_time(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    db_session.add_all(
        [
            _run(
                NOW - timedelta(days=i),
                {"withdrawn": [{"note_code": f"X_{j}", "status": "WITHDRAWN"} for j in range(i)]},
                ok=i,
            )
            for i in range(5)
        ]
    )
    await db_session.flush()
    data = await get(http, "/import-runs?per_page=2&page=2")
    assert (data["page"], data["per_page"], data["total"]) == (2, 2, 5)
    assert [(r["sets_ok"], r["withdrawn"]) for r in data["items"]] == [(2, 2), (3, 3)]
    assert (await get(http, "/import-runs?page=9"))["items"] == []
    for bad in ("per_page=0", "per_page=101", "page=0"):
        assert (await http.get(f"/api/v1/admin/import-runs?{bad}", headers=AS_ADMIN)).status_code == 422


async def test_a_run_shows_each_set_and_why_it_was_not_imported(
    http: httpx.AsyncClient, db_session: AsyncSession, imported: dict[str, uuid.UUID]
) -> None:
    real = await db_session.scalar(select(ImportRun).order_by(ImportRun.started_at.desc()).limit(1))
    assert real is not None
    data = await get(http, f"/import-runs/{real.id}")
    assert {s["note_code"]: s["outcome"] for s in data["sets"]} == {EN: "imported", BN: "imported"}

    reason = "Q62 and Q77: the answer is not A, B, C or D"
    refused = _run(
        NOW,
        {"aborted": None, "withdrawn": [{"note_code": "OLD_1", "status": "UNPUBLISHED"}],
         "withdrawal_refused": False, "sets": [
            {"note_code": "JU_H_2018-19_S1", "outcome": "failed", "error": reason, "error_kind": "content",
             "questions": 0, "held": 0, "bonus": 0, "release": None, "course_id": None},
            {"note_code": "DU_B_2023-24", "outcome": "unchanged", "error": None, "release": "abc", "questions": 90,
             "held": 1, "bonus": 2, "course_id": "DU-B-bn"},
        ]},
        ok=1, failed=1,
    )  # fmt: skip
    db_session.add(refused)
    await db_session.flush()
    data = await get(http, f"/import-runs/{refused.id}")
    assert data["run"]["id"] == str(refused.id)
    assert (data["run"]["sets_refused"], data["run"]["sets_errored"], data["run"]["withdrawn"]) == (1, 0, 1)
    assert data["withdrawn"] == [{"note_code": "OLD_1", "status": "UNPUBLISHED"}]
    assert data["sets"] == [
        {"note_code": "JU_H_2018-19_S1", "outcome": "failed", "release": None, "questions": 0, "held": 0,
         "bonus": 0, "course_id": None, "error": reason, "error_kind": "content", **NO_DETAIL},
        {"note_code": "DU_B_2023-24", "outcome": "unchanged", "release": "abc", "questions": 90, "held": 1,
         "bonus": 2, "course_id": "DU-B-bn", "error": None, "error_kind": None, **NO_DETAIL},
    ]  # fmt: skip


@pytest.mark.parametrize(
    "report",
    [
        {},
        {"sets": "not a list", "withdrawn": "nor this"},
        {"withdrawn": ["OLD_1", None, {"status": "WITHDRAWN"}, {"note_code": 7}]},
        {"sets": [None, 3, {"outcome": "failed"}, {"note_code": "A", "error": "x", "questions": "9", "held": True}]},
        ["not", "an", "object"],
    ],
)
async def test_a_report_of_an_unexpected_shape_is_read_defensively(
    http: httpx.AsyncClient, db_session: AsyncSession, report: object
) -> None:
    row = _run(NOW, report, failed=1, done=False)
    db_session.add(row)
    await db_session.flush()
    data = await get(http, f"/import-runs/{row.id}")
    assert data["run"]["finished_at"] is None and data["withdrawn"] == []
    for s in data["sets"]:  # only entries with a note code; numbers that aren't numbers count as 0
        assert s == {"note_code": "A", "outcome": "failed", "release": None, "questions": 0, "held": 0, "bonus": 0,
                     "course_id": None, "error": "x", "error_kind": None, **NO_DETAIL}  # fmt: skip


async def test_a_run_of_the_real_importer_names_the_papers_it_withdrew(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    await run_all(db_session, make_catalog())
    # one test transaction gives every run the same now(): date the first run earlier, as a real day apart would
    await db_session.execute(update(ImportRun).values(started_at=NOW - timedelta(days=1)))
    await run_with(db_session, without(GONE))  # the question bank stopped publishing GONE
    runs = (await get(http, "/import-runs"))["items"]
    assert [r["withdrawn"] for r in runs] == [1, 0]
    data = await get(http, f"/import-runs/{runs[0]['id']}")
    assert data["withdrawn"] == [{"note_code": GONE, "status": "WITHDRAWN"}]


async def test_an_unknown_run_is_404_and_a_bad_id_422(http: httpx.AsyncClient) -> None:
    response = await http.get(f"/api/v1/admin/import-runs/{uuid.uuid4()}", headers=AS_ADMIN)
    assert response.status_code == 404
    assert response.json()["error"]["code"] == "import_run_not_found"
    assert (await http.get("/api/v1/admin/import-runs/nope", headers=AS_ADMIN)).status_code == 422


# --- who may look, and that nothing here writes --------------------------------------------------------------------

ROUTES = ["/courses", "/courses/DU-B-bn", "/import-runs", f"/import-runs/{uuid.UUID(int=1)}", "/ranked"]


@pytest.mark.parametrize("path", ROUTES)
async def test_only_a_console_admin_may_look(http: httpx.AsyncClient, path: str) -> None:
    assert (await http.get(f"/api/v1/admin{path}")).status_code == 401
    refused = await http.get(f"/api/v1/admin{path}", headers={"Authorization": "Bearer student-token"})
    assert refused.status_code == 403
    assert refused.json()["error"]["code"] == "not_admin"


@pytest.mark.parametrize("path", ROUTES)
async def test_campus365_down_is_503(http: httpx.AsyncClient, c365: respx.MockRouter, path: str) -> None:
    c365.get(ME).mock(side_effect=httpx.ConnectTimeout("timeout"))
    assert (await http.get(f"/api/v1/admin{path}", headers=AS_ADMIN)).status_code == 503


async def test_no_route_changes_courses_papers_runs_or_the_ranked_list(app: FastAPI, http: httpx.AsyncClient) -> None:
    paths = {p: set(ops) for p, ops in app.openapi()["paths"].items() if p.startswith(F083_PATHS)}
    assert paths == {
        "/api/v1/admin/courses": {"get"}, "/api/v1/admin/courses/{course_id}": {"get"},
        "/api/v1/admin/import-runs": {"get", "post"}, "/api/v1/admin/import-runs/{run_id}": {"get"},
        "/api/v1/admin/ranked": {"get"},
    }  # fmt: skip
    for path in ROUTES:  # undocumented routes too: every write is refused before anything runs
        for method in ("POST", "PUT", "PATCH", "DELETE"):
            if (method, path) == ("POST", "/import-runs"):
                continue  # Import now (F088): starts an import from the question bank, tests/.../test_import_now.py
            response = await http.request(method, f"/api/v1/admin{path}", headers=AS_ADMIN, json={})
            assert response.status_code == 405, (method, path)
