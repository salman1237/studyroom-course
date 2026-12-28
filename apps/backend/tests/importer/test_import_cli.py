"""F015: `import --demo` stores demo sets in the DB (idempotent; a new release adds a release row), `--write-bundles`
writes content/bundles/, `--dry-run` writes nothing, and every run stores an import_run report. No network: pages and
the catalogue come from content/fixtures/publications/. DB tests use the per-test rolled-back `db_session`."""

import importlib.util
import io
import json
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path
from types import ModuleType
from typing import Any
from urllib.parse import unquote

import httpx
import pytest
from alembic.script import ScriptDirectory
from sqlalchemy import URL, event, func, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

import app.importer.__main__ as cli
import app.importer.run as run_module
from app.importer import store
from app.importer.bundle import BuiltBundle, Bundle
from app.importer.catalog import Catalog
from app.importer.demo import DemoSets, DemoSetsError
from app.importer.fetch import Fetcher, FetchError
from app.importer.models import ImportRun
from app.importer.paths import content_dir
from app.importer.plan import plan_demo
from app.importer.run import RunResult, SetError, SetResult, build_demo_set, run_import, write_bundle_file
from app.importer.subjects import SubjectMap
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course, University
from tests.db_utils import alembic_config, engine_for, ensure_database

ROOT = content_dir().parent
PUBLICATIONS = ROOT / "content" / "fixtures" / "publications"
CATALOG_FILE = PUBLICATIONS / "dashboard_data.sample.json"
PAGES = {"DU_B_2025-26": "DU_B_2025-26.offline.html", "DU_A_2025-26_EN": "DU_A_2025-26_EN.offline.html"}
DEMO = {
    "$note": "test demo sets",
    "courses": [
        {"id": "DU-A-en", "university_code": "DU", "unit_code": "A", "language": "en",
         "title": {"en": "DU Unit-A, English version", "bn": "ঢাবি ক ইউনিট, ইংরেজি ভার্সন"}},
        {"id": "DU-B-bn", "university_code": "DU", "unit_code": "B", "language": "bn",
         "title": {"en": "DU Unit-B", "bn": "ঢাবি খ ইউনিট"}},
    ],
    "sets": [
        {"note_code": "DU_A_2025-26_EN", "course_id": "DU-A-en", "twin_note_code": "DU_A_2025-26"},
        {"note_code": "DU_B_2025-26", "course_id": "DU-B-bn", "twin_note_code": None},
    ],
}  # fmt: skip


class FixtureFetcher(Fetcher):
    """Serves the recorded pages by their catalogue path; `pages` overrides a page's HTML (e.g. a new release)."""

    def __init__(self, catalog: Catalog, pages: dict[str, str] | None = None) -> None:
        super().__init__("https://publications.invalid", delay_seconds=0)
        self.by_path: dict[str, str] = {}
        for code, file in PAGES.items():
            url = catalog.get(code).offline_html_url
            assert url is not None
            self.by_path["/" + url] = (pages or {}).get(code) or (PUBLICATIONS / file).read_text(encoding="utf-8")
        self.requested: list[str] = []

    def get_text(self, path: str) -> str:
        self.requested.append(unquote(path))
        try:
            return self.by_path[unquote(path)]
        except KeyError:
            raise FetchError(f"ERROR  GET {path} failed: HTTP 404\nWHY    test\nFIX    test") from None

    def get(self, path: str) -> httpx.Response:
        raise AssertionError("tests read the catalogue from a file")


def page(code: str, old: str, new: str) -> str:
    text = (PUBLICATIONS / PAGES[code]).read_text(encoding="utf-8")
    assert text.count(old) == 1
    return text.replace(old, new)


def load_check_bundles() -> ModuleType:
    spec = importlib.util.spec_from_file_location("check_bundles", ROOT / "scripts" / "check_bundles.py")
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@pytest.fixture
def catalog() -> Catalog:
    return Catalog.load(CATALOG_FILE)


@pytest.fixture
def demo_file(tmp_path: Path) -> Path:
    path = tmp_path / "demo_sets.json"
    path.write_text(json.dumps(DEMO, ensure_ascii=False), encoding="utf-8")
    return path


async def run(
    session: AsyncSession | None,
    catalog: Catalog,
    *,
    demo: dict[str, Any] | None = None,
    pages: dict[str, str] | None = None,
    bundles: Path | None = None,
) -> RunResult:
    sets = DemoSets.model_validate(demo or DEMO)
    if session is not None and session.in_transaction():
        await session.commit()  # a test read between runs; the CLI always starts with a fresh session
    return await run_import(
        fetcher=FixtureFetcher(catalog, pages),
        catalog=catalog,
        subjects=SubjectMap.load(),
        sets=plan_demo(sets, []),
        mode="demo",
        session=session,
        bundles_dir=bundles,
    )


