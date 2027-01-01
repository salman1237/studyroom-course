"""F051: `import --all` imports every published set of the catalogue; each set lands in the course of its own target
(university, unit, language), created when new, and Bangla/English versions of one paper are linked as twins. A daily
`sync` runs the same import on a schedule. No network: pages come from content/fixtures/publications/ (two recorded
pages, re-labelled here as other sets of the sample catalogue), the catalogue from a temp copy of the sample."""

import io
import json
import unicodedata
from datetime import UTC, datetime, time, timedelta
from pathlib import Path
from typing import Any
from urllib.parse import unquote

import httpx
import pytest
from pydantic import ValidationError
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

import app.importer.__main__ as cli
from app.core.config import Settings
from app.importer.catalog import Catalog
from app.importer.demo import DemoSets
from app.importer.fetch import Fetcher, FetchError
from app.importer.file_papers import FilePapers
from app.importer.models import ImportRun
from app.importer.plan import CourseTitles, CourseTitlesError, plan_all
from app.importer.run import RunResult, run_import
from app.importer.schedule import next_run, run_daily
from app.importer.subjects import SubjectMap
from app.modules.content.models import QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course
from app.modules.courses.repo import sets_for_course
from tests.importer.test_import_cli import CATALOG_FILE, PUBLICATIONS

DU_B_PAGE = (PUBLICATIONS / "DU_B_2025-26.offline.html").read_text(encoding="utf-8")
DU_A_EN_PAGE = (PUBLICATIONS / "DU_A_2025-26_EN.offline.html").read_text(encoding="utf-8")


def relabel(page: str, code: str) -> str:
    """The recorded DU_B page (60 questions, Bangla) presented as another set of the catalogue."""
    marker = '"note_code": "DU_B_2025-26"'
    assert page.count(marker) == 1
    return page.replace(marker, f'"note_code": "{code}"')


# The sample catalogue's published sets, each with a page: DU_A_2025-26 (bn) and DU_A_2025-26_EN are one paper in two
# languages; JU_A_2022-23_S1 is a target no demo course covers; DU_A_2024-25 has no page (it fails, the rest import).
PAGES = {
    "DU_A_2025-26": relabel(DU_B_PAGE, "DU_A_2025-26"),
    "DU_A_2025-26_EN": DU_A_EN_PAGE,
    "DU_B_2025-26": DU_B_PAGE,
    "JU_A_2022-23_S1": relabel(DU_B_PAGE, "JU_A_2022-23_S1"),
}
DEMO: dict[str, Any] = {
    "courses": [
        {"id": "DU-B-bn", "university_code": "DU", "unit_code": "B", "language": "bn",
         "title": {"en": "DU Unit-B (Humanities)", "bn": "ঢাবি খ ইউনিট (মানবিক)"}},
    ],
    "sets": [{"note_code": "DU_B_2025-26", "course_id": "DU-B-bn", "twin_note_code": None}],
}  # fmt: skip


def catalog_data(**changes: dict[str, Any]) -> dict[str, Any]:
    """The sample catalogue; the relabelled pages have 60 questions, so their notes say so. `changes` edits notes."""
    data: dict[str, Any] = json.loads(CATALOG_FILE.read_text(encoding="utf-8"))
    edits: dict[str, dict[str, Any]] = {
        "DU_A_2025-26": {"total_questions": 60},
        "JU_A_2022-23_S1": {"total_questions": 60},
    }
    for code, change in changes.items():
        edits.setdefault(code, {}).update(change)
    for note in data["notes"]:
        note.update(edits.get(note["note_code"], {}))
    return data


def make_catalog(**changes: dict[str, Any]) -> Catalog:
    return Catalog.from_data(catalog_data(**changes))


class PageFetcher(Fetcher):
    def __init__(self, catalog: Catalog, pages: dict[str, str] | None = None) -> None:
        super().__init__("https://publications.invalid", delay_seconds=0)
        self.by_path = {
            "/" + str(catalog.notes[code].offline_html_url): html
            for code, html in (pages or PAGES).items()
            if code in catalog.notes
        }
        self.requested: list[str] = []

    def get_text(self, path: str) -> str:
        self.requested.append(unquote(path))
        try:
            return self.by_path[unquote(path)]
        except KeyError:
            raise FetchError(f"ERROR  GET {path} failed: HTTP 404\nWHY    test\nFIX    test") from None

    def get(self, path: str) -> httpx.Response:
        raise AssertionError("tests read the catalogue from a file")


