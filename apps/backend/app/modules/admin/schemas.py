"""Response schemas of the admin console routes (F082 onwards)."""

import uuid
from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.modules.performance.schemas import Performance
from app.modules.progress.schemas import Progress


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


class AccountDeletionCounts(_Out):
    open: int = Field(description="Requests to delete an account that staff haven't closed yet")
    oldest_at: datetime | None = Field(description="When the oldest open one was asked for")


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
    account_deletions: AccountDeletionCounts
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
    planned: int | None = Field(
        description="How many sets the run tries; null while it is still reading the catalogue, and for runs "
        "recorded before F088. `sets_ok + sets_failed` of it are done (it grows while the run goes)",
    )
    started_by_username: str | None = Field(
        description="The console admin who started it with Import now (F088); null for the daily sync and the "
        "command line (and for an admin without a username)",
    )
    started_from_console: bool = Field(description="Started with the console's Import now (F088)")


class ImportRunPage(_Out):
    items: list[ImportRunItem] = Field(description="Newest first")
    page: int
    per_page: int
    total: int
    import_running: bool = Field(
        description="An import holds the import lock now (the daily sync, the command line or an Import now), so "
        "Import now would answer 409. A run left unfinished by a process that died doesn't count."
    )


class FieldIssue(_Out):
    """A field the importer had to change or couldn't convert, as it printed it (F089). Question content, never a
    student's data."""

    question_id: str
    field: str = Field(description="Where in the question: `text`, `option_a`, `explanation`, …")
    detail: str = Field(description="What it removed (HTML tags) or why the maths stayed MathML")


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
    twin_note_code: str | None = Field(description="The other-language version it was linked to, if any")
    latex_fallbacks: list[FieldIssue] = Field(
        description="Maths the importer couldn't turn into LaTeX (shown as MathML), F089"
    )
    html_removed: list[FieldIssue] = Field(description="Fields the importer removed HTML from, F089")
    notes: list[str] = Field(
        description="What the importer did to the page as a whole, e.g. sorted its questions by number (F102); "
        "empty in runs before F102"
    )
    regraded: int = Field(description="Attempts re-graded onto this release (F052)")
    regrade_not_comparable: int = Field(description="Attempts left on their release: not comparable")
    regrade_failed: int = Field(description="Attempts whose re-grade failed")
    regrade_reasons: list[str] = Field(description="Why attempts weren't comparable, one line per pair of releases")


class WithdrawnSet(_Out):
    note_code: str
    status: str | None = Field(
        description="The status it took: `WITHDRAWN` (gone from the catalogue) or the bank's own; null if not recorded"
    )


class ImportRunDetail(_Out):
    run: ImportRunItem
    sets: list[ImportSetResult] = Field(description="In the order the importer tried them")
    withdrawn: list[WithdrawnSet] = Field(description="The sets this run hid as withdrawn")
    error: str | None = Field(
        description="Why the run stopped before its first set (the importer's ERROR/WHY/FIX: no catalogue, a broken "
        "content file, a bug), F088; null otherwise",
    )
    import_running: bool = Field(
        description="An import holds the import lock now, as in the list: an unfinished run is going only then (the "
        "one that takes the lock closes every dead run as Interrupted first)"
    )
    withdrawal_error: str | None = Field(
        description="With `run.withdrawal_refused`: the importer's ERROR/WHY/FIX for the withdrawals it refused (F089)"
    )


class PaperImport(_Out):
    """What one run did with one paper (F089): its set result, and/or that it hid the paper as withdrawn."""

    run: ImportRunItem
    set: ImportSetResult | None = Field(description="Null when the run only hid it as withdrawn")
    withdrawn: WithdrawnSet | None = Field(description="Set when this run hid the paper as withdrawn")


class PaperImportPage(_Out):
    note_code: str
    items: list[PaperImport] = Field(description="Runs that tried or withdrew this paper, newest first")
    page: int
    per_page: int
    total: int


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


# --- F085: students ---------------------------------------------------------------------------------------------


class AttemptsByMode(_Out):
    mock: int
    practice: int
    drill: int
    ranked: int