async def count(session: AsyncSession, model: Any, *where: Any) -> int:
    return int(await session.scalar(select(func.count()).select_from(model).where(*where)) or 0)


# --- import into the DB --------------------------------------------------------------------------------------------


async def test_import_stores_every_demo_set_with_its_questions(db_session: AsyncSession, catalog: Catalog) -> None:
    result = await run(db_session, catalog)

    assert [(s.note_code, s.outcome, s.error) for s in result.sets] == [
        ("DU_A_2025-26_EN", "imported", None),
        ("DU_B_2025-26", "imported", None),
    ]
    assert await count(db_session, University) == 1
    assert {c.id: (c.language, c.is_demo) for c in await db_session.scalars(select(Course))} == {
        "DU-A-en": ("en", True),
        "DU-B-bn": ("bn", True),
    }
    sets = {s.note_code: s for s in await db_session.scalars(select(QuestionSet))}
    assert sets["DU_A_2025-26_EN"].current_release == "v2-2026-12-13"
    assert sets["DU_A_2025-26_EN"].twin_note_code == "DU_A_2025-26"
    assert sets["DU_B_2025-26"].current_release == "v1-2026-12-14"
    assert sets["DU_B_2025-26"].twin_note_code is None

    release = await db_session.scalar(select(QuestionSetRelease).where(QuestionSetRelease.note_code == "DU_B_2025-26"))
    assert release is not None
    assert (release.duration_min, str(release.negative_marking), release.total_questions) == (45, "0.25", 60)
    assert release.bundle["note_code"] == "DU_B_2025-26"
    assert release.bundle["source_hash"] == release.source_hash
    assert await count(db_session, Question, Question.release_id == release.id) == 60


async def test_answers_and_held_flags_are_copied_from_the_bundle_exactly(
    db_session: AsyncSession, catalog: Catalog
) -> None:
    await run(db_session, catalog)
    for release in await db_session.scalars(select(QuestionSetRelease)):
        rows = {q.id: q for q in await db_session.scalars(select(Question).where(Question.release_id == release.id))}
        bundled = release.bundle["questions"]
        assert len(rows) == len(bundled)
        for q in bundled:
            row = rows[q["id"]]
            assert (row.num, row.subject_id, row.answer, row.held, row.bonus) == (
                q["num"],
                q["subject"],
                q["answer"],
                q["held"],
                q["bonus_reason"] is not None,
            )
    held = await db_session.scalars(select(Question).where(Question.held))
    assert sorted(q.answer is None for q in held) == [True] * 6  # 2 held in DU_B + 4 in DU_A_EN, all without a key


@contextmanager
def rows_written(session: AsyncSession) -> Iterator[list[str]]:
    """Every INSERT/UPDATE/DELETE that changed a row, except the run's own import_run audit row.

    Counting statements (not timestamps) matters: inside the test's one outer transaction `now()` never moves, so a
    rewritten row would keep its `updated_at` (F015 review)."""
    written: list[str] = []
    engine = session.bind.sync_engine  # type: ignore[union-attr]

    def listen(_conn: Any, cursor: Any, statement: str, *_: Any) -> None:
        verb = statement.lstrip().split(" ", 1)[0].upper()
        if verb in {"INSERT", "UPDATE", "DELETE"} and "import_run" not in statement and cursor.rowcount:
            written.append(statement.split("\n", 1)[0])

    event.listen(engine, "after_cursor_execute", listen)
    try:
        yield written
    finally:
        event.remove(engine, "after_cursor_execute", listen)


async def test_a_second_run_changes_nothing(db_session: AsyncSession, catalog: Catalog) -> None:
    await run(db_session, catalog)
    db_session.expire_all()

    with rows_written(db_session) as written:
        again = await run(db_session, catalog)

    assert [s.outcome for s in again.sets] == ["unchanged", "unchanged"]
    # DU_A_2025-26_EN and DU_B_2025-26 spell the Bangla university name with different code points (U+09DF vs
    # U+09AF U+09BC): compared in NFC, it is the same name and nothing is rewritten.
    assert written == []
    assert await count(db_session, Question) == 150
    assert await count(db_session, ImportRun) == 2  # every run is audited


async def test_a_new_release_adds_a_release_and_keeps_the_old_one(db_session: AsyncSession, catalog: Catalog) -> None:
    await run(db_session, catalog)
    newer = page("DU_B_2025-26", '"release_version": "v1 (14 Dec 2026)"', '"release_version": "v2 (20 Dec 2026)"')

    result = await run(db_session, catalog, pages={"DU_B_2025-26": newer})

    assert [s.outcome for s in result.sets] == ["unchanged", "new_release"]
    releases = await db_session.scalars(
        select(QuestionSetRelease.release).where(QuestionSetRelease.note_code == "DU_B_2025-26")
    )
    assert sorted(releases) == ["v1-2026-12-14", "v2-2026-12-20"]
    question_set = await db_session.get(QuestionSet, "DU_B_2025-26", populate_existing=True)
    assert question_set is not None and question_set.current_release == "v2-2026-12-20"
    assert await count(db_session, Question) == 150 + 60  # the old release's questions stay for attempt history


