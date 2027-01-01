"""Importer CLI (docs/Content_Pipeline.md §4).

    uv run python -m app.importer catalog [--file PATH]
    uv run python -m app.importer import (--demo | NOTE_CODE ...) [--dry-run | --write-bundles] [--catalog-file PATH]
    uv run python -m app.importer import --all [--dry-run] [--catalog-file PATH] [--allow-mass-withdrawal]
    uv run python -m app.importer sync [--at HH:MM]    # import --all every day (CATALOG_SYNC_AT, UTC)
    uv run python -m app.importer guide [--check] [--dir PATH] [--replace-panel-edits]   # the admission guide (F074)
    uv run python -m app.importer bank FILE [--originals ZIP] [--dry-run]    # the client's master SQL → the bank

Exit codes: 0 every set imported (or checked), 1 at least one set failed, 2 the run could not start.
"""

import argparse
import asyncio
import re
import sys
from collections.abc import Callable
from datetime import time
from pathlib import Path
from typing import TextIO

from alembic.config import Config as AlembicConfig
from alembic.script import ScriptDirectory
from pydantic import ValidationError
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError, IntegrityError
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession

from app.core.config import Settings
from app.core.db import create_engine, create_sessionmaker
from app.importer import bank as bank_file
from app.importer import guide as guide_files
from app.importer.bundle import BundleError
from app.importer.catalog import Catalog, CatalogError, CatalogNote, fetch_catalog
from app.importer.demo import DemoSets, DemoSetsError
from app.importer.fetch import Fetcher, FetchError
from app.importer.file_papers import FilePaperError, build_papers, stored_papers
from app.importer.now import IMPORT_RUNNING, NO_PUBLISHED, close_interrupted, release_import_lock, try_import_lock
from app.importer.paths import ContentDirNotFoundError, bundles_dir, file_papers_dir, universities_dir
from app.importer.plan import CourseTitles, CourseTitlesError, plan_all, plan_demo
from app.importer.run import RunResult, SetResult, run_import, write_bundle_file
from app.importer.schedule import run_daily
from app.importer.subjects import SubjectMap, SubjectMapError, UnknownSubjectError


def _row(note: CatalogNote) -> str:
    return (
        f"{note.note_code:<22} {note.unit_label or note.unit_code:<9} {note.academic_year:<8} "
        f"{note.set_label or '-':<7} {note.edition_version or '-':<16} {note.total_questions:>4} "
        f"{note.bonus_questions:>5}  {note.latest_qa_score if note.latest_qa_score is not None else '-':>6}  "
        f"{note.updated_at or '-'}"
    )


def _catalog(args: argparse.Namespace, stdout: TextIO, stderr: TextIO) -> int:
    if args.file:
        catalog = Catalog.load(Path(args.file))
    else:
        with Fetcher(Settings().publications_base) as fetcher:
            catalog = fetch_catalog(fetcher)
    published = catalog.published()
    header = f"{'note_code':<22} {'unit':<9} {'year':<8} {'set':<7} {'edition':<16} "
    header += f"{'qs':>4} {'bonus':>5}  {'qa':>6}  updated"
    stdout.write(header + "\n")
    for note in published:
        stdout.write(_row(note) + "\n")
    listed = len(catalog.notes) + len(catalog.invalid)
    stdout.write(f"\n{len(published)} published of {listed} listed")
    if catalog.generated_at_utc:
        stdout.write(f" (catalogue generated {catalog.generated_at_utc})")
    stdout.write("\n")
    for code, reason in sorted(catalog.invalid.items()):
        stderr.write(f"skipped {code}: {reason}\n")
    return 0


def _set_line(item: SetResult) -> str:
    if item.outcome == "failed":
        return f"{item.note_code:<22} FAILED"
    if not item.ok:  # the DB part committed, the bundle file was not written
        return f"{item.note_code:<22} FAILED       {item.release or '-':<14} {item.outcome} in the DB, file not written"
    extra = f"  latex fallbacks {len(item.latex_fallbacks)}, html removed in {len(item.html_removed)} field(s)"
    place = f"  course {item.course_id}, twin {item.twin_note_code or '-'}" if item.course_id else ""
    file = f"  -> {item.bundle_file}" if item.bundle_file else ""
    if item.regraded or item.regrade_not_comparable or item.regrade_failed:
        file += (
            f"  re-graded {item.regraded} attempt(s), not comparable {item.regrade_not_comparable}, "
            f"failed {item.regrade_failed}"
        )
    return (
        f"{item.note_code:<22} {item.outcome:<12} {item.release or '-':<14} {item.questions:>3} questions "
        f"({item.held} held, {item.bonus} bonus){extra}{place}{file}"
    )


