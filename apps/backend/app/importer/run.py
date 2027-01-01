"""`import`: fetch, check, build and store each planned set (docs/Content_Pipeline.md §4, FR-10.5 to FR-10.7).

Which sets, and the course and twin of each, come from plan.py: the demo sets (`--demo`, note codes) or every
published set (`--all`).

Each set is independent: one that fails (fetch, page checks, bundle, DB constraint) is reported with its ERROR/WHY/FIX
and rolled back, and the others still import. A dry run fetches and builds everything and writes nothing (no DB, no
files). Otherwise every run leaves an `import_run` row whose `report` lists, per set, the outcome and what the student
will see differently: maths in simplified form (`latex_ok: false`) and removed HTML.

Bundle files (`--write-bundles`) are written only after the set's DB transaction commits (atomically: a temp file,
then a rename), and an older release's file of the same set is removed, so `content/bundles/` holds exactly the
current release of each imported set. A file that cannot be written fails that set (the DB part is kept; re-running
is idempotent).

A database error while storing a set fails that set. An unexpected error (a bug) stops the run with a traceback;
the `import_run` row is still completed, with `aborted` naming the error type.
"""

import contextlib
import dataclasses
import os
from dataclasses import dataclass, field
from datetime import UTC, datetime
from decimal import Decimal
from functools import cache
from pathlib import Path
from typing import Any

from sqlalchemy.exc import DBAPIError, IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app import domain
from app.domain.grading import GradingRules, load_rules
from app.importer.bundle import BuiltBundle, Bundle, BundleError, BundleReport, build_bundle
from app.importer.catalog import Catalog, CatalogError, CatalogNote
from app.importer.demo import CourseSpec, DemoSet, DemoSets
from app.importer.exam_html import ExamParseError, extract_exam_json, fetch_exam_page, parse_exam_html
from app.importer.fetch import Fetcher, FetchError
from app.importer.models import ImportRun
from app.importer.plan import ErrorKind, PlannedSet
from app.importer.store import StoreError, lock_set, store_set, stored_twin
from app.importer.subjects import SubjectMap, UnknownSubjectError
from app.importer.withdraw import withdraw_sets
from app.modules.corrections.service import regrade_set

SET_ERRORS = (CatalogError, FetchError, ExamParseError, BundleError, UnknownSubjectError, StoreError)


class SetError(ValueError):
    pass


class RegradeError(StoreError):
    """Re-grading the stored attempts failed: the set is rolled back (a storage failure, not a content refusal)."""


@dataclass
class SetResult:
    note_code: str
    outcome: str  # imported | new_release | unchanged | made_current | checked (dry run) | failed
    release: str | None = None
    questions: int = 0
    held: int = 0
    bonus: int = 0
    latex_fallbacks: list[dict[str, str]] = field(default_factory=list)
    html_removed: list[dict[str, str]] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)  # what the importer did to the page as a whole (F102)
    bundle_file: str | None = None
    regraded: int = 0  # attempts re-graded onto this release (F052); others counted below
    regrade_not_comparable: int = 0
    regrade_failed: int = 0
    regrade_reasons: list[str] = field(default_factory=list)
    course_id: str | None = None
    twin_note_code: str | None = None
    error: str | None = None
    # With `error`, why the set wasn't imported (the console splits "refused" from "failed", F082):
    # content (the importer's checks refused the page, or it changes a stored release), fetch (the page couldn't be
    # fetched), store (the database refused it or a re-grade failed), file (the bundle file couldn't be written),
    # bug (the run stopped on it).
    error_kind: ErrorKind | None = None

    @property
    def ok(self) -> bool:
        return self.error is None


@dataclass
class RunResult:
    mode: str
    dry_run: bool
    write_bundles: bool
    sets: list[SetResult]
    aborted: str | None = None  # the error type that stopped the run, if any
    withdrawn: list[dict[str, str]] = field(default_factory=list)  # import --all: sets hidden after this run (F079)
    withdrawal_refused: str | None = None  # import --all: ERROR/WHY/FIX when it would hide too many sets
    planned: int | None = None  # how many sets the run tries (F088: the console shows "12 of 91" as it goes)

    @property
    def sets_ok(self) -> int:
        return sum(s.ok for s in self.sets)

    @property
    def sets_failed(self) -> int:
        return len(self.sets) - self.sets_ok

    def report(self) -> dict[str, Any]:
        return {
            "dry_run": self.dry_run,
            "write_bundles": self.write_bundles,
            "aborted": self.aborted,
            "sets": [dataclasses.asdict(s) for s in self.sets],
            "withdrawn": self.withdrawn,
            "withdrawal_refused": self.withdrawal_refused,
            "planned": self.planned,
        }