async def test_changed_content_under_the_same_release_is_refused(db_session: AsyncSession, catalog: Catalog) -> None:
    await run(db_session, catalog)
    original = await db_session.scalar(select(QuestionSetRelease).where(QuestionSetRelease.note_code == "DU_B_2025-26"))
    assert original is not None
    original_hash = original.source_hash
    changed = page("DU_B_2025-26", '"duration_min": 45', '"duration_min": 50')

    result = await run(db_session, catalog, pages={"DU_B_2025-26": changed})

    failed = result.sets[1]
    assert failed.outcome == "failed"
    assert failed.error is not None and "already imported with different content" in failed.error
    assert "FIX" in failed.error
    assert failed.error_kind == "content"
    assert result.sets[0].outcome == "unchanged"  # the other set is not blocked
    db_session.expire_all()
    rows = list(
        await db_session.scalars(select(QuestionSetRelease).where(QuestionSetRelease.note_code == "DU_B_2025-26"))
    )
    assert [(r.source_hash, r.duration_min) for r in rows] == [(original_hash, 45)]


async def test_one_failing_set_does_not_block_the_others(db_session: AsyncSession, catalog: Catalog) -> None:
    demo = json.loads(json.dumps(DEMO))
    demo["courses"].append(
        {"id": "DU-A-bn", "university_code": "DU", "unit_code": "A", "language": "bn", "title": {"en": "x", "bn": "y"}}
    )
    demo["sets"].insert(0, {"note_code": "DU_A_2025-26", "course_id": "DU-A-bn", "twin_note_code": None})

    result = await run(db_session, catalog, demo=demo)  # DU_A_2025-26's page is not recorded: HTTP 404

    assert [s.outcome for s in result.sets] == ["failed", "imported", "imported"]
    assert (result.sets_ok, result.sets_failed) == (2, 1)
    assert await db_session.get(QuestionSet, "DU_A_2025-26") is None
    run_row = await db_session.scalar(select(ImportRun))
    assert run_row is not None and (run_row.sets_ok, run_row.sets_failed) == (2, 1)
    assert run_row.finished_at is not None
    assert "HTTP 404" in run_row.report["sets"][0]["error"]


async def test_the_import_run_report_lists_what_a_student_sees_differently(
    db_session: AsyncSession, catalog: Catalog
) -> None:
    await run(db_session, catalog)
    run_row = await db_session.scalar(select(ImportRun))
    assert run_row is not None and run_row.mode == "demo"
    report = run_row.report
    assert (report["dry_run"], report["write_bundles"]) == (False, False)
    by_code = {s["note_code"]: s for s in report["sets"]}
    assert (by_code["DU_B_2025-26"]["questions"], by_code["DU_B_2025-26"]["held"]) == (60, 2)
    en = by_code["DU_A_2025-26_EN"]
    assert (en["questions"], en["held"], en["release"]) == (90, 4, "v2-2026-12-13")
    for issue in en["latex_fallbacks"] + en["html_removed"]:
        assert set(issue) == {"question_id", "field", "detail"}
    assert any(issue["field"] == "svg" or "svg" in issue["detail"] for issue in en["html_removed"])


@pytest.mark.parametrize(
    ("change", "problem"),
    [
        ({"course_id": "DU-B-bn"}, "course DU-B-bn is DU/B/bn but the set is DU/A/en"),
        ({"twin_note_code": "DU_A_1999-00"}, "its twin DU_A_1999-00 is not a valid published set"),
    ],
)
async def test_a_wrong_demo_entry_fails_that_set(
    db_session: AsyncSession, catalog: Catalog, change: dict[str, Any], problem: str
) -> None:
    demo = json.loads(json.dumps(DEMO))
    demo["sets"][0].update(change)
    result = await run(db_session, catalog, demo=demo)
    assert result.sets[0].outcome == "failed"
    assert result.sets[0].error is not None and problem in result.sets[0].error
    assert result.sets[0].error_kind == "content"
    assert await db_session.get(QuestionSet, "DU_A_2025-26_EN") is None


@pytest.mark.parametrize(
    ("answer", "constraint"),
    [
        (None, "answer_null_only_held_or_bonus"),
        ("F", "answer_is_choice_or_null"),
        ("E", "e_only_on_five_options"),  # F105: E only on a five-option question (option_count 4 by default)
    ],
)
async def test_the_db_refuses_an_answer_the_rules_do_not_allow(
    db_session: AsyncSession, catalog: Catalog, answer: str | None, constraint: str
) -> None:
    await run(db_session, catalog)
    release = await db_session.scalar(select(QuestionSetRelease))
    assert release is not None
    db_session.add(Question(release_id=release.id, id="x", num=999, subject_id="physics", answer=answer, held=False))
    with pytest.raises(IntegrityError, match=constraint):
        await db_session.flush()


