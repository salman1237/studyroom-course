"""F074: loading the guide into course-service and GET /api/v1/guide, /universities, /universities/{id} (public).

The fictional fixtures (tests/modules/universities/fixtures/) are loaded with the importer's own loader on the per-test
rolled-back `db_session`; nothing calls Campus365 (these routes need no token)."""

import io
import json
from collections.abc import AsyncIterator, Iterator
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import select
from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.importer.__main__ import main
from app.importer.guide import EmptyGuideError, load
from app.main import create_app
from app.modules.universities import repo
from app.modules.universities.document import University
from app.modules.universities.files import entry, read_guide
from app.modules.universities.models import GuideUniversity

FIXTURES = Path(__file__).parent / "fixtures"
C365 = "https://c365.test"


@pytest.fixture
def app(db_session: AsyncSession) -> FastAPI:
    application = create_app(Settings(_env_file=None, app_env="ci", c365_api_base=C365))

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    return application


@pytest.fixture
def no_campus365() -> Iterator[respx.MockRouter]:
    """Every Campus365 call fails the test: the guide is public."""
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        router.route().respond(500)
        yield router


@pytest.fixture
async def http(app: FastAPI, no_campus365: respx.MockRouter) -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://course.test") as client:
        yield client
    await app.state.c365_client.aclose()
    assert not no_campus365.calls, "the guide must never ask Campus365"


@pytest.fixture
async def loaded(db_session: AsyncSession) -> None:
    out = io.StringIO()
    await load(db_session, read_guide(FIXTURES), out)
    assert out.getvalue() == "guide: 2 added, 0 changed, 0 removed\n"


def fixture_doc(name: str) -> dict[str, Any]:
    return json.loads((FIXTURES / f"{name}.json").read_text(encoding="utf-8"))


async def test_the_whole_guide_without_a_token(http: httpx.AsyncClient, loaded: None) -> None:
    r = await http.get("/api/v1/guide")
    assert r.status_code == 200
    body = r.json()
    assert [u["id"] for u in body["universities"]] == ["QZ", "TU"]
    assert body["universities"][1] == entry(University.model_validate(fixture_doc("TU"))).doc
    assert body["updated_at"].endswith("Z")
    assert r.headers["cache-control"] == "public, max-age=0, must-revalidate"
    assert r.headers["etag"].startswith('"')


async def test_if_none_match_gives_304_until_the_data_changes(
    http: httpx.AsyncClient, loaded: None, db_session: AsyncSession
) -> None:
    etag = (await http.get("/api/v1/guide")).headers["etag"]
    same = await http.get("/api/v1/guide", headers={"If-None-Match": etag})
    assert same.status_code == 304 and same.content == b"" and same.headers["etag"] == etag
    assert (await http.get("/api/v1/guide", headers={"If-None-Match": "*"})).status_code == 304
    changed = fixture_doc("TU")
    changed["units"][0]["seats"] = 1250
    entries = [e for e in read_guide(FIXTURES) if e.university.id != "TU"] + [entry(University.model_validate(changed))]
    out = io.StringIO()
    await load(db_session, entries, out)
    assert out.getvalue() == "guide: 0 added, 1 changed, 0 removed\n"
    fresh = await http.get("/api/v1/guide", headers={"If-None-Match": etag})
    assert fresh.status_code == 200 and fresh.headers["etag"] != etag
    assert fresh.json()["universities"][1]["units"][0]["seats"] == 1250


async def test_an_empty_guide(http: httpx.AsyncClient) -> None:
    r = await http.get("/api/v1/guide")
    assert r.status_code == 200 and r.json() == {"universities": [], "updated_at": None}
    page = await http.get("/api/v1/universities")
    assert page.json() == {"items": [], "page": 1, "per_page": 20, "total": 0}


async def test_the_list_filters_and_pages(http: httpx.AsyncClient, loaded: None) -> None:
    everything = (await http.get("/api/v1/universities")).json()
    assert [u["id"] for u in everything["items"]] == ["QZ", "TU"], "sorted by English name"
    tu = everything["items"][1]
    assert tu == {
        "id": "TU",
        "name": {"en": "Test University of Science", "bn": "টেস্ট বিজ্ঞান বিশ্ববিদ্যালয়"},
        "short_name": {"en": "TU", "bn": "টেবি"},
        "ownership": "public",
        "category": "science_technology",
        "admission_test": "gst",
        "division": "Khulna",
        "established": 2001,
        "unit_count": 2,
    }
    assert everything["items"][0]["division"] is None and everything["items"][0]["established"] is None

    async def ids(query: str) -> list[str]:
        r = await http.get(f"/api/v1/universities?{query}")
        assert r.status_code == 200, r.text
        return [u["id"] for u in r.json()["items"]]

    assert await ids("ownership=private") == ["QZ"]
    assert await ids("category=science_technology") == ["TU"]
    assert await ids("division=Khulna") == ["TU"]
    assert await ids("q=private") == ["QZ"]
    assert await ids("q=epu") == ["QZ"], "short name, any case"
    assert await ids("q=বিজ্ঞান") == ["TU"], "Bangla name"
    assert await ids("q=%25") == [], "% is a character, not a wildcard"
    assert await ids("q=_") == [], "_ is a character, not a wildcard"
    assert await ids("q=qz") == ["QZ"], "the code"
    assert await ids("q=টেবি") == ["TU"], "Bangla short name"
    second = (await http.get("/api/v1/universities?per_page=1&page=2")).json()
    assert second["total"] == 2 and [u["id"] for u in second["items"]] == ["TU"]