async def run_all(
    session: AsyncSession | None,
    catalog: Catalog,
    *,
    demo: dict[str, Any] | None = None,
    fetcher: PageFetcher | None = None,
) -> RunResult:
    if session is not None and session.in_transaction():
        await session.commit()  # a test read between runs; the CLI always starts with a fresh session
    fetcher = fetcher or PageFetcher(catalog)
    return await run_import(
        fetcher=fetcher,
        catalog=catalog,
        subjects=SubjectMap.load(),
        sets=plan_all(fetcher, catalog, DemoSets.model_validate(demo or DEMO)),
        mode="all",
        session=session,
        bundles_dir=None,
    )


def outcomes(result: RunResult) -> dict[str, str]:
    return {s.note_code: s.outcome for s in result.sets}


async def courses(session: AsyncSession) -> dict[str, tuple[str, str, str, str, str, bool]]:
    rows = await session.scalars(select(Course))
    return {
        c.id: (
            c.university_code,
            c.unit_code,
            c.language,
            c.title_en,
            unicodedata.normalize("NFC", c.title_bn),
            c.is_demo,
        )
        for c in rows
    }


async def set_rows(session: AsyncSession) -> dict[str, tuple[str, str | None]]:
    return {s.note_code: (s.course_id, s.twin_note_code) for s in await session.scalars(select(QuestionSet))}


# --- import every published set ------------------------------------------------------------------------------------


async def test_all_imports_every_published_set_and_a_failing_set_does_not_stop_the_others(
    db_session: AsyncSession,
) -> None:
    catalog = make_catalog()
    fetcher = PageFetcher(catalog)

    result = await run_all(db_session, catalog, fetcher=fetcher)

    assert outcomes(result) == {
        "DU_A_2025-26": "imported",
        "DU_A_2025-26_EN": "imported",
        "DU_A_2024-25": "failed",
        "DU_B_2025-26": "imported",
        "JU_A_2022-23_S1": "imported",
    }
    failed = next(s for s in result.sets if s.note_code == "DU_A_2024-25")
    assert failed.error is not None and "HTTP 404" in failed.error
    assert failed.error_kind == "fetch"
    assert (result.sets_ok, result.sets_failed) == (4, 1)
    # The upcoming set (no page yet) is never fetched.
    assert not any("2026-27" in path for path in fetcher.requested)
    run_row = await db_session.scalar(select(ImportRun))
    assert run_row is not None and (run_row.mode, run_row.sets_ok, run_row.sets_failed) == ("all", 4, 1)


async def test_each_set_lands_in_the_course_of_its_target_and_new_targets_become_courses(
    db_session: AsyncSession,
) -> None:
    await run_all(db_session, make_catalog())

    assert await courses(db_session) == {
        # From demo_sets.json: its title, and it stays a demo course.
        "DU-B-bn": ("DU", "B", "bn", "DU Unit-B (Humanities)", "ঢাবি খ ইউনিট (মানবিক)", True),
        # New targets, derived from the set (Q-24).
        "DU-A-bn": ("DU", "A", "bn", "DU Unit-A, Bangla version", "ঢাকা বিশ্ববিদ্যালয়, A ইউনিট (বাংলা ভার্সন)", False),
        "DU-A-en": ("DU", "A", "en", "DU Unit-A, English version", "ঢাকা বিশ্ববিদ্যালয়, A ইউনিট (ইংরেজি ভার্সন)", False),
        "JU-A-bn": ("JU", "A", "bn", "JU Unit-A, Bangla version", "ঢাকা বিশ্ববিদ্যালয়, A ইউনিট (বাংলা ভার্সন)", False),
    }  # the JU page is the relabelled DU page, so its Bangla university name is Dhaka's
    assert {code: course for code, (course, _twin) in (await set_rows(db_session)).items()} == {
        "DU_A_2025-26": "DU-A-bn",
        "DU_A_2025-26_EN": "DU-A-en",
        "DU_B_2025-26": "DU-B-bn",
        "JU_A_2022-23_S1": "JU-A-bn",
    }


