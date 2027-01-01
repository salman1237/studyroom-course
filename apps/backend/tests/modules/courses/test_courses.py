"""F018: GET /api/v1/courses, /api/v1/courses/{course_id} and /api/v1/sets/{note_code}/bundle (ETag, 304).

Sets are stored by the real importer from the recorded pages (content/fixtures/publications/), so the expected
values come from the stored release and its bundle, never from hand-typed numbers. Campus365 /auth/me is mocked with
respx; the app runs over ASGI on the per-test rolled-back `db_session`."""

import json
from collections.abc import AsyncIterator, Iterator, Sequence
from datetime import timedelta
from decimal import Decimal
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
from app.importer.paths import bundles_dir
from app.main import create_app
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course
from app.modules.courses.service import etag_for, matches
from app.modules.learners.models import Learner
from tests.importer.test_import_cli import CATALOG_FILE, page, run
from tests.test_db import make_attempt

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
USER = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
AUTH = {"Authorization": "Bearer test-token"}
EN, BN = "DU_A_2025-26_EN", "DU_B_2025-26"
OLDER_YEAR = {
    "en": "2019\u201320",
    "bn": "\u09e8\u09e6\u09e7\u09ef\u201320",
}  # "2019-20" with an en dash, Bangla digits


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
        router.get(ME).respond(200, json=USER)
        yield router


@pytest.fixture
def catalog() -> Catalog:
    return Catalog.load(CATALOG_FILE)


@pytest.fixture
async def imported(db_session: AsyncSession, catalog: Catalog) -> None:
    result = await run(db_session, catalog)
    assert all(s.ok for s in result.sets), result.sets


async def release(session: AsyncSession, note_code: str) -> QuestionSetRelease:
    found = await session.scalar(
        select(QuestionSetRelease)
        .join(QuestionSet, QuestionSet.note_code == QuestionSetRelease.note_code)
        .where(QuestionSet.note_code == note_code, QuestionSetRelease.release == QuestionSet.current_release)
        .execution_options(populate_existing=True)
    )
    assert found is not None
    return found


async def add_set(
    session: AsyncSession,
    note_code: str,
    course_id: str,
    *,
    year: str = "2019-20",
    set_label: str | None = None,
    twin: str | None = None,
    questions: Sequence[tuple[bool, bool]] = ((False, False),),
) -> None:
    """A minimal visible set with one release; `questions` are (held, bonus) pairs. Not importer output: only for
    shapes the recorded pages do not have (bonus questions, a set label, an old year, a twin)."""
    session.add(
        QuestionSet(
            note_code=note_code, course_id=course_id, academic_year=year, set_label=set_label, twin_note_code=twin,
            status="PUBLISHED", current_release="v1-2026-12-14",
        )
    )  # fmt: skip
    rel = QuestionSetRelease(
        note_code=note_code, release="v1-2026-12-14", source_hash="sha256:" + "0" * 64, duration_min=30,
        negative_marking=Decimal("0.20"), total_questions=len(questions),
        bundle={"note_code": note_code, "academic_year": OLDER_YEAR},
    )  # fmt: skip
    session.add(rel)
    await session.flush()
    for n, (held, bonus) in enumerate(questions, start=1):
        answer = None if held or bonus else "A"
        session.add(
            Question(release_id=rel.id, id=f"{note_code}_{n}", num=n, subject_id="physics", answer=answer,
                     held=held, bonus=bonus)
        )  # fmt: skip
    await session.commit()


def error(response: httpx.Response) -> dict[str, Any]:
    body = response.json()
    assert set(body) == {"error"} and set(body["error"]) == {"code", "message", "details"}
    return dict(body["error"])


ROUTES = ["/api/v1/courses", "/api/v1/courses/DU-B-bn", f"/api/v1/sets/{BN}/bundle"]


# --- auth -----------------------------------------------------------------------------------------------------------


