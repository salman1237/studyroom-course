"""The daily catalogue sync (FR-10.7): `python -m app.importer sync` runs `import --all` once a day.

The time is `CATALOG_SYNC_AT` (UTC, HH:MM; default 21:00 = 03:00 in Dhaka, when few students study). The loop wakes at
least once an hour to re-read the clock, so a suspended machine or a changed clock delays a run instead of skipping a
day. A run that fails, or raises, is reported and the schedule goes on: the next day's run retries every set (the
import is idempotent).
"""

import time as time_module
import traceback
from collections.abc import Callable
from datetime import UTC, datetime, time, timedelta
from typing import TextIO

MAX_SLEEP_SECONDS = 3600.0


def next_run(now: datetime, at: time) -> datetime:
    """The first `at` (UTC) strictly after `now`."""
    now = now.astimezone(UTC)
    candidate = now.replace(hour=at.hour, minute=at.minute, second=0, microsecond=0)
    return candidate if candidate > now else candidate + timedelta(days=1)


def _utc_now() -> datetime:
    return datetime.now(UTC)


def run_daily(
    job: Callable[[], int],
    *,
    at: time,
    out: TextIO,
    err: TextIO,
    now: Callable[[], datetime] = _utc_now,
    sleep: Callable[[float], None] = time_module.sleep,
    runs: int | None = None,
) -> None:
    """Run `job` every day at `at` (UTC), `runs` times (forever when None). `job` returns the import's exit code."""
    done = 0
    while runs is None or done < runs:
        target = next_run(now(), at)
        out.write(f"next sync at {target.isoformat()}\n")
        out.flush()
        while (wait := (target - now()).total_seconds()) > 0:
            sleep(min(wait, MAX_SLEEP_SECONDS))
        try:
            code = job()
        except Exception as exc:  # a bug or an outage must not end the schedule
            err.write(f"sync stopped on {type(exc).__name__}; the next run retries every set\n")
            traceback.print_exception(exc, file=err)
        else:
            out.write(f"sync finished with exit code {code}\n")
        out.flush()
        err.flush()
        done += 1
