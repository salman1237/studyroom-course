"""Import now (F088): a console admin starts an import of every published set, the same as the daily sync.

The import runs in a thread of its own with its own event loop and database engine: the importer fetches pages with
blocking HTTP and a polite 1 s delay (docs/Content_Pipeline.md §4), so on course-service's loop it would stall every
request for minutes. The request waits only until the thread holds the import lock and has stored the run (a second
or two), then answers with it; the console follows the run on its page. Another import going (the daily sync, the
command line, a second Import now) is 409 `import_running`, and nothing is started.

A redeploy mid-run stops the thread with the process; the next import, holding the lock, closes that run as
`Interrupted` (app/importer/now.py). Logs carry the run id and counts only.
"""

import asyncio
import concurrent.futures
import threading
import uuid
from collections.abc import Callable, Coroutine
from dataclasses import dataclass

import structlog
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.db import create_engine, create_sessionmaker
from app.core.errors import AppError, DatabaseUnavailableError
from app.importer.fetch import Fetcher
from app.importer.models import ImportRun
from app.importer.now import (
    abort_run,
    close_interrupted,
    import_all_now,
    release_import_lock,
    start_run,
    try_import_lock,
)

log = structlog.get_logger()

# How long the request waits for the thread to take the lock and store the run.
START_TIMEOUT_SECONDS = 30.0

ABANDONED = (
    "ERROR  the request that started this import gave up before the run was stored\n"
    "WHY    The database answered too slowly, so the console was told that no import was started; this run was "
    "closed at once and imported nothing.\n"
    "FIX    Press Import now again."
)

BUG = (
    "ERROR  the import stopped on an unexpected {name} (a bug)\n"
    "WHY    The sets already done are stored; later sets were not tried.\n"
    "FIX    Read course-service's log for the traceback, fix the importer with a test, then press Import now again."
)


class ImportRunningError(AppError):
    status_code = 409
    code = "import_running"


@dataclass(frozen=True)
class StartedBy:
    uid: str
    username: str | None


Ready = concurrent.futures.Future[uuid.UUID | None]
# A job takes the lock, stores the run and reports its id on `ready` (None: another import holds the lock), then
# imports. It runs on the import thread's own loop.
Job = Callable[[StartedBy, Ready], Coroutine[object, object, None]]


class ImportNow:
    def __init__(self, job: Job, *, start_timeout: float = START_TIMEOUT_SECONDS) -> None:
        self._job = job
        self._start_timeout = start_timeout

    async def start(self, by: StartedBy) -> uuid.UUID:
        """Start an import; its run id once stored. 409 another import is going, 503 the database can't be reached."""
        ready: Ready = concurrent.futures.Future()

        def target() -> None:
            try:
                asyncio.run(self._job(by, ready))
            except BaseException as exc:  # the thread's last word: report it to the request, or to the log
                if not ready.done():
                    ready.set_exception(exc)
                else:
                    log.error("import_now_failed", error=type(exc).__name__, exc_info=True)

        threading.Thread(target=target, name="import-now", daemon=True).start()
        try:
            await asyncio.wait({asyncio.wrap_future(ready)}, timeout=self._start_timeout)
        except asyncio.CancelledError:  # the request itself was cancelled (the client went away)
            ready.cancel()
            raise
        # One winner: cancelling `ready` succeeds only if the job hasn't answered yet; the job then starts nothing
        # (it checks `ready` inside the lock). If it already answered, its answer stands, even past the timeout.
        if ready.cancel():
            log.warning("import_now_not_started", error="TimeoutError")
            raise DatabaseUnavailableError("The database didn't answer, so no import was started. Try again.")
        try:
            run_id = ready.result()
        except (DBAPIError, OSError, TimeoutError) as exc:
            log.warning("import_now_not_started", error=type(exc).__name__)
            raise DatabaseUnavailableError("The database didn't answer, so no import was started. Try again.") from None
        if run_id is None:
            raise ImportRunningError(
                "An import is already running (the daily sync or another Import now). Wait for it to finish."
            )
        return run_id


def database_job(settings: Settings, fetcher_factory: Callable[[str], Fetcher] = Fetcher) -> Job:
    """The real job: lock, store the run, import every published set into it (app/importer/now.py)."""

    async def job(by: StartedBy, ready: Ready) -> None:
        engine = create_engine(settings)
        try:
            async with engine.connect() as lock:
                if not await try_import_lock(lock):
                    _tell(ready, None)
                    return
                try:
                    if ready.cancelled():  # the request gave up while we waited for the database: start nothing
                        log.warning("import_now_abandoned", stored=False)
                        return
                    with fetcher_factory(settings.publications_base) as fetcher:
                        async with create_sessionmaker(engine)() as session:
                            await _import(session, by, ready, fetcher)
                finally:
                    await release_import_lock(lock)  # closing the connection frees it too; don't rely on that
        finally:
            await engine.dispose()

    return job


async def _import(session: AsyncSession, by: StartedBy, ready: Ready, fetcher: Fetcher) -> None:
    """Holding the lock: close dead runs, store this one, tell the request, then import every published set."""
    await close_interrupted(session)
    row = await start_run(session, started_by=by.uid, started_by_username=by.username)
    if not _tell(ready, row.id):
        # The request gave up (timed out or was cancelled) between the lock and the row: it answered that nothing
        # was started, so the run is closed at once and imports nothing.
        await abort_run(session, row, ABANDONED, "NotStarted")
        log.warning("import_now_abandoned", run_id=str(row.id), stored=True)
        return
    log.info("import_now_started", run_id=str(row.id))
    try:
        result = await import_all_now(session, fetcher, row)
    except BaseException as exc:
        await _close_if_open(session, row, exc)
        raise
    log.info(
        "import_now_finished",
        run_id=str(row.id),
        sets_ok=result.sets_ok if result else 0,
        sets_failed=result.sets_failed if result else 0,
        started=result is not None,
    )


def _tell(ready: Ready, value: uuid.UUID | None) -> bool:
    """Answer the waiting request; False when it already gave up."""
    try:
        ready.set_result(value)
    except concurrent.futures.InvalidStateError:
        return False
    return True


async def _close_if_open(session: AsyncSession, row: ImportRun, exc: BaseException) -> None:
    """A run the importer didn't close itself (it stopped before its first set) is closed with the bug's name."""
    try:
        if session.in_transaction():
            await session.rollback()
        stored = await session.get(ImportRun, row.id, populate_existing=True)
        if session.in_transaction():
            await session.commit()
        if stored is not None and stored.finished_at is None:
            name = type(exc).__name__
            await abort_run(session, row, BUG.format(name=name), name)
    except Exception:
        log.warning("import_now_not_closed", run_id=str(row.id))
