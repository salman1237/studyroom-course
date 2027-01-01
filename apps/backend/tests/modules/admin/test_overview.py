"""F082: the console overview, GET /api/v1/admin/overview (console admins only, ADMIN_UIDS).

Every figure is counted from stored rows, never estimated: live courses and papers as students see them (D-024),
hidden (withdrawn) papers, students and those seen in the last 7 days, open question reports, attempts handed in
per Dhaka day for 14 days by mode, and the importer's runs (`import_run`) with the next daily sync. The papers come
from the real importer and its recorded pages; Campus365 /auth/me is mocked with respx."""

import uuid
from collections.abc import AsyncIterator, Iterator
from datetime import UTC, datetime, time, timedelta
from decimal import Decimal
from typing import Any

import httpx
import pytest
import respx
from fastapi import FastAPI
from sqlalchemy import delete, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import get_session
from app.importer.catalog import Catalog
from app.importer.models import ImportRun
from app.main import create_app
from app.modules.admin.overview import OverviewService, get_overview_service
from app.modules.attempts.models import Attempt
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.learners.models import Learner
from app.modules.reports.models import QuestionReport
from tests.importer.test_import_cli import CATALOG_FILE, run

C365 = "https://c365.test"
ME = "/api/v1/auth/me"
ADMIN = {"uid": "00000000-0000-4000-8000-0000000000a1", "username": "test_admin"}
STUDENT = {"uid": "00000000-0000-4000-8000-000000000001", "username": "test_student"}
TOKENS = {"admin-token": ADMIN, "student-token": STUDENT}
AS_ADMIN = {"Authorization": "Bearer admin-token"}
NOW = datetime(2026, 12, 25, 12, 0, tzinfo=UTC)  # 18:00 in Dhaka
BN, EN = "DU_B_2025-26", "DU_A_2025-26_EN"


def _me(request: httpx.Request) -> httpx.Response:
    user = TOKENS.get(request.headers.get("authorization", "").removeprefix("Bearer "))
    return httpx.Response(200, json=user) if user else httpx.Response(401, json={"message": "Unauthenticated"})


@pytest.fixture
def clock() -> list[datetime]:
    return [NOW]


@pytest.fixture
def app(db_session: AsyncSession, clock: list[datetime]) -> FastAPI:
    settings = Settings(_env_file=None, app_env="ci", c365_api_base=C365, admin_uids=ADMIN["uid"])
    application = create_app(settings)

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    def service() -> OverviewService:
        return OverviewService(
            db_session, sync_at=settings.catalog_sync_at, staff=settings.admin_uid_set, clock=lambda: clock[0]
        )

    application.dependency_overrides[get_session] = same_session
    application.dependency_overrides[get_overview_service] = service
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
    """Two papers in two courses, imported by the real importer. Its own run row is removed, so each test writes
    the runs it needs. Returns each paper's release id."""
    result = await run(db_session, Catalog.load(CATALOG_FILE))
    assert all(s.ok for s in result.sets), result.sets
    await db_session.execute(delete(ImportRun))
    rows = (await db_session.execute(select(QuestionSetRelease.note_code, QuestionSetRelease.id))).all()
    return {code: release_id for code, release_id in rows}


async def get(http: httpx.AsyncClient) -> dict[str, Any]:
    response = await http.get("/api/v1/admin/overview", headers=AS_ADMIN)
    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"
    data: dict[str, Any] = response.json()
    return data


def attempt(release_id: uuid.UUID, note_code: str, uid: str, mode: str, at: datetime) -> Attempt:
    scored = mode in ("mock", "ranked")
    return Attempt(
        attempt_id=uuid.uuid4(),
        uid=uid,
        note_code=note_code,
        release_id=release_id,
        mode=mode,
        started_at=at - timedelta(minutes=30),
        submitted_at=at,
        time_taken_seconds=1800,
        mark=Decimal("10.00") if scored else None,
        percent=Decimal("50.0") if scored else None,
        scored_total=20,
        counts={"right": 10, "wrong": 0, "blank": 10, "bonus": 0, "held": 0},
        by_subject={},
        payload_hash="h",
    )