@pytest.mark.parametrize(
    ("answer", "accepted"),
    [("A", ["A"]), ("A", ["B", "C"]), ("A", ["A", "F"]), ("A", ["A", "A"]), ("A", ["A", "B", "B"]), (None, ["A", "B"])],
)
async def test_the_db_refuses_a_list_of_right_options_without_the_answer_or_of_one(
    db_session: AsyncSession, catalog: Catalog, answer: str | None, accepted: list[str]
) -> None:
    await run(db_session, catalog)
    release = await db_session.scalar(select(QuestionSetRelease))
    assert release is not None
    db_session.add(  # a bonus question, so a null answer passes every other check and only this one can refuse it
        Question(
            release_id=release.id,
            id="x",
            num=999,
            subject_id="physics",
            answer=answer,
            held=False,
            bonus=True,
            accepted=accepted,
        )
    )
    with pytest.raises(IntegrityError, match="accepted_lists_the_answer"):
        await db_session.flush()


async def test_the_db_allows_e_only_on_a_five_option_question(db_session: AsyncSession, catalog: Catalog) -> None:
    # F105: an E key (or E among several) needs option_count 5
    await run(db_session, catalog)
    release = await db_session.scalar(select(QuestionSetRelease))
    assert release is not None
    db_session.add_all([
        Question(release_id=release.id, id="e5", num=997, subject_id="math", answer="E", held=False, option_count=5),
        Question(release_id=release.id, id="de5", num=998, subject_id="math", answer="D", held=False, option_count=5,
                 accepted=["D", "E"]),
    ])  # fmt: skip
    await db_session.flush()
    db_session.add(
        Question(
            release_id=release.id, id="de4", num=999, subject_id="math", answer="D", held=False, accepted=["D", "E"]
        )
    )
    with pytest.raises(IntegrityError, match="e_only_on_five_options"):
        await db_session.flush()


async def test_several_right_options_are_stored_with_the_question(db_session: AsyncSession, catalog: Catalog) -> None:
    # F104: a key "A,B" reaches the question row (the release bundle too), so course-service grades B as right
    from app.modules.attempts.results import graded_questions

    page_text = (PUBLICATIONS / PAGES["DU_B_2025-26"]).read_text(encoding="utf-8")
    raw = page_text[page_text.index("const EXAM = ") + len("const EXAM = ") :]
    exam, end = json.JSONDecoder().raw_decode(raw)
    exam["questions"][6]["answer"] = "A,B"
    several = page_text[: page_text.index("const EXAM = ") + len("const EXAM = ")] + json.dumps(
        exam, ensure_ascii=False
    )
    several += raw[end:]
    result = await run(db_session, catalog, pages={"DU_B_2025-26": several})
    by_code = {item.note_code: item for item in result.sets}
    assert by_code["DU_B_2025-26"].outcome == "imported", by_code["DU_B_2025-26"].error
    q7 = await db_session.scalar(select(Question).where(Question.id == exam["questions"][6]["id"]))
    assert q7 is not None and (q7.answer, q7.accepted) == ("A", ["A", "B"])
    others = list(
        await db_session.scalars(select(Question).where(Question.id != q7.id, Question.release_id == q7.release_id))
    )
    assert others and all(q.accepted is None for q in others)
    (graded,) = [g for g in graded_questions([q7]) if g.id == q7.id]
    assert graded.is_right("B") and not graded.is_right("C")


async def test_a_db_constraint_failure_leaves_nothing_of_that_set(
    db_session: AsyncSession, catalog: Catalog, monkeypatch: pytest.MonkeyPatch
) -> None:
    real = store._questions

    def duplicate_nums(release_id: Any, bundle: Bundle) -> list[Question]:
        rows = real(release_id, bundle)
        if bundle.note_code == "DU_A_2025-26_EN":
            rows[1].num = rows[0].num  # breaks unique (release_id, num) after the set's other rows were written
        return rows

    monkeypatch.setattr(store, "_questions", duplicate_nums)
    result = await run(db_session, catalog)

    assert [s.outcome for s in result.sets] == ["failed", "imported"]
    assert result.sets[0].error is not None and "the DB refused the set" in result.sets[0].error
    assert result.sets[0].error_kind == "store"
    assert await db_session.get(QuestionSet, "DU_A_2025-26_EN") is None
    assert await db_session.get(Course, "DU-A-en") is None  # the whole set's transaction was rolled back
    assert await count(db_session, QuestionSetRelease) == 1


