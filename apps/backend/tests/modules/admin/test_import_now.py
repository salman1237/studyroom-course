"""F088: Import now. A console admin starts an import of every published set (the same as the daily sync).

POST /api/v1/admin/import-runs starts the job on a thread of its own and answers with the stored run; one import at
a time (a PostgreSQL advisory lock shared with the daily sync and the command line). The job's parts run here on the
per-test rolled-back session with the recorded pages (no network); the real job and the command line are only run up
to the lock, so nothing they would commit is left behind. Campus365 /auth/me is mocked with respx."""

import asyncio
import concurrent.futures
import io
import json
import threading
import time
import uuid
from collections.abc import AsyncIterator, Iterator
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import URL, func, select
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession

import app.importer.__main__ as cli
import app.importer.run as run_module
import app.modules.admin.import_now as import_now_module
from app.core.config import Settings
from app.core.db import get_session
from app.domain.ranked import RankedSets
from app.importer.catalog import Catalog
from app.importer.demo import DemoSets
from app.importer.fetch import FetchError
from app.importer.models import ImportRun
from app.importer.now import (
    close_interrupted,
    import_all_now,
    release_import_lock,
    start_run,
    try_import_lock,
)
from app.main import create_app
from app.modules.admin.content import ContentService, get_content_service
from app.modules.admin.import_now import ImportNow, Ready, StartedBy, database_job
from app.modules.content.models import QuestionSet
from tests.db_utils import engine_for
from tests.importer.test_import_all import DEMO, PageFetcher, catalog_data, make_catalog

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_admin"}
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
TOKENS = {"admin-token": ADMIN, "student-token": STUDENT}
AS_ADMIN = {"Authorization": "Bearer admin-token"}
RUNS = "/api/v1/admin/import-runs"


def _me(request: httpx.Request) -> httpx.Response:
    user = TOKENS.get(request.headers.get("authorization", "").removeprefix("Bearer "))
    return httpx.Response(200, json=user) if user else httpx.Response(401, json={"message": "Unauthenticated"})


class FakeJob:
    """Stands in for the real job on the import thread: records who started it and answers `ready` as told."""

    def __init__(self, answer: uuid.UUID | BaseException | None = None, *, never: bool = False) -> None:
        self.answer, self.never = answer, never
        self.started: list[StartedBy] = []

    async def __call__(self, by: StartedBy, ready: Ready) -> None:
        self.started.append(by)
        if self.never:
            await asyncio.sleep(5)
            return
        if isinstance(self.answer, BaseException):
            raise self.answer
        ready.set_result(self.answer)


@pytest.fixture
def job() -> FakeJob:
    return FakeJob()


@pytest.fixture
def app(db_session: AsyncSession, job: FakeJob) -> FastAPI:
    settings = Settings(_env_file=None, app_env="ci", c365_api_base=C365, admin_uids=ADMIN["uid"])
    application = create_app(settings)

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    ranked = RankedSets(sets=frozenset(), grace=timedelta(hours=24))
    application.dependency_overrides[get_content_service] = lambda: ContentService(db_session, ranked)
    application.state.import_now = ImportNow(job, start_timeout=0.5)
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


async def stored_run(session: AsyncSession, **values: Any) -> ImportRun:
    row = ImportRun(mode="all", **values)
    session.add(row)
    await session.commit()  # a savepoint of the test's transaction
    return row


# --- the route -----------------------------------------------------------------------------------------------------


async def test_import_now_starts_an_import_and_answers_with_its_run(
    http: httpx.AsyncClient, db_session: AsyncSession, job: FakeJob
) -> None:
    row = await stored_run(
        db_session, started_by=ADMIN["uid"], started_by_username=ADMIN["username"], report={"planned": None}
    )
    job.answer = row.id

    response = await http.post(RUNS, headers=AS_ADMIN)

    assert response.status_code == 201, response.text
    assert response.headers["cache-control"] == "no-store"
    body = response.json()
    assert (body["id"], body["mode"], body["finished_at"]) == (str(row.id), "all", None)
    assert (body["started_from_console"], body["started_by_username"], body["planned"]) == (True, "test_admin", None)
    assert job.started == [StartedBy(uid=ADMIN["uid"], username=ADMIN["username"])]


async def test_while_another_import_runs_it_is_409_and_nothing_starts(http: httpx.AsyncClient, job: FakeJob) -> None:
    job.answer = None  # the job found the lock taken

    response = await http.post(RUNS, headers=AS_ADMIN)

    assert response.status_code == 409
    assert response.json()["error"]["code"] == "import_running"
    assert "already running" in response.json()["error"]["message"]


