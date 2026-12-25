"""F079 (Q-25): after `import --all`, a stored set the catalogue no longer publishes (another status, or gone from it)
is hidden: it takes that status (WITHDRAWN when gone), leaves the course lists, and nothing is deleted. A set published
again is visible again. An invalid catalogue entry withdraws nothing, and a run that would hide most sets is refused
unless `--allow-mass-withdrawal`."""

import io
import json
from pathlib import Path
from typing import Any

import pytest
from sqlalchemy import func, select
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession

import app.importer.__main__ as cli
import app.importer.run as run_module
from app.importer.catalog import Catalog
from app.importer.demo import DemoSets
from app.importer.models import ImportRun
from app.importer.plan import plan_all
from app.importer.run import RunResult, run_import
from app.importer.subjects import SubjectMap
from app.importer.withdraw import MASS_LIMIT, WITHDRAWN, withdraw_sets, withdrawn_status
from app.modules.content.models import QuestionSet, QuestionSetRelease
from app.modules.courses.repo import sets_for_course
from tests.importer.test_import_all import DEMO, PageFetcher, catalog_data, make_catalog, run_all

GONE = "JU_A_2022-23_S1"


def without(*codes: str, **changes: dict[str, Any]) -> Catalog:
    data = catalog_data(**changes)
    data["notes"] = [n for n in data["notes"] if n["note_code"] not in codes]
    return Catalog.from_data(data)


async def statuses(session: AsyncSession) -> dict[str, str]:
    rows = await session.execute(
        select(QuestionSet.note_code, QuestionSet.status).execution_options(populate_existing=True)
    )
    return {code: status for code, status in rows.all()}


async def visible(session: AsyncSession, course_id: str) -> list[str]:
    return [s.note_code for s in await sets_for_course(session, course_id)]


async def run_with(session: AsyncSession, catalog: Catalog, *, allow_mass: bool = False) -> RunResult:
    if session.in_transaction():
        await session.commit()
    fetcher = PageFetcher(make_catalog())  # the pages of every set, whatever this catalogue lists
    return await run_import(
        fetcher=fetcher, catalog=catalog, subjects=SubjectMap.load(),
        sets=plan_all(fetcher, catalog, DemoSets.model_validate(DEMO)), mode="all", session=session,
        bundles_dir=None, allow_mass_withdrawal=allow_mass,
    )  # fmt: skip


async def test_a_set_gone_from_the_catalogue_is_withdrawn_hidden_and_kept(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())
    assert await visible(db_session, "JU-A-bn") == [GONE]
    releases = await db_session.scalar(select(func.count()).select_from(QuestionSetRelease))

    result = await run_with(db_session, without(GONE))

    assert result.withdrawn == [{"note_code": GONE, "status": WITHDRAWN}]
    assert result.withdrawal_refused is None
    assert (await statuses(db_session))[GONE] == WITHDRAWN
    assert await visible(db_session, "JU-A-bn") == []
    # Nothing is deleted: its release (which attempts point at) stays.
    assert await db_session.scalar(select(func.count()).select_from(QuestionSetRelease)) == releases
    # The run's report says what was hidden.
    reports = [r.report for r in await db_session.scalars(select(ImportRun))]
    assert [r["withdrawn"] for r in reports if r].count([{"note_code": GONE, "status": WITHDRAWN}]) == 1


async def test_a_set_whose_status_leaves_published_takes_that_status(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())

    result = await run_with(db_session, make_catalog(**{GONE: {"status": "ARCHIVED"}}))

    assert result.withdrawn == [{"note_code": GONE, "status": "ARCHIVED"}]
    assert await visible(db_session, "JU-A-bn") == []
    others = {code: s for code, s in (await statuses(db_session)).items() if code != GONE}
    assert set(others.values()) == {"PUBLISHED"}


async def test_a_set_published_again_is_visible_again(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())
    await run_with(db_session, without(GONE))

    again = await run_with(db_session, make_catalog())

    assert again.withdrawn == []
    assert (await statuses(db_session))[GONE] == "PUBLISHED"
    assert await visible(db_session, "JU-A-bn") == [GONE]