async def test_a_university_without_short_name_or_test_is_listed(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    d = fixture_doc("QZ")
    del d["short_name"], d["profile"]["admission_test"]
    await load(db_session, [entry(University.model_validate(d))], io.StringIO())
    [item] = (await http.get("/api/v1/universities")).json()["items"]
    assert item["short_name"] is None and item["admission_test"] is None
    found = (await http.get("/api/v1/universities?q=example")).json()["items"]
    assert [u["id"] for u in found] == ["QZ"], "search still works without a short name"
    detail = (await http.get("/api/v1/universities/QZ")).json()
    assert "short_name" not in detail and "admission_test" not in detail["profile"]


async def test_unknown_filters_and_bad_paging_are_422(http: httpx.AsyncClient) -> None:
    for query in ("ownership=semi", "category=arts", "division=Dhakaa", "per_page=101", "page=0", "q="):
        r = await http.get(f"/api/v1/universities?{query}")
        assert r.status_code == 422, query
        assert r.json()["error"]["code"] == "validation_error"


async def test_one_university(http: httpx.AsyncClient, loaded: None) -> None:
    r = await http.get("/api/v1/universities/TU")
    assert r.status_code == 200
    assert r.json() == entry(University.model_validate(fixture_doc("TU"))).doc
    missing = await http.get("/api/v1/universities/NOPE")
    assert missing.status_code == 404
    assert missing.json()["error"]["code"] == "university_not_found"


async def test_a_database_outage_is_503(
    http: httpx.AsyncClient, monkeypatch: pytest.MonkeyPatch, log_stream: io.StringIO
) -> None:
    async def down(*_: object, **__: object) -> None:
        raise OperationalError("SELECT", {}, Exception("connection refused"))

    for name in ("all_universities", "list_universities", "get_university"):
        monkeypatch.setattr(repo, name, down)
    for path in ("/api/v1/guide", "/api/v1/universities", "/api/v1/universities/TU"):
        r = await http.get(path)
        assert r.status_code == 503, path
        assert r.json()["error"]["code"] == "db_unavailable"


async def test_a_load_commits(db_session: AsyncSession, monkeypatch: pytest.MonkeyPatch) -> None:
    commits = 0
    real = db_session.commit

    async def counting() -> None:
        nonlocal commits
        commits += 1
        await real()

    monkeypatch.setattr(db_session, "commit", counting)
    await load(db_session, read_guide(FIXTURES), io.StringIO())
    assert commits == 1


async def test_a_load_of_nothing_never_empties_the_guide(db_session: AsyncSession, tmp_path: Path) -> None:
    await load(db_session, read_guide(FIXTURES), io.StringIO())
    with pytest.raises(EmptyGuideError):
        await load(db_session, [], io.StringIO())
    assert len((await db_session.scalars(select(GuideUniversity))).all()) == 2
    out, err = io.StringIO(), io.StringIO()
    assert main(["guide", "--dir", str(tmp_path)], stdout=out, stderr=err) == 1
    assert "no university files" in err.getvalue() and "--allow-empty" in err.getvalue()
    await load(db_session, [], io.StringIO(), allow_empty=True)
    assert (await db_session.scalars(select(GuideUniversity))).all() == []


async def test_a_load_replaces_the_table(db_session: AsyncSession) -> None:
    out = io.StringIO()
    await load(db_session, read_guide(FIXTURES), out)
    await load(db_session, read_guide(FIXTURES), out)
    assert out.getvalue().splitlines()[-1] == "guide: 0 added, 0 changed, 0 removed"
    await load(db_session, [e for e in read_guide(FIXTURES) if e.university.id == "TU"], out)
    assert out.getvalue().splitlines()[-1] == "guide: 0 added, 0 changed, 1 removed"
    rows = (await db_session.scalars(select(GuideUniversity))).all()
    assert [(r.id, r.ownership, r.category, r.division, r.name_bn) for r in rows] == [
        ("TU", "public", "science_technology", "Khulna", "টেস্ট বিজ্ঞান বিশ্ববিদ্যালয়")
    ]
    assert rows[0].loaded_at is not None and rows[0].loaded_at <= datetime.now(UTC)
    assert rows[0].content_hash.startswith("sha256:")