async def test_bangla_and_english_versions_of_one_paper_are_twins(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())

    twins = {code: twin for code, (_course, twin) in (await set_rows(db_session)).items()}
    assert twins == {
        "DU_A_2025-26": "DU_A_2025-26_EN",
        "DU_A_2025-26_EN": "DU_A_2025-26",
        "DU_B_2025-26": None,  # demo_sets.json says null
        "JU_A_2022-23_S1": None,  # no other-language version
    }
    stored = await db_session.scalar(
        select(QuestionSetRelease.bundle["twin_note_code"].astext).where(QuestionSetRelease.note_code == "DU_A_2025-26")
    )
    assert stored == "DU_A_2025-26_EN"


async def test_a_twin_that_fails_to_import_is_still_linked_and_the_api_reports_none(db_session: AsyncSession) -> None:
    # Twins come from the catalogue alone (stable, both ways). The English set fails (a tag the cleaner would lose), so
    # the API hides the link (D-024) until it imports; the Bangla set doesn't depend on where its twin failed.
    broken = DU_A_EN_PAGE.replace('"q_html": "', '"q_html": "<small>s</small>', 1)
    catalog = make_catalog()

    result = await run_all(db_session, catalog, fetcher=PageFetcher(catalog, {**PAGES, "DU_A_2025-26_EN": broken}))

    assert outcomes(result)["DU_A_2025-26_EN"] == "failed"
    assert (await set_rows(db_session))["DU_A_2025-26"] == ("DU-A-bn", "DU_A_2025-26_EN")
    await db_session.commit()
    served = await sets_for_course(db_session, "DU-A-bn")
    assert [(s.note_code, s.twin_note_code) for s in served] == [("DU_A_2025-26", None)]


def test_a_set_whose_page_language_disagrees_with_the_catalogue_fails_alone() -> None:
    catalog = make_catalog(**{"DU_A_2025-26_EN": {"total_questions": 60}})  # still "English-Version"
    pages = {**PAGES, "DU_A_2025-26_EN": relabel(DU_B_PAGE, "DU_A_2025-26_EN")}  # a Bangla page

    planned = {p.note_code: p for p in plan_all(PageFetcher(catalog, pages), catalog, DemoSets.model_validate(DEMO))}

    error = planned["DU_A_2025-26_EN"].error
    assert error is not None and "the catalogue says English-Version but the page's language is bn" in error
    assert planned["DU_A_2025-26"].error is None


def test_two_versions_in_the_same_language_are_not_twins() -> None:
    # Two Bangla papers of the same unit and year (e.g. a second printed set without a set label) are not a pair.
    catalog = make_catalog(**{"DU_A_2025-26_EN": {"total_questions": 60, "edition_version": "Bangla-Version"}})
    pages = {**PAGES, "DU_A_2025-26_EN": relabel(DU_B_PAGE, "DU_A_2025-26_EN")}

    planned = {p.note_code: p for p in plan_all(PageFetcher(catalog, pages), catalog, DemoSets.model_validate(DEMO))}

    assert planned["DU_A_2025-26"].twin_note_code is None
    assert planned["DU_A_2025-26_EN"].twin_note_code is None
    course = planned["DU_A_2025-26_EN"].course
    assert course is not None and course.id == "DU-A-bn"  # page and catalogue say Bangla, whatever the code says


def test_a_paper_with_two_versions_in_one_language_has_no_twins() -> None:
    # Two Bangla sets and one English set of DU Unit-A 2025-26: which Bangla set pairs with the English one is unknown.
    catalog = make_catalog(**{"DU_A_2024-25": {"academic_year": "2025-26", "total_questions": 60}})
    pages = {**PAGES, "DU_A_2024-25": relabel(DU_B_PAGE, "DU_A_2024-25")}

    planned = {p.note_code: p for p in plan_all(PageFetcher(catalog, pages), catalog, DemoSets.model_validate(DEMO))}

    assert [planned[c].twin_note_code for c in ("DU_A_2025-26", "DU_A_2025-26_EN", "DU_A_2024-25")] == [None] * 3