async def test_any_other_db_error_fails_only_that_set(
    db_session: AsyncSession, catalog: Catalog, monkeypatch: pytest.MonkeyPatch
) -> None:
    real = store.store_set

    async def divide_by_zero(session: AsyncSession, **kwargs: Any) -> Any:
        if kwargs["bundle"].note_code == "DU_A_2025-26_EN":
            await session.execute(text("SELECT 1/0"))
        return await real(session, **kwargs)

    monkeypatch.setattr("app.importer.run.store_set", divide_by_zero)
    result = await run(db_session, catalog)

    assert [s.outcome for s in result.sets] == ["failed", "imported"]
    error = result.sets[0].error
    assert error is not None and "a database error while storing the set (DataError)" in error
    run_row = await db_session.scalar(select(ImportRun))
    assert run_row is not None and run_row.finished_at is not None and (run_row.sets_ok, run_row.sets_failed) == (1, 1)


async def test_an_unexpected_error_stops_the_run_but_completes_its_report(
    db_session: AsyncSession, catalog: Catalog, monkeypatch: pytest.MonkeyPatch
) -> None:
    calls = 0
    real = run_module.build_set

    def bug_on_second_set(*args: Any) -> Any:
        nonlocal calls
        calls += 1
        if calls == 2:
            raise TypeError("a bug")
        return real(*args)

    monkeypatch.setattr(run_module, "build_set", bug_on_second_set)
    with pytest.raises(TypeError, match="a bug"):
        await run(db_session, catalog)

    run_row = await db_session.scalar(select(ImportRun))
    assert run_row is not None and run_row.finished_at is not None
    assert run_row.report["aborted"] == "TypeError"
    assert [s["outcome"] for s in run_row.report["sets"]] == ["imported", "failed"]
    assert "the run stopped on an unexpected TypeError (a bug)" in run_row.report["sets"][1]["error"]
    assert run_row.report["sets"][1]["error_kind"] == "bug"
    assert run_row.report["sets"][0]["error_kind"] is None
    assert (run_row.sets_ok, run_row.sets_failed) == (1, 1)