@pytest.mark.parametrize("path", ROUTES)
async def test_every_route_needs_a_campus365_token(
    path: str, http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    response = await http.get(path)
    assert response.status_code == 401
    assert error(response)["code"] == "auth_required"
    assert c365.calls.call_count == 0


@pytest.mark.parametrize("path", ROUTES)
async def test_a_rejected_token_gets_no_content(path: str, http: httpx.AsyncClient, imported: None) -> None:
    with respx.mock(base_url=C365) as router:
        router.get(ME).respond(401, json={"detail": "invalid"})
        response = await http.get(path, headers=AUTH)
    assert response.status_code == 401
    assert error(response)["code"] == "token_invalid"
    assert "questions" not in response.text


# --- GET /courses ---------------------------------------------------------------------------------------------------


async def test_courses_lists_active_courses_with_their_set_counts(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    response = await http.get("/api/v1/courses", headers=AUTH)

    assert response.status_code == 200, response.text
    assert response.json() == {
        "items": [
            {"id": "DU-A-en", "university_code": "DU", "unit_code": "A", "language": "en",
             "title": {"en": "DU Unit-A, English version", "bn": "ঢাবি ক ইউনিট, ইংরেজি ভার্সন"}, "set_count": 1},
            {"id": "DU-B-bn", "university_code": "DU", "unit_code": "B", "language": "bn",
             "title": {"en": "DU Unit-B", "bn": "ঢাবি খ ইউনিট"}, "set_count": 1},
        ],
        "page": 1,
        "per_page": 20,
        "total": 2,
    }  # fmt: skip


async def test_courses_are_paged(http: httpx.AsyncClient, c365: respx.MockRouter, imported: None) -> None:
    second = (await http.get("/api/v1/courses?page=2&per_page=1", headers=AUTH)).json()
    assert [c["id"] for c in second["items"]] == ["DU-B-bn"]
    assert (second["page"], second["per_page"], second["total"]) == (2, 1, 2)
    past_the_end = (await http.get("/api/v1/courses?page=3&per_page=1", headers=AUTH)).json()
    assert past_the_end["items"] == [] and past_the_end["total"] == 2


@pytest.mark.parametrize("query", ["per_page=101", "per_page=0", "page=0", "page=x"])
async def test_bad_paging_is_a_validation_error(
    query: str, http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    response = await http.get(f"/api/v1/courses?{query}", headers=AUTH)
    assert response.status_code == 422
    assert error(response)["code"] == "validation_error"


async def test_an_inactive_course_and_its_sets_are_hidden(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    await db_session.execute(update(Course).where(Course.id == "DU-B-bn").values(is_active=False))
    await db_session.commit()

    listed = (await http.get("/api/v1/courses", headers=AUTH)).json()
    assert [c["id"] for c in listed["items"]] == ["DU-A-en"] and listed["total"] == 1
    detail = await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)
    assert detail.status_code == 404 and error(detail)["code"] == "course_not_found"
    bundle = await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)
    assert bundle.status_code == 404 and error(bundle)["code"] == "set_not_found"


@pytest.mark.parametrize("status, current_release", [("PUBLISHED", None), ("UPCOMING", "v1-2026-12-14")])
async def test_a_set_without_a_release_or_not_published_is_not_counted_or_served(
    status: str,
    current_release: str | None,
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    imported: None,
) -> None:
    await db_session.execute(
        update(QuestionSet).where(QuestionSet.note_code == BN).values(status=status, current_release=current_release)
    )
    await db_session.commit()

    listed = (await http.get("/api/v1/courses", headers=AUTH)).json()
    assert {c["id"]: c["set_count"] for c in listed["items"]} == {"DU-A-en": 1, "DU-B-bn": 0}
    assert (await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)).json()["sets"] == []
    bundle = await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)
    assert bundle.status_code == 404 and error(bundle)["code"] == "set_not_found"


async def _withdraw_with_attempt(session: AsyncSession, uid: str) -> tuple[str, str]:
    """Hide set BN as the sync does for a withdrawn set (F079) after [uid] took a mock on it: (release, attempt id)."""
    rel = await release(session, BN)
    session.add(Learner(uid=uid, username="test_student"))
    await session.flush()
    attempt = make_attempt(rel, uid=uid, note_code=BN)
    session.add(attempt)
    await session.execute(update(QuestionSet).where(QuestionSet.note_code == BN).values(status="WITHDRAWN"))
    await session.commit()
    return rel.release, str(attempt.attempt_id)