def test_a_demo_set_keeps_the_twin_and_course_of_demo_sets_json() -> None:
    # The file links DU_A_2025-26 to the English set although the catalogue alone would not (that page is Bangla here).
    catalog = make_catalog(**{"DU_A_2025-26_EN": {"total_questions": 60, "edition_version": "Bangla-Version"}})
    pages = {**PAGES, "DU_A_2025-26_EN": relabel(DU_B_PAGE, "DU_A_2025-26_EN")}
    demo = {
        "courses": [
            *DEMO["courses"],
            {"id": "DU-A-bn", "university_code": "DU", "unit_code": "A", "language": "bn",
             "title": {"en": "DU Unit-A (Science)", "bn": "ঢাবি ক ইউনিট (বিজ্ঞান)"}},
        ],
        "sets": [
            *DEMO["sets"],
            {"note_code": "DU_A_2025-26", "course_id": "DU-A-bn", "twin_note_code": "DU_A_2025-26_EN"},
        ],
    }  # fmt: skip

    planned = {p.note_code: p for p in plan_all(PageFetcher(catalog, pages), catalog, DemoSets.model_validate(demo))}

    assert planned["DU_A_2025-26"].twin_note_code == "DU_A_2025-26_EN"
    assert planned["DU_A_2025-26"].keep_stored_twin is False  # a changed demo twin is refused, as with --demo (D-021)
    course = planned["DU_A_2025-26"].course
    assert course is not None and (course.title.en, course.is_demo) == ("DU Unit-A (Science)", True)


async def test_a_set_keeps_its_stored_twin_when_its_other_version_is_published_later(db_session: AsyncSession) -> None:
    before = make_catalog(**{"DU_A_2025-26_EN": {"status": "UPCOMING", "offline_html_url": None}})
    first = await run_all(db_session, before)
    assert outcomes(first)["DU_A_2025-26"] == "imported"
    assert "DU_A_2025-26_EN" not in outcomes(first)

    second = await run_all(db_session, make_catalog())

    # The stored release is immutable (D-021): it keeps "no twin" instead of being refused every day.
    assert outcomes(second)["DU_A_2025-26"] == "unchanged"
    assert outcomes(second)["DU_A_2025-26_EN"] == "imported"
    twins = {code: twin for code, (_course, twin) in (await set_rows(db_session)).items()}
    assert twins["DU_A_2025-26"] is None
    assert twins["DU_A_2025-26_EN"] == "DU_A_2025-26"


async def test_a_new_set_in_a_demo_course_keeps_the_demo_course(db_session: AsyncSession) -> None:
    demo = {
        "courses": [
            *DEMO["courses"],
            {"id": "DU-A-bn", "university_code": "DU", "unit_code": "A", "language": "bn",
             "title": {"en": "DU Unit-A (Science), Bangla version", "bn": "ঢাবি ক ইউনিট (বিজ্ঞান), বাংলা ভার্সন"}},
        ],
        "sets": DEMO["sets"],
    }  # fmt: skip

    await run_all(db_session, make_catalog(), demo=demo)

    assert (await courses(db_session))["DU-A-bn"] == (
        "DU", "A", "bn", "DU Unit-A (Science), Bangla version", "ঢাবি ক ইউনিট (বিজ্ঞান), বাংলা ভার্সন", True,
    )  # fmt: skip


async def test_running_it_again_changes_nothing(db_session: AsyncSession) -> None:
    await run_all(db_session, make_catalog())
    releases = await db_session.scalar(select(func.count()).select_from(QuestionSetRelease))

    again = await run_all(db_session, make_catalog())

    assert set(outcomes(again).values()) == {"unchanged", "failed"}
    assert await db_session.scalar(select(func.count()).select_from(QuestionSetRelease)) == releases