async def test_an_invalid_catalogue_entry_withdraws_nothing(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())

    result = await run_with(db_session, make_catalog(**{GONE: {"total_questions": "sixty"}}))

    assert result.withdrawn == []
    assert (await statuses(db_session))[GONE] == "PUBLISHED"


async def test_a_set_whose_page_fails_this_run_is_not_withdrawn(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())
    if db_session.in_transaction():
        await db_session.commit()
    catalog = make_catalog()
    fetcher = PageFetcher(catalog)
    fetcher.by_path = {}  # every page fails; the catalogue still publishes them

    result = await run_import(
        fetcher=fetcher, catalog=catalog, subjects=SubjectMap.load(),
        sets=plan_all(fetcher, catalog, DemoSets.model_validate(DEMO)), mode="all", session=db_session,
        bundles_dir=None,
    )  # fmt: skip

    assert result.sets_ok == 0 and result.withdrawn == []
    assert set((await statuses(db_session)).values()) == {"PUBLISHED"}


async def _add_published(session: AsyncSession, count: int) -> list[str]:
    codes = [f"OLD_SET_{n}" for n in range(count)]
    for code in codes:
        session.add(QuestionSet(note_code=code, course_id="JU-A-bn", academic_year="2019-20", status="PUBLISHED"))
    await session.commit()
    return codes


async def test_hiding_most_sets_in_one_run_is_refused(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())  # 4 imported
    extra = await _add_published(db_session, MASS_LIMIT + 2)  # 11 PUBLISHED, 7 not in the catalogue

    result = await run_with(db_session, make_catalog())

    assert result.withdrawn == []
    assert result.withdrawal_refused is not None and "7 of 11 published sets" in result.withdrawal_refused
    assert {(await statuses(db_session))[code] for code in extra} == {"PUBLISHED"}


async def test_allow_mass_withdrawal_hides_them_anyway(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())
    extra = await _add_published(db_session, MASS_LIMIT + 2)

    result = await run_with(db_session, make_catalog(), allow_mass=True)

    assert result.withdrawal_refused is None
    assert sorted(w["note_code"] for w in result.withdrawn) == sorted(extra)


async def test_up_to_the_limit_or_half_is_not_refused(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())
    extra = await _add_published(db_session, MASS_LIMIT)  # 9 PUBLISHED, 5 gone: more than half, but within the limit

    result = await run_with(db_session, make_catalog())

    assert result.withdrawal_refused is None and len(result.withdrawn) == len(extra)


def test_only_a_catalogue_that_no_longer_publishes_the_set_withdraws_it() -> None:
    catalog = make_catalog(**{"DU_A_2024-25": {"status": "UPCOMING"}})
    assert withdrawn_status(catalog, "DU_B_2025-26") is None  # still published
    assert withdrawn_status(catalog, "DU_A_2024-25") == "UPCOMING"
    assert withdrawn_status(catalog, "NOT_LISTED") == WITHDRAWN


def test_cli_allow_mass_withdrawal_needs_all(tmp_path: Path) -> None:
    stdout, stderr = io.StringIO(), io.StringIO()
    code = cli.main(
        ["import", "--demo", "--dry-run", "--allow-mass-withdrawal"],
        stdout=stdout,
        stderr=stderr,
        fetcher_factory=lambda _base: PageFetcher(make_catalog()),
    )
    assert code == 2
    assert "--allow-mass-withdrawal works only with --all" in stderr.getvalue()


def test_cli_prints_the_withdrawn_sets() -> None:
    out, err = io.StringIO(), io.StringIO()
    result = RunResult(mode="all", dry_run=False, write_bundles=False, sets=[])
    result.withdrawn = [{"note_code": GONE, "status": WITHDRAWN}]
    cli._print_run(result, out, err)
    assert f"withdrawn  {GONE}  (catalogue status WITHDRAWN; hidden, attempts kept)" in out.getvalue()
    refused = RunResult(mode="all", dry_run=False, write_bundles=False, sets=[], withdrawal_refused="ERROR  x")
    cli._print_run(refused, out, err)
    assert "ERROR  x" in err.getvalue()