def report(ok: int = 0, **failed: int) -> dict[str, Any]:
    """An `import_run.report` as the importer writes it: `ok` imported sets, then failed ones by `error_kind`."""
    sets: list[dict[str, Any]] = [{"note_code": f"OK_{i}", "outcome": "imported", "error": None} for i in range(ok)]
    for kind, n in failed.items():
        sets += [{"note_code": f"{kind}_{i}", "outcome": "failed", "error": "ERROR  x", "error_kind": kind}
                 for i in range(n)]  # fmt: skip
    return {"aborted": None, "sets": sets, "withdrawn": [], "withdrawal_refused": None}


def empty_days(last: str = "2026-12-25") -> list[dict[str, Any]]:
    end = datetime.fromisoformat(last).date()
    return [
        {"date": (end - timedelta(days=13 - i)).isoformat(), "mock": 0, "practice": 0, "drill": 0, "ranked": 0}
        for i in range(14)
    ]


# --- what the overview counts --------------------------------------------------------------------------------------


async def test_an_empty_database_gives_zeros_and_no_runs(http: httpx.AsyncClient) -> None:
    data = await get(http)
    assert data == {
        "generated_at": "2026-12-25T12:00:00Z",
        "courses": {"live": 0},
        "papers": {"live": 0, "hidden": 0},
        "students": {"total": 0, "active_7d": 0},
        "reports": {"open": 0},
        "account_deletions": {"open": 0, "oldest_at": None},
        "attempts": {"timezone": "Asia/Dhaka", "days": empty_days()},
        "imports": {
            "last_run": None,
            "last_full_run": None,
            "next_sync_at": "2026-12-25T21:00:00Z",
            "sync_overdue": True,  # no daily sync has ever finished
        },
    }


async def test_every_figure_is_counted_from_stored_rows(
    http: httpx.AsyncClient, db_session: AsyncSession, imported: dict[str, uuid.UUID]
) -> None:
    db_session.add_all(
        [
            Learner(uid=STUDENT["uid"], username="a", first_seen_at=NOW - timedelta(days=30), last_seen_at=NOW),
            Learner(uid="uid-in", username="b", first_seen_at=NOW, last_seen_at=NOW - timedelta(days=7, minutes=-1)),
            Learner(uid="uid-out", username="c", first_seen_at=NOW, last_seen_at=NOW - timedelta(days=7, minutes=1)),
        ]
    )
    await db_session.flush()
    bn, en, uid = imported[BN], imported[EN], STUDENT["uid"]
    db_session.add_all(
        [
            attempt(bn, BN, uid, "mock", NOW),  # 25 Dec in Dhaka
            attempt(bn, BN, uid, "practice", datetime(2026, 12, 24, 18, 30, tzinfo=UTC)),  # 25 Dec, 00:30 Dhaka
            attempt(en, EN, uid, "drill", datetime(2026, 12, 24, 17, 30, tzinfo=UTC)),  # 24 Dec, 23:30 Dhaka
            attempt(en, EN, uid, "mock", datetime(2026, 12, 12, 0, 0, tzinfo=UTC)),  # 12 Dec: the first day shown
            attempt(en, EN, uid, "mock", datetime(2026, 12, 11, 17, 59, tzinfo=UTC)),  # 11 Dec, 23:59 Dhaka: too old
        ]
    )
    questions = list((await db_session.scalars(select(Question).where(Question.release_id == bn))).all())
    for i, (q, status) in enumerate(zip(questions, ("open", "open", "done"), strict=False)):
        done = status == "done"
        db_session.add(
            QuestionReport(
                uid=uid, note_code=BN, release_id=bn, question_id=q.id, reason="typo", status=status,
                created_at=NOW - timedelta(hours=i), updated_at=NOW - timedelta(hours=i),
                done_by=ADMIN["uid"] if done else None, done_at=NOW if done else None,
            )
        )  # fmt: skip
    db_session.add_all(
        [
            ImportRun(mode="all", started_at=NOW - timedelta(days=1, hours=3), finished_at=NOW - timedelta(days=1),
                      sets_ok=50, sets_failed=72, report={"aborted": None}),
            ImportRun(mode="all", started_at=NOW - timedelta(hours=3), finished_at=NOW - timedelta(hours=2),
                      sets_ok=2, sets_failed=3, report=report(ok=2, content=2, fetch=1)),
            ImportRun(mode="demo", started_at=NOW - timedelta(hours=1), finished_at=NOW - timedelta(minutes=50),
                      sets_ok=4, sets_failed=0, report=report(ok=4)),
        ]
    )  # fmt: skip
    await db_session.flush()

    data = await get(http)
    days = empty_days()
    days[0]["mock"] = 1  # 12 Dec
    days[12]["drill"] = 1  # 24 Dec
    days[13].update(mock=1, practice=1)  # 25 Dec
    assert data == {
        "generated_at": "2026-12-25T12:00:00Z",
        "courses": {"live": 2},
        "papers": {"live": 2, "hidden": 0},
        "students": {"total": 3, "active_7d": 2},
        "reports": {"open": 2},
        "account_deletions": {"open": 0, "oldest_at": None},
        "attempts": {"timezone": "Asia/Dhaka", "days": days},
        "imports": {
            "last_run": {
                "mode": "demo", "started_at": "2026-12-25T11:00:00Z", "finished_at": "2026-12-25T11:10:00Z",
                "sets_ok": 4, "sets_failed": 0, "sets_refused": 0, "sets_errored": 0, "aborted": None,
                "withdrawal_refused": False,
            },
            "last_full_run": {
                "mode": "all", "started_at": "2026-12-25T09:00:00Z", "finished_at": "2026-12-25T10:00:00Z",
                "sets_ok": 2, "sets_failed": 3, "sets_refused": 2, "sets_errored": 1, "aborted": None,
                "withdrawal_refused": False,
            },
            "next_sync_at": "2026-12-25T21:00:00Z",
            "sync_overdue": False,  # the last full run finished after the 21:00 sync of 24 Dec
        },
    }  # fmt: skip