async def test_a_withdrawn_sets_paper_still_opens_for_a_learner_who_took_it(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    name, attempt_id = await _withdraw_with_attempt(db_session, USER["uid"])

    # Hidden from lists, details and the current-bundle route (Q-25) ...
    listed = (await http.get("/api/v1/courses", headers=AUTH)).json()
    assert {c["id"]: c["set_count"] for c in listed["items"]}["DU-B-bn"] == 0
    assert (await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)).status_code == 404
    # ... but the release my attempt ran on is still served, so my result and review keep opening.
    served = await http.get(f"/api/v1/sets/{BN}/bundle?release={name}", headers=AUTH)
    assert served.status_code == 200
    assert served.json()["note_code"] == BN and served.json()["release"] == name
    # My result still opens: the attempt is listed and its detail is served.
    mine = (await http.get("/api/v1/attempts", headers=AUTH)).json()
    assert [a["attempt_id"] for a in mine["items"]] == [attempt_id]
    detail = await http.get(f"/api/v1/attempts/{attempt_id}", headers=AUTH)
    assert detail.status_code == 200 and detail.json()["note_code"] == BN
    unknown = await http.get(f"/api/v1/sets/{BN}/bundle?release=v9-2030-01-01", headers=AUTH)
    assert unknown.status_code == 404 and error(unknown)["code"] == "set_not_found"


async def test_a_withdrawn_sets_paper_is_not_served_to_a_learner_who_never_took_it(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    other = "00000000-0000-4000-8000-000000000002"
    name, _ = await _withdraw_with_attempt(db_session, other)  # someone else's attempt

    response = await http.get(f"/api/v1/sets/{BN}/bundle?release={name}", headers=AUTH)

    assert response.status_code == 404 and error(response)["code"] == "set_not_found"


async def test_a_withdrawn_ranked_sets_paper_still_has_its_answers_withheld(
    app: FastAPI, http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    # A mock taken before the set became ranked-only; no ranked hand-in yet; then the bank withdraws it.
    app.state.ranked_sets = RankedSets(frozenset({BN}), timedelta(hours=24))
    name, _ = await _withdraw_with_attempt(db_session, USER["uid"])

    served = await http.get(f"/api/v1/sets/{BN}/bundle?release={name}", headers=AUTH)

    assert served.status_code == 200
    assert served.json()["answers_withheld"] is True
    assert all(q["answer"] is None for q in served.json()["questions"])
    assert served.headers["ETag"].startswith('"W-')


# --- GET /courses/{course_id} ----------------------------------------------------------------------------------------


@pytest.mark.parametrize("note_code, course_id", [(BN, "DU-B-bn"), (EN, "DU-A-en")])
async def test_course_detail_lists_each_set_from_its_current_release(
    note_code: str,
    course_id: str,
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    db_session: AsyncSession,
    imported: None,
) -> None:
    current = await release(db_session, note_code)
    questions = current.bundle["questions"]

    response = await http.get(f"/api/v1/courses/{course_id}", headers=AUTH)

    assert response.status_code == 200, response.text
    body = response.json()
    assert body["id"] == course_id and body["set_count"] == 1
    assert body["sets"] == [
        {
            "note_code": note_code,
            "academic_year": "2025-26",
            "year_label": current.bundle["academic_year"],
            "set_label": current.bundle["set_label"],
            "language": current.bundle["language"],
            "release": current.release,
            "question_count": len(questions),
            "held_count": sum(1 for q in questions if q["held"]),
            "bonus_count": sum(1 for q in questions if q["bonus_reason"] is not None),
            "bonus_only_count": sum(
                1 for q in questions if q["bonus_reason"] is not None and q["answer"] is None and not q["held"]
            ),
            "duration_min": current.bundle["duration_min"],
            "negative_marking": "0.25",
            "mark_per_correct": None,
            "twin_note_code": None,  # the twin (DU_A_2025-26 for the EN set) is not imported in these tests
            "ranked": False,  # content/ranked/ranked_sets.json lists none (F050)
        }
    ]
    assert body["sets"][0]["question_count"] == current.total_questions


async def test_an_unknown_course_is_course_not_found(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    response = await http.get("/api/v1/courses/NOPE", headers=AUTH)
    assert response.status_code == 404
    assert error(response)["code"] == "course_not_found"


async def test_sets_are_newest_year_first_with_their_own_label_counts_and_marking(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    await add_set(
        db_session, "DU_B_2019-20", "DU-B-bn", set_label="Set 2",
        questions=[(False, False), (True, False), (False, True), (True, True), (False, False)],
    )  # fmt: skip

    sets = (await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)).json()["sets"]

    assert [s["academic_year"] for s in sets] == ["2025-26", "2019-20"]
    older = sets[1]
    assert older["year_label"] == OLDER_YEAR and older["set_label"] == "Set 2"
    assert (older["question_count"], older["held_count"], older["bonus_count"]) == (5, 2, 2)
    assert (older["duration_min"], older["negative_marking"]) == (30, "0.20")
    assert sets[0]["question_count"] == 60  # the other set's rows are not mixed in


async def test_a_twin_is_named_only_when_it_is_served(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    await add_set(db_session, "DU_B_2019-20", "DU-B-bn", twin=BN)
    await add_set(db_session, "DU_B_2018-19", "DU-B-bn", year="2018-19", twin="DU_B_2018-19_EN")  # never imported

    sets = {s["note_code"]: s for s in (await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)).json()["sets"]}
    assert sets["DU_B_2019-20"]["twin_note_code"] == BN
    assert sets["DU_B_2018-19"]["twin_note_code"] is None

    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == BN).values(status="UPCOMING"))
    await db_session.commit()
    sets = {s["note_code"]: s for s in (await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)).json()["sets"]}
    assert sets["DU_B_2019-20"]["twin_note_code"] is None  # a hidden twin is not offered either


