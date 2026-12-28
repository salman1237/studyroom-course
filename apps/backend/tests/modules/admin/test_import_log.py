"""F089: the detailed import log in the console. GET /api/v1/admin/import-runs/{id} carries, for each set, what the
importer printed for it (the outcome line's fields, maths fallbacks, HTML removed, re-grade notes, ERROR/WHY/FIX), and
GET /api/v1/admin/papers/{note_code}/imports is one paper's history across every run. All of it comes from the run's
stored report (`import_run.report`), which holds question content and release names only: no student's data.
Campus365 /auth/me is mocked with respx; the papers come from the real importer and its recorded pages."""

import dataclasses
import json
from datetime import timedelta

import httpx
import pytest
import respx
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

import tests.modules.admin.test_content as base
from app.importer.catalog import Catalog
from app.importer.models import ImportRun
from tests.importer.test_import_all import make_catalog, run_all
from tests.importer.test_import_cli import CATALOG_FILE, run
from tests.importer.test_withdraw import GONE, run_with, without
from tests.modules.admin.test_content import ADMIN, AS_ADMIN, ME, NOW, STUDENT, _run, get

# the console admin app, Campus365 mock and client of the F083 tests
app, c365, http, ranked = base.app, base.c365, base.http, base.ranked

ISSUE = {"question_id": "Q12", "field": "option_b", "detail": "span, font"}