def test_a_set_whose_unit_does_not_match_its_note_code_fails_alone() -> None:
    catalog = make_catalog(**{"JU_A_2022-23_S1": {"unit_code": "Unit_B"}})

    planned = {p.note_code: p for p in plan_all(PageFetcher(catalog), catalog, DemoSets.model_validate(DEMO))}

    assert planned["JU_A_2022-23_S1"].error is not None
    assert "does not match the unit in note code" in planned["JU_A_2022-23_S1"].error
    assert planned["JU_A_2022-23_S1"].error_kind == "content"
    assert planned["DU_A_2025-26"].error is None


def test_new_course_titles_come_from_content_catalog(tmp_path: Path) -> None:
    custom = {"title": {"en": "{university}/{unit} ({language})", "bn": "{university_bn} {unit} {language}"},
              "language": {"bn": {"en": "BN", "bn": "বাং"}, "en": {"en": "EN", "bn": "ইং"}}}  # fmt: skip
    path = tmp_path / "course_titles.json"
    path.write_text(json.dumps(custom, ensure_ascii=False), encoding="utf-8")
    catalog = make_catalog()

    planned = plan_all(PageFetcher(catalog), catalog, DemoSets.model_validate(DEMO), CourseTitles.load(path))

    course = next(p.course for p in planned if p.note_code == "JU_A_2022-23_S1")
    assert course is not None and course.title.en == "JU/A (BN)"


@pytest.mark.parametrize(
    "content",
    [
        "not json",
        json.dumps({"title": {"en": "{university}", "bn": "{oops}"}, "language": {"bn": {"en": "B", "bn": "B"}}}),
        json.dumps({"title": {"en": "x"}, "language": {}}),
    ],
)
def test_a_broken_course_titles_file_fails_with_a_fix(tmp_path: Path, content: str) -> None:
    path = tmp_path / "course_titles.json"
    path.write_text(content, encoding="utf-8")

    with pytest.raises(CourseTitlesError, match="FIX"):
        CourseTitles.load(path)


def test_a_published_entry_the_catalogue_rejects_is_reported_as_failed() -> None:
    catalog = make_catalog(**{"JU_A_2022-23_S1": {"total_questions": "sixty"}})

    planned = {p.note_code: p for p in plan_all(PageFetcher(catalog), catalog, DemoSets.model_validate(DEMO))}

    error = planned["JU_A_2022-23_S1"].error
    assert error is not None and "lists it as PUBLISHED but its entry is invalid" in error
    assert "DU_B_2026-27" not in planned  # an invalid UPCOMING entry is not a published set


def test_a_set_without_a_known_edition_has_no_twin_and_its_course_comes_from_its_page() -> None:
    editions: dict[str, dict[str, Any]] = {
        "DU_A_2025-26_EN": {"edition_version": None},
        "DU_A_2025-26": {"edition_version": "Both"},
    }
    catalog = make_catalog(**editions)

    planned = {p.note_code: p for p in plan_all(PageFetcher(catalog), catalog, DemoSets.model_validate(DEMO))}

    assert [planned[c].twin_note_code for c in ("DU_A_2025-26", "DU_A_2025-26_EN")] == [None, None]
    course = planned["DU_A_2025-26_EN"].course
    assert course is not None and course.id == "DU-A-en"


def test_a_course_id_the_app_cannot_open_fails_that_set() -> None:
    data = catalog_data(**{"JU_A_2022-23_S1": {"university_code": "J U"}})
    data["universities"].append({**next(u for u in data["universities"] if u["university_code"] == "JU"),
                                 "university_code": "J U"})  # fmt: skip
    catalog = Catalog.from_data(data)

    planned = {p.note_code: p for p in plan_all(PageFetcher(catalog), catalog, DemoSets.model_validate(DEMO))}

    error = planned["JU_A_2022-23_S1"].error
    assert error is not None and "course id 'J U-A-bn' has characters the app does not accept" in error
    assert planned["DU_A_2025-26"].error is None


# --- the CLI -------------------------------------------------------------------------------------------------------


@pytest.fixture
def files(tmp_path: Path) -> tuple[Path, Path]:
    catalog_file = tmp_path / "dashboard_data.json"
    catalog_file.write_text(json.dumps(catalog_data(), ensure_ascii=False), encoding="utf-8")
    demo_file = tmp_path / "demo_sets.json"
    demo_file.write_text(json.dumps(DEMO, ensure_ascii=False), encoding="utf-8")
    return catalog_file, demo_file