def build_demo_set(
    fetcher: Fetcher, catalog: Catalog, demo: DemoSets, demo_set: DemoSet, subjects: SubjectMap
) -> BuiltBundle:
    """Fetch, check and build one demo set. Raises one of SET_ERRORS or SetError."""
    note = catalog.get(demo_set.note_code)
    course = demo.course(demo_set.course_id)
    return build_set(fetch_exam_page(fetcher, note), note, catalog, course, demo_set.twin_note_code, subjects)


def build_set(
    html: str, note: CatalogNote, catalog: Catalog, course: CourseSpec, twin: str | None, subjects: SubjectMap
) -> BuiltBundle:
    """Check and build one set from its page. Raises one of SET_ERRORS or SetError."""
    code = note.note_code
    exam = parse_exam_html(html, note)
    built = build_bundle(exam, extract_exam_json(html), note, subjects, twin_note_code=twin)
    bundle = built.bundle
    expected = (course.university_code, course.unit_code, course.language)
    actual = (note.university_code, bundle.unit.code, bundle.language)
    if expected != actual:
        raise SetError(
            f"ERROR  {code}: course {course.id} is {'/'.join(expected)} but the set is {'/'.join(actual)}\n"
            "WHY    A set must sit in the course of its own university, unit and language.\n"
            "FIX    Correct course_id for this set in content/catalog/demo_sets.json."
        )
    if twin is not None and (twin not in catalog.notes or not catalog.notes[twin].is_published):
        raise SetError(
            f"ERROR  {code}: its twin {twin} is not a valid published set in the catalogue\n"
            "WHY    The app links a set to its other-language version; a link to a missing set would be broken.\n"
            "FIX    Correct twin_note_code in content/catalog/demo_sets.json (or set it to null)."
        )
    marking = Decimal(str(bundle.negative_marking))
    if marking != marking.quantize(Decimal("0.01")):  # question_set_release.negative_marking is numeric(4,2)
        raise SetError(
            f"ERROR  {code}: negative_marking {marking} has more than 2 decimal places\n"
            "WHY    The DB stores it as numeric(4,2) and would round it: a wrong mark for every student.\n"
            "FIX    Check the set on the site; widen the column by a new migration only after confirming the value."
        )
    return built


RULES_FILE = Path(domain.__file__).parent / "rules.json"  # the file course-service grades with (app/main.py)


@cache
def default_rules() -> GradingRules:
    return load_rules(RULES_FILE)


def _report_of(bundle: Bundle) -> BundleReport:
    """What a run says about a paper built before it (F115)."""
    unscored = [q.num for q in bundle.questions if q.not_scored is not None and not q.held]
    notes = ["from our own file, not the question bank's site (F115)"]
    if unscored:
        notes.append(f"{len(unscored)} question(s) not scored: {', '.join(f'Q{n}' for n in unscored)}")
    return BundleReport(questions=len(bundle.questions), held=sum(q.held for q in bundle.questions), notes=notes)


def _issues(items: list[Any]) -> list[dict[str, str]]:
    return [{"question_id": i.question_id, "field": i.field, "detail": i.detail} for i in items]


def write_bundle_file(bundles_dir: Path, built: BuiltBundle) -> Path:
    """Write the bundle atomically and remove other releases' files of the same set."""
    bundles_dir.mkdir(parents=True, exist_ok=True)
    path = bundles_dir / built.bundle.file_name
    temp = path.with_name(f".{path.name}.tmp")
    try:
        temp.write_text(built.bundle.to_json(), encoding="utf-8")
        os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)
    for old in bundles_dir.glob(f"{built.bundle.note_code}@*.json"):
        if old != path:
            old.unlink()
    return path