async def test_a_run_shows_everything_the_importer_printed_for_each_set(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    result = await run(db_session, Catalog.load(CATALOG_FILE))
    runs = (await get(http, "/import-runs"))["items"]
    data = await get(http, f"/import-runs/{runs[0]['id']}")
    by_code = {s["note_code"]: s for s in data["sets"]}
    assert set(by_code) == {s.note_code for s in result.sets}
    for item in result.sets:  # what the importer returned is what the console shows, line for line
        shown = by_code[item.note_code]
        printed = dataclasses.asdict(item)
        for key in ("latex_fallbacks", "html_removed", "notes", "regrade_reasons", "twin_note_code", "regraded",
                    "regrade_not_comparable", "regrade_failed", "release", "questions", "held", "bonus"):  # fmt: skip
            assert shown[key] == printed[key], (item.note_code, key)
    assert data["withdrawal_error"] is None
    # the recorded pages need some cleaning, so the comparison above isn't of empty lists only
    assert any(s["html_removed"] or s["latex_fallbacks"] for s in data["sets"])


async def test_a_sets_detail_lines_are_read_defensively(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    entry = {
        "note_code": "DU_B_2025-26",
        "outcome": "new_release",
        "twin_note_code": 5,
        "latex_fallbacks": [ISSUE, {"question_id": "Q1"}, "MathML", None, {"question_id": "Q2", "field": "text"}],
        "html_removed": "not a list",
        "regraded": "3",
        "regrade_reasons": ["r1 → r2: an answered question was reworded", 7],
        "notes": ["questions sorted by number: the page lists them out of order", {"x": 1}],
    }
    row = _run(NOW, {"sets": [entry]})
    db_session.add(row)
    await db_session.flush()
    (shown,) = (await get(http, f"/import-runs/{row.id}"))["sets"]
    assert shown["latex_fallbacks"] == [ISSUE, {"question_id": "Q2", "field": "text", "detail": ""}]
    assert (shown["html_removed"], shown["twin_note_code"], shown["regraded"]) == ([], None, 0)
    assert shown["regrade_reasons"] == ["r1 → r2: an answered question was reworded"]
    assert shown["notes"] == ["questions sorted by number: the page lists them out of order"]  # F102


async def test_a_run_stored_before_notes_existed_shows_none(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    row = _run(NOW, {"sets": [{"note_code": "DU_B_2025-26", "outcome": "unchanged"}]})
    db_session.add(row)
    await db_session.flush()
    (shown,) = (await get(http, f"/import-runs/{row.id}"))["sets"]
    assert shown["notes"] == []


async def test_withdrawals_it_refused_say_why(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    why = "ERROR  withdrawal refused: 9 of 12 stored sets\nWHY    likely a truncated catalogue\nFIX    look"
    row = _run(NOW, {"sets": [], "withdrawal_refused": why})
    db_session.add(row)
    await db_session.flush()
    data = await get(http, f"/import-runs/{row.id}")
    assert data["run"]["withdrawal_refused"] is True
    assert data["withdrawal_error"] == why


async def test_a_papers_history_lists_every_run_that_tried_or_withdrew_it(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    await run_all(db_session, make_catalog())
    # one test transaction gives every run the same now(): date the first run earlier, as a real day apart would
    await db_session.execute(update(ImportRun).values(started_at=NOW - timedelta(days=1)))
    await run_with(db_session, without(GONE))  # the question bank stopped publishing GONE

    data = await get(http, f"/papers/{GONE}/imports")
    assert (data["note_code"], data["total"], data["page"], data["per_page"]) == (GONE, 2, 1, 20)
    newest, oldest = data["items"]
    assert newest["set"] is None  # not in the catalogue any more, so not tried
    assert newest["withdrawn"] == {"note_code": GONE, "status": "WITHDRAWN"}
    assert oldest["withdrawn"] is None
    assert oldest["set"]["note_code"] == GONE and oldest["set"]["outcome"] == "imported"
    assert newest["run"]["started_at"] > oldest["run"]["started_at"]

    page2 = await get(http, f"/papers/{GONE}/imports?per_page=1&page=2")
    assert [i["run"]["id"] for i in page2["items"]] == [oldest["run"]["id"]]
    # a paper the second run tried again is in both runs too, each with its own outcome
    kept = await get(http, "/papers/DU_B_2025-26/imports")
    assert [i["set"]["outcome"] for i in kept["items"]] == ["unchanged", "imported"]


async def test_a_paper_no_run_named_has_an_empty_history_and_a_bad_code_is_422(http: httpx.AsyncClient) -> None:
    assert await get(http, "/papers/NOPE_X_2020-21/imports") == {
        "note_code": "NOPE_X_2020-21", "items": [], "page": 1, "per_page": 20, "total": 0,
    }  # fmt: skip
    for bad in ("a%20b", "x" * 65, "%E0%A6%95", "...", "-.-"):
        assert (await http.get(f"/api/v1/admin/papers/{bad}/imports", headers=AS_ADMIN)).status_code == 422
    for query in ("page=0", "per_page=101"):
        assert (await http.get(f"/api/v1/admin/papers/A/imports?{query}", headers=AS_ADMIN)).status_code == 422


async def test_the_log_names_no_student_and_shows_staff_by_username_only(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    # whatever a report might carry, only the schema's fields go out (an older or broken importer can't leak more)
    leak = {"email": "test.learner@example.com", "uid": STUDENT["uid"], "username": STUDENT["username"]}
    row = _run(
        NOW,
        {
            "sets": [{"note_code": "A", "outcome": "imported", "html_removed": [{**ISSUE, **leak}], **leak}],
            "withdrawn": [{"note_code": "A", "status": "WITHDRAWN", **leak}],
            **leak,
        },
    )
    row.started_by, row.started_by_username = ADMIN["uid"], ADMIN["username"]
    db_session.add(row)
    await db_session.flush()
    for path in (f"/import-runs/{row.id}", "/papers/A/imports"):
        text = json.dumps(await get(http, path))
        assert ADMIN["uid"] not in text  # the console admin is shown by username only
        assert STUDENT["uid"] not in text and STUDENT["username"] not in text
        assert "example.com" not in text


@pytest.mark.parametrize("path", ["/papers/DU_B_2025-26/imports"])
async def test_only_a_console_admin_may_read_a_papers_history(
    http: httpx.AsyncClient, c365: respx.MockRouter, path: str
) -> None:
    assert (await http.get(f"/api/v1/admin{path}")).status_code == 401
    refused = await http.get(f"/api/v1/admin{path}", headers={"Authorization": "Bearer student-token"})
    assert (refused.status_code, refused.json()["error"]["code"]) == (403, "not_admin")
    for method in ("POST", "PUT", "PATCH", "DELETE"):
        assert (await http.request(method, f"/api/v1/admin{path}", headers=AS_ADMIN)).status_code == 405
    c365.get(ME).mock(side_effect=httpx.ConnectTimeout("timeout"))
    assert (await http.get(f"/api/v1/admin{path}", headers=AS_ADMIN)).status_code == 503