def _print_run(result: RunResult, stdout: TextIO, stderr: TextIO) -> None:
    for item in result.sets:
        stdout.write(_set_line(item) + "\n")
        for issue in item.latex_fallbacks:
            stdout.write(f"    maths fallback  {issue['question_id']} {issue['field']}: {issue['detail']}\n")
        for issue in item.html_removed:
            stdout.write(f"    html removed    {issue['question_id']} {issue['field']}: {issue['detail']}\n")
        for note in item.notes:
            stdout.write(f"    note            {note}\n")
        for reason in item.regrade_reasons:
            stdout.write(f"    not re-graded   {reason}\n")
        if item.error:
            stderr.write(item.error + "\n")
    for gone in result.withdrawn:
        stdout.write(f"withdrawn  {gone['note_code']}  (catalogue status {gone['status']}; hidden, attempts kept)\n")
    if result.withdrawal_refused:
        stderr.write(result.withdrawal_refused + "\n")
    what = "checked (dry run, nothing written)" if result.dry_run else "imported"
    stdout.write(f"\n{result.sets_ok} of {len(result.sets)} set(s) {what}; {result.sets_failed} failed\n")


def _load_catalog(args: argparse.Namespace, fetcher: Fetcher) -> Catalog:
    return Catalog.load(Path(args.catalog_file)) if args.catalog_file else fetch_catalog(fetcher)


class _NoDatabaseError(RuntimeError):
    pass


class _SchemaBehindError(RuntimeError):
    pass


class _ImportRunningError(RuntimeError):
    pass


ALEMBIC_INI = Path(__file__).resolve().parents[2] / "alembic.ini"


def _schema_head() -> str | None:
    return ScriptDirectory.from_config(AlembicConfig(str(ALEMBIC_INI))).get_current_head()


async def _check_database(engine: AsyncEngine) -> None:
    """The one place that decides "cannot reach the database" or "not migrated" (exit 2, before anything is written)."""
    try:
        async with engine.connect() as conn:
            await conn.execute(text("SELECT 1"))
            try:
                current = await conn.scalar(text("SELECT version_num FROM alembic_version"))
            except DBAPIError:
                current = None  # no alembic_version table: never migrated
    except (DBAPIError, OSError) as exc:
        raise _NoDatabaseError(type(exc).__name__) from None
    head = _schema_head()
    if current != head:
        raise _SchemaBehindError(f"the database is at {current or 'no revision'}, the code needs {head}")


async def _import(args: argparse.Namespace, fetcher: Fetcher, settings: Settings) -> RunResult:
    demo = DemoSets.load(Path(args.demo_file) if args.demo_file else None)
    planned = None if args.all else plan_demo(demo, args.note_codes)
    titles = CourseTitles.load() if args.all else None  # before any request: a broken file fails fast
    subjects = SubjectMap.load()
    catalog = _load_catalog(args, fetcher)
    mode = "all" if args.all else "demo" if args.demo else "sets"
    if args.all and not catalog.published() and not catalog.invalid_published:
        raise CatalogError(NO_PUBLISHED)

    async def run(session: AsyncSession | None, out: Path | None) -> RunResult:
        sets = plan_all(fetcher, catalog, demo, titles, stored_papers(catalog)) if planned is None else planned
        return await run_import(
            fetcher=fetcher,
            catalog=catalog,
            subjects=subjects,
            sets=sets,
            mode=mode,
            session=session,
            bundles_dir=out,
            allow_mass_withdrawal=args.allow_mass_withdrawal,
        )

    if args.dry_run:
        return await run(None, None)
    engine = create_engine(settings)
    try:
        # Before fetching any set page: a down database should not cost 88 requests, and neither should a run that
        # another import (the daily sync, the console's Import now) would refuse (F088).
        await _check_database(engine)
        async with engine.connect() as lock:
            if not await try_import_lock(lock):
                raise _ImportRunningError
            try:
                async with create_sessionmaker(engine)() as session:
                    await close_interrupted(session)
                    return await run(session, bundles_dir() if args.write_bundles else None)
            finally:
                await release_import_lock(lock)
    finally:
        await engine.dispose()