def _db_error(code: str, exc: DBAPIError) -> str:
    if isinstance(exc, IntegrityError):
        return (
            f"ERROR  {code}: the DB refused the set ({type(exc.orig).__name__})\n"
            "WHY    A DB constraint (e.g. answer A-E, E only with five options, null only on held/bonus) caught what "
            "the checks missed.\n"
            "FIX    Nothing was written for this set. Find the failing row with --dry-run and fix the importer."
        )
    return (
        f"ERROR  {code}: a database error while storing the set ({type(exc.orig).__name__})\n"
        "WHY    The set's transaction was rolled back, so nothing was written for it.\n"
        "FIX    Check the database (its log, disk space, the connection) and run the import again; it is idempotent."
    )


def _file_error(code: str, release: str, exc: OSError) -> str:
    return (
        f"ERROR  {code}: release {release} is in the DB but its bundle file was not written ({type(exc).__name__})\n"
        "WHY    The app's demo reads content/bundles/; without the file it would ship an older copy or none.\n"
        "FIX    Make content/bundles/ writable (permissions, disk space) and re-run with --write-bundles."
    )


async def _import_set(
    item: SetResult,
    planned: PlannedSet,
    *,
    fetcher: Fetcher,
    catalog: Catalog,
    subjects: SubjectMap,
    session: AsyncSession | None,
    bundles_dir: Path | None,
    rules: GradingRules | None = None,
) -> None:
    if planned.error is not None or planned.course is None:
        item.error = planned.error or f"ERROR  {planned.note_code}: no course (a bug in plan.py)"
        item.error_kind = (planned.error_kind or "content") if planned.error is not None else "bug"
        return
    code = planned.note_code
    item.course_id, item.twin_note_code = planned.course.id, planned.twin_note_code
    try:
        if planned.paper is not None:
            built = BuiltBundle(bundle=planned.paper.bundle, report=_report_of(planned.paper.bundle))
            academic_year, status = planned.paper.academic_year, planned.paper.status
            university = planned.paper.university
        else:
            note = catalog.get(code)
            html = planned.html if planned.html is not None else fetch_exam_page(fetcher, note)
            built = build_set(html, note, catalog, planned.course, planned.twin_note_code, subjects)
            academic_year, status, university = note.academic_year, note.status, catalog.university_for(note)
    except (*SET_ERRORS, SetError) as exc:
        item.error = str(exc)
        item.error_kind = "fetch" if isinstance(exc, FetchError) else "content"
        return
    bundle, report = built.bundle, built.report
    item.release = bundle.release
    item.questions, item.held, item.bonus = report.questions, report.held, report.bonus
    item.latex_fallbacks = _issues(report.latex_fallbacks)
    item.html_removed = _issues(report.html_removed)
    item.notes = list(report.notes)
    if session is None:
        item.outcome = "checked"
        return
    try:
        async with session.begin():
            if planned.keep_stored_twin:
                await lock_set(session, code)
                stored, twin = await stored_twin(session, code, bundle.release)
                if stored and twin != bundle.twin_note_code:  # a stored release is immutable (D-021)
                    bundle = bundle.model_copy(update={"twin_note_code": twin})
                    built = dataclasses.replace(built, bundle=bundle)
                    item.twin_note_code = twin
            item.outcome = await store_set(
                session,
                bundle=bundle,
                academic_year=academic_year,
                status=status,
                university=university,
                course=planned.course,
            )
            # Re-grade in the same transaction (F052, D-047). Every run, not only on a new release: an attempt
            # submitted on the old release while a release was being stored, or one a failed re-grade left, is taken
            # then. An unexpected error rolls this set back and fails it alone; the other sets still import.
            try:
                regrade = await regrade_set(session, code, rules or default_rules())
            except DBAPIError:
                raise
            except Exception as exc:
                raise RegradeError(
                    f"{code}: re-grading stored attempts failed ({type(exc).__name__}); the set was left as it was"
                ) from exc
            item.regraded, item.regrade_failed = regrade.regraded, regrade.failed
            item.regrade_not_comparable, item.regrade_reasons = regrade.not_comparable, regrade.reasons
    except StoreError as exc:  # a stored release the source has since changed (content), or a failed re-grade
        item.outcome, item.error = "failed", str(exc)
        item.error_kind = "store" if isinstance(exc, RegradeError) else "content"
        return
    except DBAPIError as exc:
        item.outcome, item.error, item.error_kind = "failed", _db_error(code, exc), "store"
        return
    if bundles_dir is not None:
        try:
            item.bundle_file = write_bundle_file(bundles_dir, built).name
        except OSError as exc:
            item.error, item.error_kind = _file_error(code, bundle.release, exc), "file"