def test_the_report_names_the_withdrawn_sets() -> None:
    result = RunResult(mode="all", dry_run=False, write_bundles=False, sets=[])
    result.withdrawn = [{"note_code": GONE, "status": WITHDRAWN}]
    report = json.loads(json.dumps(result.report()))
    assert report["withdrawn"] == [{"note_code": GONE, "status": WITHDRAWN}]
    assert report["withdrawal_refused"] is None


# --- the guards (review round 1) -----------------------------------------------------------------------------------


def catalogue_with(*extra_published: str) -> Catalog:
    """The sample catalogue plus PUBLISHED copies of DU_B_2025-26 under other note codes."""
    data = catalog_data()
    base = next(n for n in data["notes"] if n["note_code"] == "DU_B_2025-26")
    data["notes"] += [{**base, "note_code": code} for code in extra_published]
    return Catalog.from_data(data)


async def test_more_than_the_limit_but_at_most_half_is_not_refused(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())  # 4 imported
    kept = await _add_published(db_session, 8)  # still published below
    gone = [f"GONE_SET_{n}" for n in range(MASS_LIMIT + 1)]
    for code in gone:
        db_session.add(QuestionSet(note_code=code, course_id="JU-A-bn", academic_year="2019-20", status="PUBLISHED"))
    await db_session.commit()  # 18 PUBLISHED, 6 gone: over the limit, not over half

    withdrawal = await withdraw_sets(db_session, catalogue_with(*kept))

    assert withdrawal.refused is None
    assert sorted(w["note_code"] for w in withdrawal.withdrawn) == sorted(gone)


async def test_an_invalid_entry_without_a_note_code_withdraws_nothing(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())
    data = catalog_data()
    data["notes"] = [n for n in data["notes"] if n["note_code"] != GONE] + [{"status": "PUBLISHED"}]
    catalog = Catalog.from_data(data)
    assert any(key.startswith("notes[") for key in catalog.invalid)

    withdrawal = await withdraw_sets(db_session, catalog)

    assert withdrawal.withdrawn == [] and (await statuses(db_session))[GONE] == "PUBLISHED"


async def test_a_database_error_while_withdrawing_still_completes_the_run(
    db_session: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    await run_all(db_session, make_catalog())

    async def broken(*_: Any, **__: Any) -> Any:
        raise DBAPIError("UPDATE question_set", {}, Exception("boom"))

    monkeypatch.setattr(run_module, "withdraw_sets", broken)
    result = await run_with(db_session, without(GONE))

    assert result.withdrawn == []
    assert result.withdrawal_refused is not None and "withdrawing sets failed" in result.withdrawal_refused
    rows = list(await db_session.scalars(select(ImportRun).execution_options(populate_existing=True)))
    assert all(r.finished_at is not None for r in rows)


def test_cli_a_refused_withdrawal_exits_1(monkeypatch: pytest.MonkeyPatch) -> None:
    async def refused(*_: Any) -> RunResult:
        return RunResult(mode="all", dry_run=False, write_bundles=False, sets=[], withdrawal_refused="ERROR  too many")

    monkeypatch.setattr(cli, "_import", refused)
    stdout, stderr = io.StringIO(), io.StringIO()

    code = cli.main(
        ["import", "--all"], stdout=stdout, stderr=stderr, fetcher_factory=lambda _b: PageFetcher(make_catalog())
    )

    assert code == 1
    assert "ERROR  too many" in stderr.getvalue()


def test_cli_the_daily_sync_never_overrides_the_mass_guard(monkeypatch: pytest.MonkeyPatch) -> None:
    seen: list[bool] = []

    async def capture(args: Any, *_: Any) -> RunResult:
        seen.append(args.allow_mass_withdrawal)
        return RunResult(mode="all", dry_run=False, write_bundles=False, sets=[])

    def one_run(job: Any, **_: Any) -> None:
        assert job() == 0

    monkeypatch.setattr(cli, "_import", capture)
    monkeypatch.setattr(cli, "run_daily", one_run)

    code = cli.main(
        ["sync"], stdout=io.StringIO(), stderr=io.StringIO(), fetcher_factory=lambda _b: PageFetcher(make_catalog())
    )

    assert code == 0 and seen == [False]