def _import_command(
    args: argparse.Namespace, stdout: TextIO, stderr: TextIO, fetcher_factory: Callable[[str], Fetcher]
) -> int:
    if [args.demo, args.all, bool(args.note_codes)].count(True) != 1:
        stderr.write(
            "ERROR  give one of --demo, --all or note codes\n"
            "WHY    --demo imports every set in content/catalog/demo_sets.json, note codes some of them, --all every "
            "published set of the catalogue.\n"
            "FIX    uv run python -m app.importer import --demo --dry-run\n"
        )
        return 2
    if args.allow_mass_withdrawal and not args.all:
        stderr.write(
            "ERROR  --allow-mass-withdrawal works only with --all\n"
            "WHY    Only import --all reads the whole catalogue, so only it can tell a set was withdrawn.\n"
            "FIX    uv run python -m app.importer import --all --allow-mass-withdrawal\n"
        )
        return 2
    if args.all and args.write_bundles:
        stderr.write(
            "ERROR  --all does not write content/bundles/\n"
            "WHY    Only demo sets are committed as bundle files (docs/Content_Pipeline.md §9); the app downloads the "
            "others from course-service.\n"
            "FIX    uv run python -m app.importer import --all (the DB only), or --demo --write-bundles.\n"
        )
        return 2
    settings = Settings()
    try:
        with fetcher_factory(settings.publications_base) as fetcher:
            result = asyncio.run(_import(args, fetcher, settings))
    except _NoDatabaseError as exc:
        stderr.write(
            f"ERROR  cannot reach the database ({exc})\n"
            "WHY    A real import writes question sets and an import_run report to PostgreSQL.\n"
            "FIX    Start it (docker compose -f infra/docker-compose.yml up -d postgres) and check DATABASE_URL, "
            "or pass --dry-run to only fetch and check.\n"
        )
        return 2
    except _ImportRunningError:
        stderr.write(IMPORT_RUNNING + "\n")
        return 2
    except _SchemaBehindError as exc:
        stderr.write(
            f"ERROR  {exc}\n"
            "WHY    The importer writes tables and constraints of the latest migration (e.g. 0002: null answers on "
            "held questions); an older schema would refuse every set.\n"
            "FIX    cd apps/backend && uv run alembic upgrade head, then run the import again.\n"
        )
        return 2
    _print_run(result, stdout, stderr)
    return 0 if result.sets_failed == 0 and result.withdrawal_refused is None else 1


def _sync_time(value: str) -> time:
    try:
        if not re.fullmatch(r"[0-9]{2}:[0-9]{2}", value):
            raise ValueError(value)
        return time(int(value[:2]), int(value[3:]))
    except ValueError:
        raise argparse.ArgumentTypeError(f"{value!r} is not a time as HH:MM (UTC), e.g. 21:00") from None


def _sync_command(
    args: argparse.Namespace, stdout: TextIO, stderr: TextIO, fetcher_factory: Callable[[str], Fetcher]
) -> int:
    at = args.at or Settings().catalog_sync_at
    stdout.write(f"daily catalogue sync at {at.strftime('%H:%M')} UTC (import --all)\n")
    job_args = argparse.Namespace(
        all=True, demo=False, note_codes=[], dry_run=False, write_bundles=False,
        catalog_file=args.catalog_file, demo_file=args.demo_file, allow_mass_withdrawal=False,
    )  # fmt: skip

    def job() -> int:
        try:
            return _import_command(job_args, stdout, stderr, fetcher_factory)
        except (CatalogError, FetchError, DemoSetsError, SubjectMapError, CourseTitlesError, FilePaperError) as exc:
            stderr.write(f"{exc}\n")
            return 2

    run_daily(job, at=at, out=stdout, err=stderr)
    return 0