async def _progress(session: AsyncSession, run_row: ImportRun, result: RunResult) -> None:
    """The sets done so far, saved after each one, so the console shows a run as it goes (F088). Not finished."""
    async with session.begin():
        row = await session.merge(run_row)
        row.sets_ok = result.sets_ok
        row.sets_failed = result.sets_failed
        row.report = {**result.report(), "aborted": None}


async def _finish(session: AsyncSession, run_row: ImportRun, result: RunResult) -> None:
    async with session.begin():
        row = await session.merge(run_row)
        row.finished_at = datetime.now(UTC)
        row.sets_ok = result.sets_ok
        row.sets_failed = result.sets_failed
        row.report = result.report()


async def run_import(
    *,
    fetcher: Fetcher,
    catalog: Catalog,
    subjects: SubjectMap,
    sets: list[PlannedSet],
    mode: str,
    session: AsyncSession | None,
    bundles_dir: Path | None,
    rules: GradingRules | None = None,
    allow_mass_withdrawal: bool = False,
    run_row: ImportRun | None = None,
) -> RunResult:
    """Import `sets`. `session=None` is a dry run (writes nothing); `bundles_dir` set means --write-bundles.
    Mode `all` then hides the stored sets the catalogue no longer publishes (withdraw.py, F079; not in a dry run).
    `run_row`: a run already stored (the console's Import now, F088); otherwise a new one is. Each set's result is
    saved to the run as soon as it is done."""
    result = RunResult(
        mode=mode, dry_run=session is None, write_bundles=bundles_dir is not None, sets=[], planned=len(sets)
    )
    if session is None:
        for planned in sets:
            item = SetResult(note_code=planned.note_code, outcome="failed")
            result.sets.append(item)
            await _import_set(
                item, planned, fetcher=fetcher, catalog=catalog, subjects=subjects, session=None, bundles_dir=None
            )
        return result

    if run_row is None:
        async with session.begin():
            run_row = ImportRun(mode=mode)
            session.add(run_row)
    await _progress(session, run_row, result)
    try:
        for planned in sets:
            item = SetResult(note_code=planned.note_code, outcome="failed")
            result.sets.append(item)
            await _import_set(
                item, planned, fetcher=fetcher, catalog=catalog, subjects=subjects, session=session,
                bundles_dir=bundles_dir, rules=rules,
            )  # fmt: skip
            await _progress(session, run_row, result)
    except BaseException as exc:
        result.aborted = type(exc).__name__
        current = result.sets[-1] if result.sets else None
        if current is not None and current.outcome == "failed" and current.error is None:
            current.error = (
                f"ERROR  {current.note_code}: the run stopped on an unexpected {result.aborted} (a bug)\n"
                "WHY    The set's transaction, if any, was rolled back; later sets were not tried.\n"
                "FIX    Read the traceback, fix the importer with a test, then run the import again."
            )
            current.error_kind = "bug"
        with contextlib.suppress(Exception):  # the original error matters more; it is re-raised below
            await _finish(session, run_row, result)
        raise
    if mode == "all":
        try:
            own = frozenset(p.note_code for p in sets if p.from_file)
            withdrawal = await withdraw_sets(session, catalog, allow_mass=allow_mass_withdrawal, keep=own)
            result.withdrawn, result.withdrawal_refused = withdrawal.withdrawn, withdrawal.refused
        except DBAPIError as exc:  # the sets above are committed; report them, and that nothing was hidden
            result.withdrawal_refused = (
                f"ERROR  withdrawing sets failed: {type(exc).__name__}\n"
                "WHY    The database refused the status changes; they were rolled back, so nothing was hidden.\n"
                "FIX    Check the database, then run import --all again (it is idempotent)."
            )
    await _finish(session, run_row, result)
    return result