class StudentCourseRef(_Out):
    id: str
    title: AdminLabel | None = Field(description="Null when the course is no longer stored")


class StudentItem(_Out):
    uid: str = Field(description="Campus365 user id: course-service knows no email, name or phone")
    username: str | None
    first_seen_at: datetime
    last_seen_at: datetime
    attempts: AttemptsByMode
    courses: list[StudentCourseRef] = Field(description="Courses the student has attempts in, by id")


class StudentPage(_Out):
    items: list[StudentItem] = Field(description="Most recently seen first; console admins and guide editors left out")
    page: int
    per_page: int
    total: int


class AttemptCounts(_Out):
    right: int
    wrong: int
    blank: int
    bonus: int
    held: int


class StudentAttempt(_Out):
    attempt_id: uuid.UUID
    note_code: str
    release: str = Field(description="The release it is graded on now (after any re-grade)")
    course_id: str
    mode: str = Field(description="mock, practice, drill or ranked")
    started_at: datetime
    submitted_at: datetime
    mark: str | None = Field(description="Mocks and ranked mocks only, decimal string")
    percent: str | None = Field(description="Mocks and ranked mocks only, decimal string")
    counts: AttemptCounts
    corrected: bool = Field(description="Re-graded onto a newer release at least once (F052)")


class StudentCourseProgress(_Out):
    course: StudentCourseRef
    progress: Progress | None = Field(description="As the student's app shows it; null for a course no longer offered")


class StudentReports(_Out):
    open: int
    total: int


class StudentDetail(_Out):
    uid: str
    username: str | None
    first_seen_at: datetime
    last_seen_at: datetime
    staff: bool = Field(description="A console admin or guide editor (left out of the list and the overview's count)")
    attempts: AttemptsByMode
    courses: list[StudentCourseProgress]
    recent_attempts: list[StudentAttempt] = Field(description="The latest 20, newest handed in first")
    reports: StudentReports
    ranked: int = Field(description="Ranked mocks started (F050)")
    performance: Performance = Field(description="Everything stored of them, as their app shows it (F133)")


class DeleteStudentData(BaseModel):
    model_config = ConfigDict(extra="forbid")
    confirm: str = Field(
        min_length=1,
        max_length=1000,
        description="The student's username exactly as stored (their uid if they have no username): the console "
        "asks the admin to type it",
    )


class DeletionRecord(_Out):
    id: uuid.UUID
    uid_hash: str = Field(description="sha256 of the student's uid, 16 hex: the student is not kept, only this")
    by_uid: str = Field(description="The admin who deleted it")
    by_username: str | None
    at: datetime
    attempts: int = Field(description="Attempts deleted (their answers and corrections with them)")
    reports: int = Field(description="Question reports deleted")
    ranked: int = Field(description="Ranked-mock records deleted")


class DeletionPage(_Out):
    items: list[DeletionRecord] = Field(description="Newest first")
    page: int
    per_page: int
    total: int


# --- F118: requests to delete an account ----------------------------------------------------------------------------


class AccountDeletionItem(_Out):
    id: uuid.UUID
    uid: str | None = Field(description="The Campus365 uid while open; null once closed")
    username: str | None = Field(description="The Campus365 username while open (null if none); null once closed")
    uid_hash: str = Field(description="sha256 of the uid, 16 hex: all that is kept of the student once closed")
    source: Literal["app", "web"]
    status: Literal["open", "deleted", "withdrawn"]
    requested_at: datetime
    closed_at: datetime | None
    closed_by_uid: str | None = Field(description="The admin who closed it")
    closed_by_username: str | None


class AccountDeletionPage(_Out):
    items: list[AccountDeletionItem] = Field(description="Open: oldest first. Closed: latest first")
    page: int
    per_page: int
    total: int


class CloseAccountDeletion(BaseModel):
    model_config = ConfigDict(extra="forbid")
    outcome: Literal["deleted", "withdrawn"] = Field(
        description="deleted: Campus365 has deleted the account. withdrawn: the student took the request back"
    )
    confirm: str = Field(
        min_length=1, max_length=1000, description="The username exactly as stored (the uid if there is none)"
    )