async def test_an_importer_change_for_a_stored_release_is_refused(
    db_session: AsyncSession, catalog: Catalog, monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    out = tmp_path / "bundles"
    await run(db_session, catalog, bundles=out)
    before = {p.name: p.read_bytes() for p in out.iterdir()}
    real = run_module.build_set

    def converter_changed(*args: Any) -> BuiltBundle:
        built = real(*args)
        first = built.bundle.questions[0]
        changed = first.model_copy(update={"stem": first.stem.model_copy(update={"html": first.stem.html + " "})})
        bundle = built.bundle.model_copy(update={"questions": [changed, *built.bundle.questions[1:]]})
        return BuiltBundle(bundle=bundle, report=built.report)  # same source, so the same source_hash

    monkeypatch.setattr(run_module, "build_set", converter_changed)
    result = await run(db_session, catalog, bundles=out)

    assert [s.outcome for s in result.sets] == ["failed", "failed"]
    assert all(s.error and "would now be built differently" in s.error for s in result.sets)
    assert all("(differs in: questions)" in (s.error or "") for s in result.sets)
    assert {p.name: p.read_bytes() for p in out.iterdir()} == before  # the app's copy still equals the DB's


# --- bundle files --------------------------------------------------------------------------------------------------


async def test_write_bundles_writes_each_imported_set(
    db_session: AsyncSession, catalog: Catalog, tmp_path: Path
) -> None:
    out = tmp_path / "bundles"
    result = await run(db_session, catalog, bundles=out)

    assert sorted(p.name for p in out.iterdir()) == [
        "DU_A_2025-26_EN@v2-2026-12-13.json",
        "DU_B_2025-26@v1-2026-12-14.json",
    ]
    assert [s.bundle_file for s in result.sets] == [
        "DU_A_2025-26_EN@v2-2026-12-13.json",
        "DU_B_2025-26@v1-2026-12-14.json",
    ]
    check = load_check_bundles()
    subject_ids = set(SubjectMap.load().ids)
    for path in out.iterdir():
        assert check.check_bundle(path, subject_ids) == []
        stored = await db_session.scalar(
            select(QuestionSetRelease.bundle).where(QuestionSetRelease.note_code == path.name.split("@")[0])
        )
        assert json.loads(path.read_text(encoding="utf-8")) == stored  # the file is exactly what the DB holds


async def test_a_new_release_replaces_the_old_bundle_file(
    db_session: AsyncSession, catalog: Catalog, tmp_path: Path
) -> None:
    out = tmp_path / "bundles"
    await run(db_session, catalog, bundles=out)
    newer = page("DU_B_2025-26", '"release_version": "v1 (14 Dec 2026)"', '"release_version": "v2 (20 Dec 2026)"')
    await run(db_session, catalog, pages={"DU_B_2025-26": newer}, bundles=out)
    assert sorted(p.name for p in out.iterdir()) == [
        "DU_A_2025-26_EN@v2-2026-12-13.json",
        "DU_B_2025-26@v2-2026-12-20.json",
    ]


async def test_a_failed_set_writes_no_bundle(db_session: AsyncSession, catalog: Catalog, tmp_path: Path) -> None:
    out = tmp_path / "bundles"
    await run(db_session, catalog, bundles=out)
    changed = page("DU_B_2025-26", '"duration_min": 45', '"duration_min": 50')
    before = (out / "DU_B_2025-26@v1-2026-12-14.json").read_bytes()
    await run(db_session, catalog, pages={"DU_B_2025-26": changed}, bundles=out)
    assert (out / "DU_B_2025-26@v1-2026-12-14.json").read_bytes() == before


def test_write_bundle_file_replaces_only_that_sets_old_release(tmp_path: Path, catalog: Catalog) -> None:
    (tmp_path / "DU_A_2024-25@v1.json").write_text("{}", encoding="utf-8")
    (tmp_path / "DU_B_2025-26@v0.json").write_text("{}", encoding="utf-8")
    demo = DemoSets.model_validate(DEMO)
    built = build_demo_set(FixtureFetcher(catalog), catalog, demo, demo.sets[1], SubjectMap.load())
    write_bundle_file(tmp_path, built)
    # no temp file is left behind either
    assert sorted(p.name for p in tmp_path.iterdir()) == ["DU_A_2024-25@v1.json", "DU_B_2025-26@v1-2026-12-14.json"]


async def test_an_unwritable_bundle_dir_fails_the_set_but_keeps_the_db(
    db_session: AsyncSession, catalog: Catalog, tmp_path: Path
) -> None:
    not_a_dir = tmp_path / "bundles"
    not_a_dir.write_text("a file, not a directory", encoding="utf-8")

    result = await run(db_session, catalog, bundles=not_a_dir)

    assert [(s.outcome, s.ok) for s in result.sets] == [("imported", False), ("imported", False)]
    error = result.sets[1].error
    assert error is not None and "release v1-2026-12-14 is in the DB but its bundle file was not written" in error
    assert "re-run with --write-bundles" in error
    assert [s.error_kind for s in result.sets] == ["file", "file"]
    run_row = await db_session.scalar(select(ImportRun))
    assert run_row is not None and (run_row.sets_ok, run_row.sets_failed) == (0, 2)
    assert await count(db_session, QuestionSetRelease) == 2


def test_the_twin_must_be_a_published_set(catalog: Catalog) -> None:
    twin = catalog.notes["DU_A_2025-26"]
    catalog.notes["DU_A_2025-26"] = twin.model_copy(update={"status": "UPCOMING"})
    demo = DemoSets.model_validate(DEMO)
    with pytest.raises(SetError, match="its twin DU_A_2025-26 is not a valid published set"):
        build_demo_set(FixtureFetcher(catalog), catalog, demo, demo.sets[0], SubjectMap.load())


# --- the CLI -------------------------------------------------------------------------------------------------------


def cli_run(argv: list[str], catalog: Catalog, **pages: str) -> tuple[int, str, str]:
    stdout, stderr = io.StringIO(), io.StringIO()
    code = cli.main(argv, stdout=stdout, stderr=stderr, fetcher_factory=lambda _base: FixtureFetcher(catalog, pages))
    return code, stdout.getvalue(), stderr.getvalue()


def test_dry_run_checks_every_set_and_writes_nothing(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, catalog: Catalog, demo_file: Path
) -> None:
    def no_db(*_: Any) -> None:
        raise AssertionError("a dry run must not open the database")

    monkeypatch.setattr(cli, "create_engine", no_db)
    monkeypatch.setattr(cli, "bundles_dir", lambda: tmp_path / "bundles")
    argv = ["import", "--demo", "--dry-run", "--demo-file", str(demo_file), "--catalog-file", str(CATALOG_FILE)]

    code, out, err = cli_run(argv, catalog)

    assert (code, err) == (0, "")
    assert "DU_A_2025-26_EN        checked      v2-2026-12-13   90 questions (4 held, 0 bonus)" in out
    assert "2 of 2 set(s) checked (dry run, nothing written); 0 failed" in out
    assert not (tmp_path / "bundles").exists()


def test_dry_run_prints_a_note_when_it_sorted_a_page_into_number_order(catalog: Catalog, demo_file: Path) -> None:
    # F102: the note travels report → SetResult → the printed line (and the stored import report, test_import_log)
    from app.importer.exam_html import EXAM_MARKER

    html = (PUBLICATIONS / PAGES["DU_B_2025-26"]).read_text(encoding="utf-8")
    start = html.index(EXAM_MARKER) + len(EXAM_MARKER)
    exam, end = json.JSONDecoder().raw_decode(html, start)
    exam["questions"].reverse()
    reversed_page = html[:start] + json.dumps(exam, ensure_ascii=False) + html[end:]
    argv = ["import", "DU_B_2025-26", "--dry-run", "--demo-file", str(demo_file), "--catalog-file", str(CATALOG_FILE)]
    code, out, err = cli_run(argv, catalog, **{"DU_B_2025-26": reversed_page})
    assert (code, err) == (0, "")
    assert "    note            questions sorted by number: the page lists them out of order\n" in out


def test_dry_run_reports_a_failing_set_with_exit_code_1(catalog: Catalog, demo_file: Path) -> None:
    broken = page("DU_B_2025-26", '"duration_min": 45', '"duration_min": 0')
    argv = ["import", "DU_B_2025-26", "--dry-run", "--demo-file", str(demo_file), "--catalog-file", str(CATALOG_FILE)]
    code, out, err = cli_run(argv, catalog, **{"DU_B_2025-26": broken})
    assert code == 1
    assert "DU_B_2025-26           FAILED" in out
    assert err.startswith("ERROR  DU_B_2025-26") and "FIX" in err


@pytest.mark.parametrize(
    ("argv", "message"),
    [
        (["import", "--dry-run"], "give one of --demo, --all or note codes"),
        (["import", "--demo", "DU_B_2025-26", "--dry-run"], "give one of --demo, --all or note codes"),
        (["import", "JU_A_2022-23_S1", "--dry-run"], "not a demo set: JU_A_2022-23_S1"),
    ],
)
def test_bad_arguments_exit_2_with_a_fix(argv: list[str], message: str, catalog: Catalog, demo_file: Path) -> None:
    code, _, err = cli_run([*argv, "--demo-file", str(demo_file), "--catalog-file", str(CATALOG_FILE)], catalog)
    assert code == 2
    assert message in err and "FIX" in err


def test_dry_run_and_write_bundles_cannot_be_combined(catalog: Catalog) -> None:
    with pytest.raises(SystemExit) as info:
        cli_run(["import", "--demo", "--dry-run", "--write-bundles"], catalog)
    assert info.value.code == 2


def test_no_database_exits_2_with_a_fix(monkeypatch: pytest.MonkeyPatch, catalog: Catalog, demo_file: Path) -> None:
    monkeypatch.setenv("DATABASE_URL", "postgresql+asyncpg://course:course@127.0.0.1:1/course")
    code, _, err = cli_run(
        ["import", "--demo", "--demo-file", str(demo_file), "--catalog-file", str(CATALOG_FILE)], catalog
    )
    assert code == 2
    assert "cannot reach the database" in err and "--dry-run" in err


# --- demo_sets.json ------------------------------------------------------------------------------------------------


def test_the_real_demo_sets_file_is_valid() -> None:
    demo = DemoSets.load()
    assert [s.note_code for s in demo.sets] == ["DU_A_2025-26", "DU_A_2025-26_EN", "DU_A_2024-25", "DU_B_2025-26"]


@pytest.mark.parametrize(
    ("change", "problem"),
    [
        (lambda d: d["sets"].append(dict(d["sets"][0])), "a note_code appears more than once"),
        (lambda d: d["sets"][0].update(course_id="nope"), "course 'nope' is not in courses"),
        (lambda d: d["sets"][0].update(twin_note_code="DU_A_2025-26_EN"), "names itself as its twin"),
        (lambda d: d["sets"][0].update(extra=1), "extra"),
    ],
)
def test_a_broken_demo_sets_file_fails_the_run(tmp_path: Path, change: Any, problem: str) -> None:
    demo = json.loads(json.dumps(DEMO))
    change(demo)
    path = tmp_path / "demo_sets.json"
    path.write_text(json.dumps(demo), encoding="utf-8")
    with pytest.raises(DemoSetsError, match=problem):
        DemoSets.load(path)


async def test_editing_a_twin_of_an_imported_release_is_refused_by_name(
    db_session: AsyncSession, catalog: Catalog
) -> None:
    await run(db_session, catalog)
    demo = json.loads(json.dumps(DEMO))
    demo["sets"][1]["twin_note_code"] = "DU_A_2024-25"  # a published set, but DU_B's stored release has no twin

    result = await run(db_session, catalog, demo=demo)

    assert [s.outcome for s in result.sets] == ["unchanged", "failed"]
    assert result.sets[1].error is not None and "(differs in: twin_note_code)" in result.sets[1].error
    assert "demo_sets.json" in result.sets[1].error


async def test_the_database_check_refuses_an_unmigrated_schema(migrated_db_url: URL) -> None:
    empty = await ensure_database("course_test_unmigrated")  # never migrated: no alembic_version table
    head = ScriptDirectory.from_config(alembic_config(migrated_db_url)).get_current_head()  # the newest migration
    assert head is not None
    for url, problem in [(empty, f"the database is at no revision, the code needs {head}"), (migrated_db_url, None)]:
        engine = engine_for(url)
        try:
            if problem is None:
                await cli._check_database(engine)
            else:
                with pytest.raises(cli._SchemaBehindError, match=problem):
                    await cli._check_database(engine)
        finally:
            await engine.dispose()


def test_a_set_whose_file_was_not_written_prints_as_failed() -> None:
    item = SetResult(note_code="DU_B_2025-26", outcome="imported", release="v1-2026-12-14", error="ERROR  x")
    assert cli._set_line(item) == (
        "DU_B_2025-26           FAILED       v1-2026-12-14  imported in the DB, file not written"
    )


async def test_a_page_that_cannot_be_fetched_fails_as_fetch(
    db_session: AsyncSession, catalog: Catalog, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Demo path (`_import_set`): a page that won't download is a fetch failure, not a content refusal (F082)."""
    real = run_module.fetch_exam_page

    def missing_bn(fetcher: Fetcher, note: Any) -> str:
        if note.note_code == "DU_B_2025-26":
            raise FetchError("ERROR  GET x failed: HTTP 503\nWHY    test\nFIX    test")
        return real(fetcher, note)

    monkeypatch.setattr(run_module, "fetch_exam_page", missing_bn)
    result = await run(db_session, catalog)
    kinds = {s.note_code: (s.outcome, s.error_kind) for s in result.sets}
    assert kinds == {"DU_A_2025-26_EN": ("imported", None), "DU_B_2025-26": ("failed", "fetch")}


async def test_a_five_option_question_is_stored_as_such_and_e_is_graded(
    db_session: AsyncSession, catalog: Catalog
) -> None:
    # F105: option E on Q7 (key E) reaches the row as option_count 5; the four-option questions stay 4
    from app.modules.attempts.results import graded_questions

    page_text = (PUBLICATIONS / PAGES["DU_B_2025-26"]).read_text(encoding="utf-8")
    start = page_text.index("const EXAM = ") + len("const EXAM = ")
    exam, end = json.JSONDecoder().raw_decode(page_text, start)
    exam["questions"][6]["options"]["E"] = "a fifth option"
    exam["questions"][6]["answer"] = "E"
    five = page_text[:start] + json.dumps(exam, ensure_ascii=False) + page_text[end:]
    result = await run(db_session, catalog, pages={"DU_B_2025-26": five})
    by_code = {item.note_code: item for item in result.sets}
    assert by_code["DU_B_2025-26"].outcome == "imported", by_code["DU_B_2025-26"].error
    q7 = await db_session.scalar(select(Question).where(Question.id == exam["questions"][6]["id"]))
    assert q7 is not None and (q7.answer, q7.option_count) == ("E", 5)
    rest = await db_session.scalars(select(Question).where(Question.release_id == q7.release_id, Question.id != q7.id))
    assert {q.option_count for q in rest} == {4}
    (graded,) = graded_questions([q7])
    assert graded.options == ("A", "B", "C", "D", "E") and graded.is_right("E")


async def test_a_question_not_scored_is_stored_held_with_its_reason(db_session: AsyncSession, catalog: Catalog) -> None:
    # F106: the row is held (never scored, left out of every count) and says why; the bundle keeps the source's flag
    page_text = (PUBLICATIONS / PAGES["DU_B_2025-26"]).read_text(encoding="utf-8")
    start = page_text.index("const EXAM = ") + len("const EXAM = ")
    exam, end = json.JSONDecoder().raw_decode(page_text, start)
    q7 = exam["questions"][6]
    assert q7["held"] is False
    q7["q_html"] += " <small>[চিত্রটি মূল প্রশ্নপত্রে আছে / figure in the original paper]</small>"
    with_note = page_text[:start] + json.dumps(exam, ensure_ascii=False) + page_text[end:]
    result = await run(db_session, catalog, pages={"DU_B_2025-26": with_note})
    by_code = {item.note_code: item for item in result.sets}
    assert by_code["DU_B_2025-26"].outcome == "imported", by_code["DU_B_2025-26"].error
    row = await db_session.scalar(select(Question).where(Question.id == q7["id"]))
    assert row is not None and (row.held, row.not_scored, row.answer) == (True, "figure_missing", q7["answer"])
    release = await db_session.get(QuestionSetRelease, row.release_id)
    assert release is not None
    stored = next(q for q in release.bundle["questions"] if q["id"] == q7["id"])
    assert (stored["held"], stored["not_scored"]) == (False, "figure_missing")


async def test_the_db_refuses_a_not_scored_row_that_is_not_held(db_session: AsyncSession, catalog: Catalog) -> None:
    await run(db_session, catalog)
    release = await db_session.scalar(select(QuestionSetRelease))
    assert release is not None
    db_session.add(
        Question(release_id=release.id, id="x", num=999, subject_id="physics", answer="A", held=False,
                 not_scored="figure_missing")
    )  # fmt: skip
    with pytest.raises(IntegrityError, match="not_scored_is_held"):
        await db_session.flush()