async def test_a_current_release_without_a_stored_release_is_hidden_everywhere(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    await db_session.execute(
        update(QuestionSet).where(QuestionSet.note_code == BN).values(current_release="v9-2030-01-01")
    )
    await db_session.commit()

    listed = (await http.get("/api/v1/courses", headers=AUTH)).json()
    assert {c["id"]: c["set_count"] for c in listed["items"]}["DU-B-bn"] == 0
    assert (await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)).json()["sets"] == []
    assert (await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)).status_code == 404


# --- GET /sets/{note_code}/bundle ------------------------------------------------------------------------------------


async def test_the_bundle_is_the_stored_release_with_answers_and_an_etag(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    current = await release(db_session, BN)

    response = await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)

    assert response.status_code == 200, response.text
    assert response.json() == current.bundle  # every answer, held flag and explanation as stored, nothing rewritten
    assert response.headers["content-type"] == "application/json"
    digest = current.source_hash.removeprefix("sha256:")[:16]
    assert response.headers["etag"] == f'"{current.release}:{digest}"'
    assert response.headers["cache-control"] == "private, max-age=0, must-revalidate"
    assert all("answer" in q for q in response.json()["questions"])  # phase D (Q-06): answers are included


async def test_the_bundle_equals_the_committed_bundle_file(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    current = await release(db_session, BN)
    on_disk = json.loads((bundles_dir() / f"{BN}@{current.release}.json").read_text(encoding="utf-8"))
    assert (await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)).json() == on_disk


@pytest.mark.parametrize("header", ["{etag}", "W/{etag}", '"other", {etag}', "*", '"x" , W/{etag} '])
async def test_a_matching_if_none_match_is_304_without_a_body(
    header: str, http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    etag = (await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)).headers["etag"]

    response = await http.get(f"/api/v1/sets/{BN}/bundle", headers={**AUTH, "If-None-Match": header.format(etag=etag)})

    assert response.status_code == 304
    assert response.content == b""
    assert response.headers["etag"] == etag
    assert response.headers["cache-control"] == "private, max-age=0, must-revalidate"