@pytest.mark.parametrize(
    "failure", [OSError("connection refused"), DBAPIError("SELECT 1", None, Exception("down"))], ids=["os", "dbapi"]
)
async def test_a_database_that_cannot_be_reached_is_503(
    http: httpx.AsyncClient, job: FakeJob, failure: BaseException
) -> None:
    job.answer = failure
    response = await http.post(RUNS, headers=AS_ADMIN)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "db_unavailable"


async def test_a_job_that_never_stores_its_run_is_503_not_a_hung_request(http: httpx.AsyncClient, job: FakeJob) -> None:
    job.never = True
    response = await http.post(RUNS, headers=AS_ADMIN)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "db_unavailable"


async def test_a_request_that_gives_up_cancels_the_job_so_it_starts_nothing(job: FakeJob) -> None:
    told: list[bool] = []
    gave_up = threading.Event()

    async def slow(_by: StartedBy, ready: Ready) -> None:
        await asyncio.to_thread(gave_up.wait, 5)
        try:
            ready.set_result(uuid.uuid4())
            told.append(True)
        except concurrent.futures.InvalidStateError:
            told.append(False)

    with pytest.raises(Exception, match="no import was started"):
        await ImportNow(slow, start_timeout=0.1).start(StartedBy(uid=ADMIN["uid"], username=None))
    gave_up.set()
    for _ in range(50):
        if told:
            break
        await asyncio.sleep(0.02)
    assert told == [False]  # the job learns it was given up on, so the real one stores or imports nothing


async def test_a_job_answering_as_the_request_times_out_wins_and_is_not_reported_as_not_started() -> None:
    """The job hands over its run id just before the deadline while the request's loop is busy: the run is real, so
    the request answers with it (not 503 "no import was started" while the import goes on under the admin's name)."""
    run_id = uuid.uuid4()
    told: list[bool] = []

    async def prompt(_by: StartedBy, ready: Ready) -> None:
        await asyncio.sleep(0.05)
        ready.set_result(run_id)
        told.append(True)

    request = asyncio.ensure_future(
        ImportNow(prompt, start_timeout=0.1).start(StartedBy(uid=ADMIN["uid"], username=None))
    )
    await asyncio.sleep(0)  # the request starts the thread and waits
    time.sleep(0.25)  # this loop is busy past the deadline; the job answers meanwhile  # noqa: ASYNC251
    assert await request == run_id
    assert told == [True]


async def test_only_a_console_admin_may_start_an_import(http: httpx.AsyncClient, job: FakeJob) -> None:
    assert (await http.post(RUNS)).status_code == 401
    refused = await http.post(RUNS, headers={"Authorization": "Bearer student-token"})
    assert refused.status_code == 403
    assert refused.json()["error"]["code"] == "not_admin"
    assert job.started == []


async def test_campus365_down_is_503_and_nothing_starts(
    http: httpx.AsyncClient, c365: respx.MockRouter, job: FakeJob
) -> None:
    c365.get(ME).mock(side_effect=httpx.ConnectTimeout("timeout"))
    assert (await http.post(RUNS, headers=AS_ADMIN)).status_code == 503
    assert job.started == []