async def test_a_withdrawn_paper_is_hidden_and_its_course_no_longer_live(
    http: httpx.AsyncClient, db_session: AsyncSession, imported: dict[str, uuid.UUID]
) -> None:
    await db_session.execute(update(QuestionSet).where(QuestionSet.note_code == EN).values(status="WITHDRAWN"))
    data = await get(http)
    assert data["papers"] == {"live": 1, "hidden": 1}
    assert data["courses"] == {"live": 1}


async def test_a_run_still_going_is_the_last_run_but_not_the_last_full_one(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    db_session.add_all(
        [
            ImportRun(mode="all", started_at=NOW - timedelta(days=1), finished_at=NOW - timedelta(hours=23),
                      sets_ok=56, sets_failed=70, report={"aborted": "OperationalError"}),
            ImportRun(mode="all", started_at=NOW - timedelta(minutes=5), finished_at=None),
        ]
    )  # fmt: skip
    await db_session.flush()
    imports = (await get(http))["imports"]
    assert imports["last_run"] == {
        "mode": "all", "started_at": "2026-12-25T11:55:00Z", "finished_at": None,
        "sets_ok": 0, "sets_failed": 0, "sets_refused": None, "sets_errored": None, "aborted": None,
        "withdrawal_refused": False,
    }  # fmt: skip
    full = imports["last_full_run"]
    assert full["finished_at"] == "2026-12-24T13:00:00Z"
    assert full["aborted"] == "OperationalError"
    assert (full["sets_refused"], full["sets_errored"]) == (None, None)  # no per-set reasons recorded: not split
    # It finished before the 21:00 sync of 24 Dec, but the run going now started after it: not late yet.
    assert imports["sync_overdue"] is False


async def test_a_run_going_for_hours_is_stuck_and_the_sync_late(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    db_session.add(ImportRun(mode="all", started_at=NOW - timedelta(hours=6), finished_at=None))
    await db_session.flush()
    assert (await get(http))["imports"]["sync_overdue"] is True


async def test_the_first_sync_after_a_deploy_is_not_late_while_it_runs(
    http: httpx.AsyncClient, db_session: AsyncSession
) -> None:
    db_session.add(ImportRun(mode="all", started_at=NOW - timedelta(minutes=20), finished_at=None))
    await db_session.flush()
    imports = (await get(http))["imports"]
    assert imports["last_full_run"] is None
    assert imports["sync_overdue"] is False


async def test_after_todays_sync_the_next_one_is_tomorrow(http: httpx.AsyncClient, clock: list[datetime]) -> None:
    clock[0] = datetime.combine(NOW.date(), time(21, 0), tzinfo=UTC)
    data = await get(http)
    assert data["imports"]["next_sync_at"] == "2026-12-26T21:00:00Z"
    assert data["attempts"]["days"][-1]["date"] == "2026-12-26"  # 03:00 on 26 Dec in Dhaka


async def test_a_run_written_by_the_real_importer_is_split(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    """The importer's own report (not a hand-written one): a page the checks refuse counts as refused."""
    result = await run(db_session, Catalog.load(CATALOG_FILE), pages={BN: "<html><body>not an exam</body></html>"})
    assert [(s.note_code, s.ok) for s in result.sets] == [(EN, True), (BN, False)]
    last = (await get(http))["imports"]["last_run"]
    assert (last["mode"], last["sets_ok"], last["sets_failed"]) == ("demo", 1, 1)
    assert (last["sets_refused"], last["sets_errored"]) == (1, 0)


async def test_a_refused_withdrawal_is_shown(http: httpx.AsyncClient, db_session: AsyncSession) -> None:
    body = report(ok=3) | {"withdrawal_refused": "ERROR  import --all would hide 40 of 56 stored sets"}
    db_session.add(ImportRun(mode="all", started_at=NOW - timedelta(hours=3), finished_at=NOW - timedelta(hours=2),
                             sets_ok=3, sets_failed=0, report=body))  # fmt: skip
    await db_session.flush()
    full = (await get(http))["imports"]["last_full_run"]
    assert full["withdrawal_refused"] is True


async def test_the_sync_is_overdue_only_after_its_grace_period(
    http: httpx.AsyncClient, db_session: AsyncSession, clock: list[datetime]
) -> None:
    db_session.add(ImportRun(mode="all", started_at=datetime(2026, 12, 24, 21, 0, tzinfo=UTC),
                             finished_at=datetime(2026, 12, 24, 21, 40, tzinfo=UTC), sets_ok=1, sets_failed=0,
                             report=report(ok=1)))  # fmt: skip
    await db_session.flush()
    clock[0] = datetime(2026, 12, 25, 23, 59, tzinfo=UTC)  # 25 Dec's sync is under 3 hours late: not yet
    assert (await get(http))["imports"]["sync_overdue"] is False
    clock[0] = datetime(2026, 12, 26, 0, 1, tzinfo=UTC)  # more than 3 hours after 25 Dec, 21:00, and no run since
    assert (await get(http))["imports"]["sync_overdue"] is True


async def test_the_real_service_reads_the_sync_time_and_leaves_staff_out(db_session: AsyncSession) -> None:
    """Without the test's service override: CATALOG_SYNC_AT and the admin lists reach the service from app.state."""
    settings = Settings(_env_file=None, app_env="ci", c365_api_base=C365, admin_uids=ADMIN["uid"],
                        guide_admin_uids="uid-guide-editor", catalog_sync_at=time(5, 30))  # fmt: skip
    application = create_app(settings)

    async def same_session() -> AsyncIterator[AsyncSession]:
        yield db_session

    application.dependency_overrides[get_session] = same_session
    db_session.add_all([Learner(uid="uid-guide-editor"), Learner(uid="uid-student")])
    await db_session.flush()
    with respx.mock(base_url=C365, assert_all_called=False) as router:
        router.get(ME).mock(side_effect=_me)
        transport = httpx.ASGITransport(app=application)
        async with httpx.AsyncClient(transport=transport, base_url="http://course.test") as client:
            response = await client.get("/api/v1/admin/overview", headers=AS_ADMIN)
    await application.state.c365_client.aclose()
    assert response.status_code == 200, response.text
    data = response.json()
    assert data["imports"]["next_sync_at"].endswith("T05:30:00Z")
    # The admin's own request made them a learner row, and the guide editor is one too: neither is a student.
    assert data["students"]["total"] == 1
    assert await db_session.get(Learner, ADMIN["uid"]) is not None


# --- who may read it ---------------------------------------------------------------------------------------------


async def test_a_student_is_refused_with_their_uid(http: httpx.AsyncClient) -> None:
    response = await http.get("/api/v1/admin/overview", headers={"Authorization": "Bearer student-token"})
    assert response.status_code == 403
    assert response.json()["error"]["code"] == "not_admin"
    assert response.json()["error"]["details"] == {"uid": STUDENT["uid"]}


async def test_no_token_is_401(http: httpx.AsyncClient) -> None:
    assert (await http.get("/api/v1/admin/overview")).status_code == 401
    bad = await http.get("/api/v1/admin/overview", headers={"Authorization": "Bearer nobody"})
    assert bad.status_code == 401


async def test_campus365_down_is_503(http: httpx.AsyncClient, c365: respx.MockRouter) -> None:
    c365.get(ME).mock(side_effect=httpx.ConnectTimeout("down"))
    response = await http.get("/api/v1/admin/overview", headers=AS_ADMIN)
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "identity_unavailable"