def _guide_command(args: argparse.Namespace, stdout: TextIO, stderr: TextIO) -> int:
    try:
        directory = Path(args.dir) if args.dir else universities_dir()
    except ContentDirNotFoundError as exc:
        stderr.write(f"{exc}\n")
        return 2
    entries = guide_files.check(directory, stdout, stderr)
    if entries is None:
        return 1
    if args.check:
        return 0
    if not entries and not args.allow_empty:
        stderr.write(
            f"ERROR  no university files in {directory}\n"
            "WHY    A load makes the guide hold exactly these files: loading none would empty it.\n"
            "FIX    Check --dir, or pass --allow-empty if the guide really should be emptied.\n"
        )
        return 1
    try:
        settings = Settings()
    except ValidationError as exc:
        stderr.write(
            f"ERROR  the settings are not valid ({exc.error_count()} problem(s))\nFIX    Check apps/backend/.env.\n"
        )
        return 2

    async def write() -> None:
        engine = create_engine(settings)
        try:
            await _check_database(engine)
            async with create_sessionmaker(engine)() as session:
                await guide_files.load(
                    session, entries, stdout, allow_empty=args.allow_empty, replace_panel_edits=args.replace_panel_edits
                )
        finally:
            await engine.dispose()

    try:
        asyncio.run(write())
    except (IntegrityError, DBAPIError) as exc:
        stderr.write(
            f"ERROR  the database refused the guide ({type(exc).__name__}); nothing was written\n"
            "WHY    A constraint of guide_university failed, or the connection broke during the load.\n"
            "FIX    Run the load again; if it repeats, compare the table with migration 0005.\n"
        )
        return 2
    except _NoDatabaseError as exc:
        stderr.write(
            f"ERROR  cannot reach the database ({exc})\n"
            "WHY    The guide is written to the guide_university table.\n"
            "FIX    Start it (docker compose -f infra/docker-compose.yml up -d postgres) and check DATABASE_URL, "
            "or pass --check to only validate the files.\n"
        )
        return 2
    except _SchemaBehindError as exc:
        stderr.write(f"ERROR  {exc}\nFIX    cd apps/backend && uv run alembic upgrade head, then load again.\n")
        return 2
    return 0


def _papers_command(args: argparse.Namespace, stdout: TextIO, stderr: TextIO) -> int:
    """Build the papers of our own file into content/file_papers/ (F115). Writes no database."""
    try:
        built = build_papers(Path(args.originals), SubjectMap.load())
    except (BundleError, UnknownSubjectError, SubjectMapError) as exc:
        stderr.write(f"{exc}\n")
        return 1
    folder = file_papers_dir()
    for paper in built:
        path = write_bundle_file(folder, paper)
        unscored = sum(q.not_scored is not None and not q.held for q in paper.bundle.questions)
        stdout.write(
            f"{path.name}: {paper.report.questions} questions, {paper.report.held} under review, "
            f"{unscored} not scored\n"
        )
    listed = {p.bundle.file_name for p in built}
    for old in folder.glob("*.json"):
        if old.name not in listed:  # a paper taken off the list
            old.unlink()
            stdout.write(f"removed {old.name}\n")
    return 0


def _bank_command(args: argparse.Namespace, stdout: TextIO, stderr: TextIO) -> int:
    path = Path(args.file)
    if not path.is_file():
        stderr.write(f"ERROR  no file {path}\nFIX    Give the path of the master SQL file.\n")
        return 2
    originals = Path(args.originals) if args.originals else None
    if originals is None:
        stderr.write(
            'WARN   no --originals: keys and maths stay as the file has them, and a question like "Choose the correct '
            'sentence:" keeps no test at all\n'
        )
    if originals and not originals.is_file():
        stderr.write(f"ERROR  no file {originals}\nFIX    Give the path of the originals' ZIP.\n")
        return 2
    if args.dry_run:
        stdout.write(bank_file.read(path, {}, originals).summary())
        stdout.write("dry run: nothing written, our own papers not compared\n")
        return 0
    settings = Settings()

    async def write() -> None:
        engine = create_engine(settings)
        try:
            await _check_database(engine)
            async with engine.connect() as lock:
                if not await try_import_lock(lock):  # an import may change the papers the bank is compared with
                    raise _ImportRunningError
                try:
                    async with create_sessionmaker(engine)() as session:
                        rows = bank_file.read(path, await bank_file.our_questions(session), originals)
                        await bank_file.store(session, rows, allow_shrink=args.allow_shrink)
                        stdout.write(rows.summary())
                finally:
                    await release_import_lock(lock)
        finally:
            await engine.dispose()

    try:
        asyncio.run(write())
    except _ImportRunningError:
        stderr.write(IMPORT_RUNNING + "\n")
        return 2
    except (_NoDatabaseError, _SchemaBehindError) as exc:
        stderr.write(
            f"ERROR  the database is not ready ({exc}); nothing was written\n"
            "WHY    The bank is written to the bank_* tables of the latest migration.\n"
            "FIX    Start it, run uv run alembic upgrade head, then load again; or pass --dry-run.\n"
        )
        return 2
    except DBAPIError as exc:
        stderr.write(
            f"ERROR  the database refused the bank ({type(exc).__name__}); the bank is as it was\n"
            "WHY    A constraint of a bank_* table failed, or the connection broke during the load.\n"
            "FIX    Run the load again; if it repeats, compare the file with app/modules/bank/models.py.\n"
        )
        return 2
    return 0