def cli_run(argv: list[str]) -> tuple[int, str, str]:
    stdout, stderr = io.StringIO(), io.StringIO()
    code = cli.main(argv, stdout=stdout, stderr=stderr, fetcher_factory=lambda _base: PageFetcher(make_catalog()))
    return code, stdout.getvalue(), stderr.getvalue()


def test_cli_all_dry_run_checks_every_published_set(monkeypatch: pytest.MonkeyPatch, files: tuple[Path, Path]) -> None:
    def no_db(*_: Any) -> None:
        raise AssertionError("a dry run must not open the database")

    monkeypatch.setattr(cli, "create_engine", no_db)
    catalog_file, demo_file = files

    code, out, err = cli_run(
        ["import", "--all", "--dry-run", "--catalog-file", str(catalog_file), "--demo-file", str(demo_file)]
    )

    assert code == 1  # DU_A_2024-25 has no page
    assert "DU_A_2024-25           FAILED" in out
    assert "JU_A_2022-23_S1        checked" in out
    assert "course JU-A-bn, twin -" in out  # a human can check placement before a real import
    assert "course DU-A-bn, twin DU_A_2025-26_EN" in out
    assert "RU_B_2023-24           checked" in out  # and the papers of our own file (F115)
    ours = len(FilePapers.load().papers)
    assert f"{4 + ours} of {5 + ours} set(s) checked (dry run, nothing written); 1 failed" in out
    assert "HTTP 404" in err


def test_cli_all_reports_an_invalid_published_entry_and_exits_1(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, files: tuple[Path, Path]
) -> None:
    _catalog_file, demo_file = files
    catalog_file = tmp_path / "invalid.json"
    data = catalog_data(**{"JU_A_2022-23_S1": {"total_questions": "sixty"}, "DU_A_2024-25": {"status": "UPCOMING"}})
    catalog_file.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")

    code, out, _err = cli_run(
        ["import", "--all", "--dry-run", "--catalog-file", str(catalog_file), "--demo-file", str(demo_file)]
    )

    assert code == 1
    assert "JU_A_2022-23_S1        FAILED" in out
    ours = len(FilePapers.load().papers)
    assert f"{3 + ours} of {4 + ours} set(s) checked (dry run, nothing written); 1 failed" in out


def test_cli_all_checks_the_database_before_fetching_any_page(
    monkeypatch: pytest.MonkeyPatch, files: tuple[Path, Path]
) -> None:
    monkeypatch.setenv("DATABASE_URL", "postgresql+asyncpg://course:course@127.0.0.1:1/course")
    fetcher = PageFetcher(make_catalog())
    catalog_file, demo_file = files
    stdout, stderr = io.StringIO(), io.StringIO()

    code = cli.main(
        ["import", "--all", "--catalog-file", str(catalog_file), "--demo-file", str(demo_file)],
        stdout=stdout,
        stderr=stderr,
        fetcher_factory=lambda _base: fetcher,
    )

    assert code == 2
    assert "cannot reach the database" in stderr.getvalue()
    assert fetcher.requested == []


def test_cli_all_refuses_a_catalogue_without_published_sets(tmp_path: Path, files: tuple[Path, Path]) -> None:
    _catalog_file, demo_file = files
    data = catalog_data()
    for note in data["notes"]:
        note["status"] = "UPCOMING"
    catalog_file = tmp_path / "empty.json"
    catalog_file.write_text(json.dumps(data), encoding="utf-8")

    code, _out, err = cli_run(
        ["import", "--all", "--dry-run", "--catalog-file", str(catalog_file), "--demo-file", str(demo_file)]
    )

    assert code == 2
    assert "no PUBLISHED set" in err


@pytest.mark.parametrize(
    ("extra", "message"),
    [
        (["--write-bundles"], "--all does not write content/bundles/"),
        (["--demo"], "give one of --demo, --all or note codes"),
        (["DU_B_2025-26"], "give one of --demo, --all or note codes"),
    ],
)
def test_cli_all_refuses_bundles_and_other_selections(extra: list[str], message: str) -> None:
    code, _out, err = cli_run(["import", "--all", *extra])

    assert code == 2
    assert message in err


