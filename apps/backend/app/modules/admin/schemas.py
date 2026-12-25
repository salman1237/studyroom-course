"""Response schemas of the admin console routes (F082 onwards)."""

import uuid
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


# --- F083: courses & papers, import runs, the ranked list (read-only) ----------------------------------------------


class AdminLabel(_Out):
    en: str
    bn: str


class AdminCourse(_Out):
    id: str
    title: AdminLabel
    university_code: str
    unit_code: str
    language: str
    is_demo: bool
    is_active: bool = Field(description="An inactive course is hidden from students with all its papers")
    papers_live: int = Field(description="Papers a student can open (PUBLISHED, current release stored, course active)")
    papers_hidden: int = Field(description="Stored papers the question bank no longer publishes (withdrawn)")
    held_questions: int = Field(description="Held (never scored) questions in the current releases of its papers")


class AdminCourseList(_Out):
    items: list[AdminCourse] = Field(description="Every stored course, by id")


class AdminRelease(_Out):
    release: str
    current: bool = Field(description="The release students get now")
    imported_at: datetime
    total_questions: int
    duration_min: int
    negative_marking: str = Field(description="Marks deducted per wrong answer, as a decimal string")
    held: int = Field(description="Held questions: shown as under review, never scored")
    bonus: int = Field(description="Bonus questions: +1 for everyone")
    held_nums: list[int] = Field(description="Question numbers of the held questions, in order")


class AdminPaper(_Out):
    note_code: str
    academic_year: str
    set_label: str | None
    twin_note_code: str | None = Field(description="The same paper in the other language (Q-24)")
    status: str = Field(description="The question bank's status: `PUBLISHED`, or anything else = withdrawn")
    visible: bool = Field(description="A student can open it now")
    ranked: bool = Field(description="Ranked-only (it or its twin is in content/ranked/ranked_sets.json)")
    releases: list[AdminRelease] = Field(description="Every stored release, newest first; never edited (Rule A1)")


class AdminCourseDetail(_Out):
    course: AdminCourse
    papers: list[AdminPaper] = Field(description="Its papers, newest academic year first")


class ImportRunItem(ImportRunSummary):
    id: uuid.UUID
    withdrawn: int = Field(description="How many sets this run hid because the question bank stopped publishing them")


class ImportRunPage(_Out):
    items: list[ImportRunItem] = Field(description="Newest first")
    page: int
    per_page: int
    total: int


class ImportSetResult(_Out):
    note_code: str
    outcome: str = Field(
        description="`imported`, `new_release`, `unchanged`, `made_current`, `checked` (a dry run), `failed` (not "
        "imported), or `unknown` when the stored report has no outcome"
    )
    release: str | None
    questions: int
    held: int
    bonus: int
    course_id: str | None
    error: str | None = Field(description="Why it wasn't imported, as the importer printed it")
    error_kind: str | None = Field(
        description="`content` (refused by the checks), `fetch`, `store`, `file` or `bug`; null when not recorded"
    )


class WithdrawnSet(_Out):
    note_code: str
    status: str | None = Field(
        description="The status it took: `WITHDRAWN` (gone from the catalogue) or the bank's own; null if not recorded"
    )


class ImportRunDetail(_Out):
    run: ImportRunItem
    sets: list[ImportSetResult] = Field(description="In the order the importer tried them")
    withdrawn: list[WithdrawnSet] = Field(description="The sets this run hid as withdrawn")


class RankedPaper(_Out):
    note_code: str
    stored: bool = Field(description="False: listed but not imported in this language")
    course_id: str | None
    status: str | None
    twin_note_code: str | None = Field(
        description="Its language twin, ranked with it (one paper, Q-24), whichever side stores the link"
    )
    twin_stored: bool = Field(description="The twin is imported: students can take the paper in that language")
    twin_status: str | None


class RankedList(_Out):
    source: str = Field(description="The file the list lives in; a change is reviewed in git (D-060)")
    grace_hours: int = Field(description="How long after a ranked mock's end an upload still counts as on time")
    items: list[RankedPaper] = Field(description="The listed papers, by note code")