def main(
    argv: list[str] | None = None,
    *,
    stdout: TextIO = sys.stdout,
    stderr: TextIO = sys.stderr,
    fetcher_factory: Callable[[str], Fetcher] = Fetcher,
) -> int:
    parser = argparse.ArgumentParser(prog="python -m app.importer", description="Campus365 question bank importer")
    commands = parser.add_subparsers(dest="command", required=True)
    catalog = commands.add_parser("catalog", help="list published question sets")
    catalog.add_argument("--file", help="read a saved dashboard_data.json instead of fetching it")
    imp = commands.add_parser("import", help="import demo sets into the DB (and content/bundles/)")
    imp.add_argument("note_codes", nargs="*", metavar="NOTE_CODE", help="demo sets to import (default: --demo)")
    imp.add_argument("--demo", action="store_true", help="import every set in content/catalog/demo_sets.json")
    imp.add_argument("--all", action="store_true", help="import every published set of the catalogue (DB only)")
    writes = imp.add_mutually_exclusive_group()
    writes.add_argument("--dry-run", action="store_true", help="fetch, check and build; write nothing")
    writes.add_argument("--write-bundles", action="store_true", help="also write content/bundles/")
    imp.add_argument("--catalog-file", help="read a saved dashboard_data.json instead of fetching it")
    imp.add_argument("--demo-file", help=argparse.SUPPRESS)  # tests: another demo_sets.json
    imp.add_argument(
        "--allow-mass-withdrawal",
        action="store_true",
        help="with --all: hide the withdrawn sets even when they are most of the stored ones",
    )
    sync = commands.add_parser("sync", help="run import --all every day at CATALOG_SYNC_AT (UTC)")
    sync.add_argument("--at", type=_sync_time, help="HH:MM in UTC (default: CATALOG_SYNC_AT, 21:00)")
    sync.add_argument("--catalog-file", help=argparse.SUPPRESS)
    sync.add_argument("--demo-file", help=argparse.SUPPRESS)
    guide = commands.add_parser("guide", help="load the university admission guide from content/universities/")
    guide.add_argument("--check", action="store_true", help="only validate the files; write nothing")
    guide.add_argument("--dir", help="another directory of university files")
    guide.add_argument("--allow-empty", action="store_true", help="let a load of no files empty the guide")
    guide.add_argument(
        "--replace-panel-edits",
        action="store_true",
        help="overwrite universities last saved in the admin panel with the files' versions (F077)",
    )
    papers = commands.add_parser("papers", help="build the papers of our own file into content/file_papers/ (F115)")
    papers.add_argument("--originals", required=True, help="the ZIP of Campus365's original papers")
    bank = commands.add_parser("bank", help="load the client's master SQL into the question bank tables")
    bank.add_argument("file", help="the .sql file")
    bank.add_argument("--dry-run", action="store_true", help="read and check the file; write nothing")
    bank.add_argument("--originals", help="the ZIP of Campus365's original papers: keys and maths come from there")
    bank.add_argument("--allow-shrink", action="store_true", help="accept a file with less than half of the bank")
    args = parser.parse_args(argv)
    if args.command == "guide":
        return _guide_command(args, stdout, stderr)
    if args.command == "papers":
        return _papers_command(args, stdout, stderr)
    if args.command == "bank":
        try:
            return _bank_command(args, stdout, stderr)
        except bank_file.BankFileError as exc:
            stderr.write(str(exc))
            return 2
    try:
        if args.command == "import":
            return _import_command(args, stdout, stderr, fetcher_factory)
        if args.command == "sync":
            return _sync_command(args, stdout, stderr, fetcher_factory)
        return _catalog(args, stdout, stderr)
    except (CatalogError, FetchError, DemoSetsError, SubjectMapError, CourseTitlesError, FilePaperError) as exc:
        stderr.write(f"{exc}\n")
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