# --- the daily sync ------------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("now", "expected"),
    [
        (datetime(2026, 12, 24, 20, 59, 59, tzinfo=UTC), datetime(2026, 12, 24, 21, 0, tzinfo=UTC)),
        (datetime(2026, 12, 24, 21, 0, tzinfo=UTC), datetime(2026, 12, 25, 21, 0, tzinfo=UTC)),
        (datetime(2026, 12, 31, 23, 0, tzinfo=UTC), datetime(2027, 1, 1, 21, 0, tzinfo=UTC)),
    ],
)
def test_next_run_is_the_next_time_of_day_strictly_after_now(now: datetime, expected: datetime) -> None:
    assert next_run(now, time(21, 0)) == expected


class FakeClock:
    def __init__(self, start: datetime) -> None:
        self.now = start
        self.sleeps: list[float] = []

    def __call__(self) -> datetime:
        return self.now

    def sleep(self, seconds: float) -> None:
        self.sleeps.append(seconds)
        self.now += timedelta(seconds=seconds)


def test_run_daily_runs_the_job_once_a_day_and_survives_a_failing_run() -> None:
    clock = FakeClock(datetime(2026, 12, 24, 18, 30, tzinfo=UTC))
    ran: list[datetime] = []

    def job() -> int:
        ran.append(clock.now)
        if len(ran) == 1:
            raise RuntimeError("the catalogue was down")
        return 0

    out, err = io.StringIO(), io.StringIO()
    run_daily(job, at=time(21, 0), now=clock, sleep=clock.sleep, out=out, err=err, runs=2)

    assert ran == [datetime(2026, 12, 24, 21, 0, tzinfo=UTC), datetime(2026, 12, 25, 21, 0, tzinfo=UTC)]
    assert max(clock.sleeps) <= 3600  # wakes at least hourly, so a changed clock or a suspend can't skip a day
    assert "next sync at 2026-12-24T21:00:00+00:00" in out.getvalue()
    assert "RuntimeError" in err.getvalue()
    assert "sync finished with exit code 0" in out.getvalue()


def test_the_sync_time_comes_from_catalog_sync_at(monkeypatch: pytest.MonkeyPatch) -> None:
    assert Settings().catalog_sync_at == time(21, 0)  # 03:00 in Dhaka
    monkeypatch.setenv("CATALOG_SYNC_AT", "22:30")
    assert Settings().catalog_sync_at == time(22, 30)
    monkeypatch.setenv("CATALOG_SYNC_AT", "25:00")
    with pytest.raises(ValidationError):
        Settings()


@pytest.mark.parametrize("value", ["9pm", "+1:00", " 1:00", "1:00", "24:00", "21:00:00"])
def test_cli_sync_refuses_a_bad_time(capsys: pytest.CaptureFixture[str], value: str) -> None:
    with pytest.raises(SystemExit) as info:
        cli_run(["sync", "--at", value])

    assert info.value.code == 2
    assert "HH:MM" in capsys.readouterr().err


def test_cli_sync_runs_import_all_on_the_schedule(monkeypatch: pytest.MonkeyPatch, files: tuple[Path, Path]) -> None:
    calls: list[dict[str, Any]] = []

    def one_run(job: Any, **kwargs: Any) -> None:
        calls.append(kwargs)
        assert job() == 2  # no database in this test: the run reports it and the schedule would go on

    monkeypatch.setattr(cli, "run_daily", one_run)
    monkeypatch.setenv("DATABASE_URL", "postgresql+asyncpg://course:course@127.0.0.1:1/course")
    catalog_file, demo_file = files

    code, out, err = cli_run(
        ["sync", "--at", "02:15", "--catalog-file", str(catalog_file), "--demo-file", str(demo_file)]
    )

    assert code == 0
    assert calls[0]["at"] == time(2, 15)
    assert "daily catalogue sync at 02:15 UTC (import --all)" in out
    assert "cannot reach the database" in err
