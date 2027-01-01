"""One import at a time, and an import of every published set into a run that already exists (F088).

The daily sync (`import --all`, `sync`), any other real import from the command line, and the console's Import now all
take the same PostgreSQL advisory lock first, on a connection of their own held for the whole run. A second import
that finds it taken doesn't start: the command line exits 2 with ERROR/WHY/FIX, the console answers 409
`import_running`. Holding the lock also proves that no other run is going, so a run left unfinished by a process that
died (a redeploy mid-run) is closed then as `Interrupted` (`close_interrupted`).

`import_all_now` is `import --all` for a run row the caller created (the console needs the run's id at once, before
the catalogue is read): it plans every published set and imports them into that row, or closes the row with the
error when the run can't start (no catalogue, a broken content file).
"""

from datetime import UTC, datetime

from sqlalchemy import select, text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession

from app.domain.grading import GradingRules
from app.importer.catalog import Catalog, CatalogError, fetch_catalog
from app.importer.demo import DemoSets, DemoSetsError
from app.importer.fetch import Fetcher, FetchError
from app.importer.file_papers import FilePaperError, stored_papers
from app.importer.models import ImportRun
from app.importer.paths import ContentDirNotFoundError
from app.importer.plan import CourseTitles, CourseTitlesError, plan_all
from app.importer.run import RunResult, run_import
from app.importer.subjects import SubjectMap, SubjectMapError

# An arbitrary 64-bit key; nothing else in course-service takes advisory locks.
IMPORT_LOCK_KEY = 7_318_462_001

IMPORT_RUNNING = (
    "ERROR  another import is running\n"
    "WHY    One import at a time: the daily sync, the command line and the console's Import now share a database "
    "lock, so two runs never fetch and store the same sets at once.\n"
    "FIX    Wait for it to finish (the console's Import runs page shows it), then run this again."
)

NO_PUBLISHED = (
    "ERROR  catalogue: no PUBLISHED set\n"
    "WHY    The question bank has published sets; an empty list is far more likely an outage or a format "
    "change than the truth, and a daily sync must not report it as success.\n"
    "FIX    Open the catalogue URL; retry later, or check app/importer/catalog.py against the new format."
)

# Errors that stop a run before any set is tried, each with its own ERROR/WHY/FIX text.
START_ERRORS = (
    CatalogError, FetchError, DemoSetsError, SubjectMapError, CourseTitlesError, ContentDirNotFoundError,
    FilePaperError,
)  # fmt: skip


async def try_import_lock(conn: AsyncConnection) -> bool:
    """Take the import lock on `conn` (held until it is released or the connection closes); False if taken."""
    got = await conn.scalar(text("SELECT pg_try_advisory_lock(:key)"), {"key": IMPORT_LOCK_KEY})
    await conn.commit()  # a session-level lock outlives the transaction; don't sit "idle in transaction"
    return bool(got)


async def import_lock_held(conn: AsyncConnection | AsyncSession) -> bool:
    """Whether any session holds the import lock now, i.e. an import is running (it doesn't take the lock)."""
    held = await conn.scalar(
        text(
            "SELECT EXISTS (SELECT 1 FROM pg_locks WHERE locktype = 'advisory' AND granted "
            "AND database = (SELECT oid FROM pg_database WHERE datname = current_database()) "
            "AND classid = :hi AND objid = :lo AND objsubid = 1)"
        ),
        {"hi": IMPORT_LOCK_KEY >> 32, "lo": IMPORT_LOCK_KEY & 0xFFFFFFFF},
    )
    return bool(held)


async def release_import_lock(conn: AsyncConnection) -> None:
    """Release the lock. A connection that already died has freed it, so its error isn't raised (in a `finally` it
    would hide the error that ended the run)."""
    try:
        await conn.scalar(text("SELECT pg_advisory_unlock(:key)"), {"key": IMPORT_LOCK_KEY})
        await conn.commit()
    except (DBAPIError, OSError):
        return


async def close_interrupted(session: AsyncSession) -> int:
    """Close the runs a dead process left unfinished. Only call it holding the import lock (then none is going)."""
    async with session.begin():
        rows = list(await session.scalars(select(ImportRun).where(ImportRun.finished_at.is_(None))))
        now = datetime.now(UTC)
        for row in rows:
            row.finished_at = now
            row.report = {**(row.report if isinstance(row.report, dict) else {}), "aborted": "Interrupted"}
    return len(rows)


async def start_run(session: AsyncSession, *, started_by: str | None, started_by_username: str | None) -> ImportRun:
    """A new `import --all` run row, committed, with nothing planned yet."""
    async with session.begin():
        row = ImportRun(
            mode="all", started_by=started_by, started_by_username=started_by_username, report={"planned": None}
        )
        session.add(row)
    return row


async def abort_run(session: AsyncSession, row: ImportRun, error: str, aborted: str) -> None:
    """Close a run that couldn't start, with the reason the console shows."""
    if session.in_transaction():
        await session.rollback()
    async with session.begin():
        stored = await session.merge(row)
        stored.finished_at = datetime.now(UTC)
        stored.report = {**(stored.report or {}), "aborted": aborted, "error": error, "sets": []}


async def import_all_now(
    session: AsyncSession,
    fetcher: Fetcher,
    row: ImportRun,
    *,
    catalog: Catalog | None = None,
    demo: DemoSets | None = None,
    rules: GradingRules | None = None,
) -> RunResult | None:
    """`import --all` into `row` (already committed). None when the run couldn't start: `row` then says why."""
    try:
        demo = demo or DemoSets.load()
        titles = CourseTitles.load()
        subjects = SubjectMap.load()
        catalog = catalog or fetch_catalog(fetcher)
        if not catalog.published() and not catalog.invalid_published:
            raise CatalogError(NO_PUBLISHED)
        sets = plan_all(fetcher, catalog, demo, titles, stored_papers(catalog))
    except START_ERRORS as exc:
        await abort_run(session, row, str(exc), type(exc).__name__)
        return None
    return await run_import(
        fetcher=fetcher,
        catalog=catalog,
        subjects=subjects,
        sets=sets,
        mode="all",
        session=session,
        bundles_dir=None,
        rules=rules,
        run_row=row,
    )