async def test_a_running_import_shows_how_far_it_has_got(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    done = {"note_code": "DU_B_2025-26", "outcome": "imported", "error": None}
    row = await stored_run(db_session, sets_ok=1, report={"planned": 3, "sets": [done], "aborted": None})

    listed = (await http.get(RUNS, headers=AS_ADMIN)).json()["items"]
    detail = (await http.get(f"{RUNS}/{row.id}", headers=AS_ADMIN)).json()

    assert [(r["id"], r["planned"], r["sets_ok"], r["finished_at"]) for r in listed] == [(str(row.id), 3, 1, None)]
    assert listed[0]["started_from_console"] is False and listed[0]["started_by_username"] is None
    assert [s["note_code"] for s in detail["sets"]] == ["DU_B_2025-26"]


@pytest.mark.parametrize("planned", ["3", -1, True, None])
async def test_a_planned_count_of_another_shape_is_not_shown(
    http: httpx.AsyncClient, db_session: AsyncSession, planned: object
) -> None:
    await stored_run(db_session, report={"planned": planned})
    assert (await http.get(RUNS, headers=AS_ADMIN)).json()["items"][0]["planned"] is None


# --- the job's parts on the test session ---------------------------------------------------------------------------


async def test_the_job_imports_every_published_set_into_the_run_it_stored(db_session: AsyncSession) -> None:
    catalog = make_catalog()
    row = await start_run(db_session, started_by=ADMIN["uid"], started_by_username=ADMIN["username"])

    result = await import_all_now(
        db_session, PageFetcher(catalog), row, catalog=catalog, demo=DemoSets.model_validate(DEMO)
    )

    assert result is not None
    stored = await db_session.get(ImportRun, row.id, populate_existing=True)
    assert stored is not None and stored.finished_at is not None
    assert (stored.mode, stored.started_by, stored.started_by_username) == ("all", ADMIN["uid"], "test_admin")
    assert stored.report["planned"] == len(result.sets) == len(stored.report["sets"])
    assert (stored.sets_ok, stored.sets_failed) == (result.sets_ok, result.sets_failed)
    assert result.sets_ok >= 3  # the recorded pages; DU_A_2024-25 has none and fails, as in F051's tests
    assert await db_session.scalar(select(func.count()).select_from(QuestionSet)) == result.sets_ok
    assert await db_session.scalar(select(func.count()).select_from(ImportRun)) == 1  # into this run, no other


async def test_each_set_is_saved_to_the_run_as_soon_as_it_is_done(
    db_session: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    catalog = make_catalog()
    row = await start_run(db_session, started_by=None, started_by_username=None)
    seen: list[tuple[int, int, bool]] = []
    save = run_module._progress

    async def watched(session: AsyncSession, run_row: ImportRun, result: run_module.RunResult) -> None:
        await save(session, run_row, result)
        stored = await session.get(ImportRun, run_row.id, populate_existing=True)
        assert stored is not None
        seen.append((len(stored.report["sets"]), stored.sets_ok + stored.sets_failed, stored.finished_at is None))
        await session.commit()

    monkeypatch.setattr(run_module, "_progress", watched)
    result = await import_all_now(
        db_session, PageFetcher(catalog), row, catalog=catalog, demo=DemoSets.model_validate(DEMO)
    )

    assert result is not None
    assert seen == [(n, n, True) for n in range(len(result.sets) + 1)]  # nothing yet, then one more each time


async def test_a_catalogue_with_no_published_set_closes_the_run_with_why(db_session: AsyncSession) -> None:
    data = catalog_data()
    for note in data["notes"]:
        note["status"] = "UPCOMING"
    row = await start_run(db_session, started_by=ADMIN["uid"], started_by_username=ADMIN["username"])

    result = await import_all_now(db_session, PageFetcher(make_catalog()), row, catalog=Catalog.from_data(data))

    assert result is None
    stored = await db_session.get(ImportRun, row.id, populate_existing=True)
    assert stored is not None and stored.finished_at is not None
    assert stored.report["aborted"] == "CatalogError"
    assert stored.report["error"].startswith("ERROR  catalogue: no PUBLISHED set\nWHY ")
    assert stored.report["sets"] == []
    assert await db_session.scalar(select(func.count()).select_from(QuestionSet)) == 0


async def test_the_console_shows_why_a_run_could_not_start(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    why = "ERROR  catalogue: no PUBLISHED set\nWHY    test\nFIX    test"
    then = datetime(2026, 12, 26, 9, 0, tzinfo=UTC)
    row = await stored_run(db_session, finished_at=then, report={"aborted": "CatalogError", "error": why, "sets": []})
    other = await stored_run(db_session, finished_at=then, report={"error": 7})

    detail = (await http.get(f"{RUNS}/{row.id}", headers=AS_ADMIN)).json()
    assert (detail["error"], detail["run"]["aborted"], detail["sets"]) == (why, "CatalogError", [])
    assert (await http.get(f"{RUNS}/{other.id}", headers=AS_ADMIN)).json()["error"] is None


async def test_a_catalogue_that_cannot_be_fetched_closes_the_run_with_why(db_session: AsyncSession) -> None:
    class Down(PageFetcher):
        def get(self, path: str) -> httpx.Response:
            raise FetchError(f"ERROR  GET {path} failed: HTTP 503\nWHY    test\nFIX    test")

    row = await start_run(db_session, started_by=None, started_by_username=None)
    assert await import_all_now(db_session, Down(make_catalog()), row) is None
    stored = await db_session.get(ImportRun, row.id, populate_existing=True)
    assert stored is not None and stored.finished_at is not None
    assert stored.report["aborted"] == "FetchError" and "HTTP 503" in stored.report["error"]


async def test_runs_a_dead_process_left_unfinished_are_closed_as_interrupted(db_session: AsyncSession) -> None:
    then = datetime(2026, 12, 25, 21, 0, tzinfo=UTC)
    dead = await stored_run(db_session, report={"planned": 5, "sets": []})
    done = await stored_run(db_session, finished_at=then, report={"aborted": None})

    assert await close_interrupted(db_session) == 1

    for row in (dead, done):
        await db_session.refresh(row)
    assert dead.finished_at is not None and dead.report == {"planned": 5, "sets": [], "aborted": "Interrupted"}
    assert done.finished_at == then and done.report == {"aborted": None}


# --- the lock, the real job and the command line (up to the lock: they commit nothing) -----------------------------


@pytest.fixture
async def holder(migrated_db_url: URL) -> AsyncIterator[AsyncConnection]:
    """Another import, holding the lock on a connection of its own."""
    engine = engine_for(migrated_db_url)
    try:
        async with engine.connect() as conn:
            assert await try_import_lock(conn)
            yield conn
            await release_import_lock(conn)
    finally:
        await engine.dispose()


def settings_for(url: URL) -> Settings:
    return Settings(_env_file=None, app_env="ci", database_url=url.render_as_string(hide_password=False))


async def count_runs(url: URL) -> int:
    engine = engine_for(url)
    try:
        async with engine.connect() as conn:
            return int(await conn.scalar(select(func.count()).select_from(ImportRun)) or 0)
    finally:
        await engine.dispose()


async def test_the_lock_is_one_import_at_a_time(migrated_db_url: URL, holder: AsyncConnection) -> None:
    engine = engine_for(migrated_db_url)
    try:
        async with engine.connect() as other:
            assert not await try_import_lock(other)
            await release_import_lock(holder)
            assert await try_import_lock(other)  # free once the first one is done
            await release_import_lock(other)
            assert await try_import_lock(holder)  # the fixture releases it again
    finally:
        await engine.dispose()


async def test_the_real_job_starts_nothing_while_another_import_holds_the_lock(
    migrated_db_url: URL, holder: AsyncConnection
) -> None:
    starter = ImportNow(database_job(settings_for(migrated_db_url), lambda _base: PageFetcher(make_catalog())))
    with pytest.raises(Exception, match="already running") as refused:
        await starter.start(StartedBy(uid=ADMIN["uid"], username=ADMIN["username"]))
    assert type(refused.value).__name__ == "ImportRunningError"
    assert await count_runs(migrated_db_url) == 0


async def test_the_real_job_with_the_database_down_is_503(migrated_db_url: URL) -> None:
    down = settings_for(migrated_db_url.set(port=1))
    starter = ImportNow(database_job(down, lambda _base: PageFetcher(make_catalog())), start_timeout=10)
    with pytest.raises(Exception) as failed:
        await starter.start(StartedBy(uid=ADMIN["uid"], username=None))
    assert type(failed.value).__name__ == "DatabaseUnavailableError"


async def test_a_job_failing_after_it_stored_the_run_is_logged_not_lost(log_stream: io.StringIO) -> None:
    run_id = uuid.uuid4()

    async def job(_by: StartedBy, ready: Ready) -> None:
        ready.set_result(run_id)
        raise RuntimeError("a bug after the run was stored")

    assert await ImportNow(job).start(StartedBy(uid=ADMIN["uid"], username=None)) == run_id
    for _ in range(50):  # the thread's own last word, written after the job ended
        if "import_now_failed" in log_stream.getvalue():
            break
        await asyncio.sleep(0.05)
    lines = [json.loads(line) for line in log_stream.getvalue().splitlines() if line.strip()]
    failed = [line for line in lines if line["event"] == "import_now_failed"]
    assert failed and failed[0]["error"] == "RuntimeError"


async def run_job_with(
    url: URL, ready: Ready, monkeypatch: pytest.MonkeyPatch, *, cancel_after_row: bool = False
) -> PageFetcher:
    """Run the real job on this loop (not a thread), optionally giving up right after it stored its row."""
    fetcher = PageFetcher(make_catalog())
    if cancel_after_row:
        real_start = import_now_module.start_run

        async def start_then_give_up(session: AsyncSession, **who: str | None) -> ImportRun:
            row = await real_start(session, **who)
            assert ready.cancel()
            return row

        monkeypatch.setattr(import_now_module, "start_run", start_then_give_up)
    await database_job(settings_for(url), lambda _base: fetcher)(StartedBy(uid=ADMIN["uid"], username="x"), ready)
    return fetcher


async def lock_is_free(url: URL) -> bool:
    engine = engine_for(url)
    try:
        async with engine.connect() as conn:
            got = await try_import_lock(conn)
            if got:
                await release_import_lock(conn)
            return got
    finally:
        await engine.dispose()


async def test_a_request_that_gave_up_before_the_lock_starts_nothing(
    migrated_db_url: URL, monkeypatch: pytest.MonkeyPatch
) -> None:
    ready: Ready = concurrent.futures.Future()
    ready.cancel()  # the request timed out while the job waited for the database

    fetcher = await run_job_with(migrated_db_url, ready, monkeypatch)

    assert await count_runs(migrated_db_url) == 0
    assert fetcher.requested == []
    assert await lock_is_free(migrated_db_url)


async def test_a_request_that_gave_up_after_the_row_was_stored_leaves_it_closed_unrun(
    migrated_db_url: URL, monkeypatch: pytest.MonkeyPatch
) -> None:
    ready: Ready = concurrent.futures.Future()
    engine = engine_for(migrated_db_url)
    try:
        fetcher = await run_job_with(migrated_db_url, ready, monkeypatch, cancel_after_row=True)
        async with engine.connect() as conn:
            rows = (await conn.execute(select(ImportRun.__table__))).mappings().all()
            assert len(rows) == 1
            row = rows[0]
            assert row["finished_at"] is not None  # never shown as running
            assert row["report"]["aborted"] == "NotStarted"
            assert "gave up before the run was stored" in row["report"]["error"]
            assert fetcher.requested == []  # nothing was imported
            assert await lock_is_free(migrated_db_url)
            await conn.execute(ImportRun.__table__.delete().where(ImportRun.__table__.c.id == row["id"]))
            await conn.commit()
    finally:
        await engine.dispose()


async def test_the_list_says_whether_an_import_holds_the_lock(
    http: httpx.AsyncClient, db_session: AsyncSession, migrated_db_url: URL
) -> None:
    row = await stored_run(db_session, started_at=datetime.now(UTC) - timedelta(minutes=5), finished_at=None)
    # an unfinished run alone isn't "running": the process that ran it may have died
    assert (await http.get(RUNS, headers=AS_ADMIN)).json()["import_running"] is False
    assert (await http.get(f"{RUNS}/{row.id}", headers=AS_ADMIN)).json()["import_running"] is False
    engine = engine_for(migrated_db_url)
    try:
        async with engine.connect() as other:
            assert await try_import_lock(other)
            assert (await http.get(RUNS, headers=AS_ADMIN)).json()["import_running"] is True
            assert (await http.get(f"{RUNS}/{row.id}", headers=AS_ADMIN)).json()["import_running"] is True
            await release_import_lock(other)
    finally:
        await engine.dispose()
    assert (await http.get(RUNS, headers=AS_ADMIN)).json()["import_running"] is False


@pytest.mark.parametrize("which", [["--all"], ["--demo"]], ids=["all", "demo"])
async def test_the_command_line_refuses_while_another_import_runs(
    migrated_db_url: URL,
    holder: AsyncConnection,
    monkeypatch: pytest.MonkeyPatch,
    tmp_path: Path,
    which: list[str],
) -> None:
    catalog_file = tmp_path / "dashboard_data.json"
    catalog_file.write_text(json.dumps(catalog_data(), ensure_ascii=False), encoding="utf-8")
    demo_file = tmp_path / "demo_sets.json"
    demo_file.write_text(json.dumps(DEMO, ensure_ascii=False), encoding="utf-8")
    monkeypatch.setenv("DATABASE_URL", migrated_db_url.render_as_string(hide_password=False))
    fetcher = PageFetcher(make_catalog())
    stdout, stderr = io.StringIO(), io.StringIO()
    argv = ["import", *which, "--catalog-file", str(catalog_file), "--demo-file", str(demo_file)]

    code = await asyncio.to_thread(cli.main, argv, stdout=stdout, stderr=stderr, fetcher_factory=lambda _: fetcher)

    assert code == 2
    assert stderr.getvalue().startswith("ERROR  another import is running\nWHY ")
    assert fetcher.requested == []  # refused before any set page was fetched
    assert await count_runs(migrated_db_url) == 0