@pytest.mark.parametrize("header", ['"v1-2026-12-14:0000000000000000"', "", "garbage", '"v1-2026-12-14"'])
async def test_a_stale_or_unknown_etag_gets_the_full_bundle(
    header: str, http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    response = await http.get(f"/api/v1/sets/{BN}/bundle", headers={**AUTH, "If-None-Match": header})
    assert response.status_code == 200
    assert response.json()["note_code"] == BN


async def test_a_new_release_changes_the_etag_and_serves_the_new_bundle(
    http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, catalog: Catalog, imported: None
) -> None:
    old = (await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)).headers["etag"]
    newer = page(BN, '"release_version": "v1 (14 Dec 2026)"', '"release_version": "v2 (20 Dec 2026)"')
    result = await run(db_session, catalog, pages={BN: newer})
    assert [s.outcome for s in result.sets] == ["unchanged", "new_release"]

    response = await http.get(f"/api/v1/sets/{BN}/bundle", headers={**AUTH, "If-None-Match": old})

    assert response.status_code == 200
    assert response.json()["release"] == "v2-2026-12-20"
    assert response.headers["etag"] != old and response.headers["etag"].startswith('"v2-2026-12-20:')
    detail = (await http.get("/api/v1/courses/DU-B-bn", headers=AUTH)).json()
    assert [s["release"] for s in detail["sets"]] == ["v2-2026-12-20"]
    assert (detail["sets"][0]["question_count"], detail["sets"][0]["held_count"]) == (60, 2)  # v2 rows only


async def test_an_unknown_set_is_set_not_found(http: httpx.AsyncClient, c365: respx.MockRouter, imported: None) -> None:
    response = await http.get("/api/v1/sets/NOPE/bundle", headers=AUTH)
    assert response.status_code == 404
    assert error(response)["code"] == "set_not_found"


@pytest.mark.parametrize("path", ["/api/v1/sets/NOPE/bundle", f"/api/v1/sets/{BN}/bundle"])
async def test_if_none_match_star_never_hides_a_404(
    path: str, http: httpx.AsyncClient, c365: respx.MockRouter, db_session: AsyncSession, imported: None
) -> None:
    await db_session.execute(update(Course).where(Course.id == "DU-B-bn").values(is_active=False))
    await db_session.commit()
    response = await http.get(path, headers={**AUTH, "If-None-Match": "*"})
    assert response.status_code == 404 and error(response)["code"] == "set_not_found"


async def test_another_sets_etag_with_the_same_release_name_gets_the_bundle(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    other = (await http.get(f"/api/v1/sets/{EN}/bundle", headers=AUTH)).headers["etag"]
    mine = (await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)).headers["etag"]
    forged = mine.split(":")[0] + ":" + other.split(":")[1]  # BN's release name with EN's source hash
    assert forged.split(":")[0] == mine.split(":")[0] and forged != mine  # only the hash part tells them apart
    response = await http.get(f"/api/v1/sets/{BN}/bundle", headers={**AUTH, "If-None-Match": forged})
    assert response.status_code == 200 and response.json()["note_code"] == BN


async def test_if_none_match_without_a_token_is_401(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    etag = (await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)).headers["etag"]
    response = await http.get(f"/api/v1/sets/{BN}/bundle", headers={"If-None-Match": etag})
    assert response.status_code == 401 and "etag" not in response.headers


# --- ETag helpers ---------------------------------------------------------------------------------------------------


def test_etag_is_release_and_hash_prefix() -> None:
    assert etag_for("v2-2026-12-13", "sha256:" + "ab" * 32) == '"v2-2026-12-13:' + "ab" * 8 + '"'


@pytest.mark.parametrize(
    "header, expected",
    [(None, False), ("", False), ('"r:1"', True), ('W/"r:1"', True), ("*", True), ('"r:2", "r:1"', True),
     ('"r:2"', False), ("r:1", False), ('"R:1"', False)],
)  # fmt: skip
def test_if_none_match_uses_weak_comparison(header: str | None, expected: bool) -> None:
    assert matches(header, '"r:1"') is expected
