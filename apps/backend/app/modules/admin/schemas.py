"""Response schemas of the admin console routes (F082 onwards)."""

from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field


class _Out(BaseModel):
    model_config = ConfigDict(extra="forbid")


class CourseCounts(_Out):
    live: int = Field(description="Courses with at least one paper a student can open")


class PaperCounts(_Out):
    live: int = Field(description="Papers a student can open (PUBLISHED, current release stored, active course)")
    hidden: int = Field(description="Stored papers the question bank no longer publishes (withdrawn): hidden")


class StudentCounts(_Out):
    total: int = Field(description="Learners course-service has seen; console admins and guide editors not counted")
    active_7d: int = Field(description="Of those, seen in the last 7 days")


class ReportCounts(_Out):
    open: int


class AttemptDay(_Out):
    date: date
    mock: int
    practice: int
    drill: int
    ranked: int


class AttemptsByDay(_Out):
    timezone: str = Field(
        description="Days are calendar days in this time zone, by `submitted_at`: when the phone says the attempt was "
        "handed in (an attempt synced later counts on that day)"
    )
    days: list[AttemptDay] = Field(description="The last 14 days, oldest first, today last")


class ImportRunSummary(_Out):
    mode: str = Field(description="`all` (the daily sync), `demo` or `sets`")
    started_at: datetime
    finished_at: datetime | None = Field(description="null while the run is still going")
    sets_ok: int
    sets_failed: int = Field(description="Sets tried but not imported, for any reason")
    sets_refused: int | None = Field(
        description="Of `sets_failed`, refused by the importer's checks (or changing a stored release); null for a "
        "run still going or one recorded before the importer kept the reason"
    )
    sets_errored: int | None = Field(
        description="Of `sets_failed`, failed: a fetch, storage or bundle-file failure, or a bug (retried next "
        "run). A bundle-file failure (only with --write-bundles, which the daily sync doesn't use) leaves the set "
        "stored"
    )
    aborted: str | None = Field(
        description="The error type that stopped the run early: later sets were not tried, so the counts are partial"
    )
    withdrawal_refused: bool = Field(
        description="The run would have hidden too many sets as withdrawn and hid none: needs a human"
    )


class ImportStatus(_Out):
    last_run: ImportRunSummary | None
    last_full_run: ImportRunSummary | None = Field(description="The newest finished `import --all`")
    next_sync_at: datetime = Field(description="The next daily sync (CATALOG_SYNC_AT, UTC)")
    sync_overdue: bool = Field(
        description="No `import --all` finished after the last daily sync time (3 hours' grace) and none started "
        "since is still going: the catalogue fetch failed or catalog-sync isn't running"
    )


class AdminOverview(_Out):
    generated_at: datetime
    courses: CourseCounts
    papers: PaperCounts
    students: StudentCounts
    reports: ReportCounts
    attempts: AttemptsByDay
    imports: ImportStatus
