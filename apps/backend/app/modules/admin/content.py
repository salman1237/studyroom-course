"""Courses & papers in the console (F083), read-only: what the importer stored, every import run with each set it
refused and why, and the ranked-only list. Nothing here writes: questions, options and answer keys change only
through the importer (Rule A1), and the ranked list only in git (D-060). A release's bundle (its questions and
answers) is never loaded or served here."""

import uuid
from dataclasses import asdict
from typing import Annotated, Any

from fastapi import Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import AppError
from app.domain.ranked import RankedSets
from app.importer.models import ImportRun
from app.modules.admin import repo
from app.modules.admin.schemas import (
    AdminCourse,
    AdminCourseDetail,
    AdminCourseList,
    AdminLabel,
    AdminPaper,
    AdminRelease,
    FieldIssue,
    ImportRunDetail,
    ImportRunItem,
    ImportRunPage,
    ImportSetResult,
    PaperImport,
    PaperImportPage,
    RankedList,
    RankedPaper,
    WithdrawnSet,
)
from app.modules.courses.models import Course
from app.modules.ranked.policy import ranked_among

RANKED_SOURCE = "content/ranked/ranked_sets.json"


class CourseNotFoundError(AppError):
    status_code = 404
    code = "course_not_found"


class ImportRunNotFoundError(AppError):
    status_code = 404
    code = "import_run_not_found"


def _report(run: ImportRun) -> dict[str, Any]:
    return run.report if isinstance(run.report, dict) else {}


def _str(value: object) -> str | None:
    return value if isinstance(value, str) else None


def _int(value: object) -> int:
    return value if isinstance(value, int) and not isinstance(value, bool) else 0


def _withdrawn(report: dict[str, Any]) -> list[WithdrawnSet]:
    """`withdrawn` as the importer writes it, `[{note_code, status}]`; entries of any other shape are left out."""
    entries = report.get("withdrawn")
    out = []
    for entry in entries if isinstance(entries, list) else []:
        code = _str(entry.get("note_code")) if isinstance(entry, dict) else None
        if code is not None:
            out.append(WithdrawnSet(note_code=code, status=_str(entry.get("status"))))
    return out


def _run_item(run: ImportRun) -> ImportRunItem:
    planned = _report(run).get("planned")
    return ImportRunItem(
        id=run.id,
        withdrawn=len(_withdrawn(_report(run))),
        planned=planned if isinstance(planned, int) and not isinstance(planned, bool) and planned >= 0 else None,
        started_by_username=run.started_by_username,
        started_from_console=run.started_by is not None,
        **asdict(repo.run_row(run)),
    )


def _set_result(entry: dict[str, Any]) -> ImportSetResult | None:
    """One set of a stored report, read defensively: the report is JSON written by earlier importer versions too."""
    note_code = _str(entry.get("note_code"))
    if note_code is None:
        return None
    error = _str(entry.get("error"))
    outcome = _str(entry.get("outcome")) or ("failed" if error else "unknown")
    return ImportSetResult(
        note_code=note_code,
        outcome=outcome,
        release=_str(entry.get("release")),
        questions=_int(entry.get("questions")),
        held=_int(entry.get("held")),
        bonus=_int(entry.get("bonus")),
        course_id=_str(entry.get("course_id")),
        error=error,
        error_kind=_str(entry.get("error_kind")),
        twin_note_code=_str(entry.get("twin_note_code")),
        latex_fallbacks=_issues(entry.get("latex_fallbacks")),
        html_removed=_issues(entry.get("html_removed")),
        notes=_strings(entry.get("notes")),
        regraded=_int(entry.get("regraded")),
        regrade_not_comparable=_int(entry.get("regrade_not_comparable")),
        regrade_failed=_int(entry.get("regrade_failed")),
        regrade_reasons=_strings(entry.get("regrade_reasons")),
    )


def _issues(value: object) -> list[FieldIssue]:
    """`[{question_id, field, detail}]` as the importer writes it; entries of any other shape are left out."""
    out = []
    for entry in value if isinstance(value, list) else []:
        if isinstance(entry, dict):
            qid, where, detail = (_str(entry.get(k)) for k in ("question_id", "field", "detail"))
            if qid is not None and where is not None:
                out.append(FieldIssue(question_id=qid, field=where, detail=detail or ""))
    return out


def _strings(value: object) -> list[str]:
    return [v for v in value if isinstance(v, str)] if isinstance(value, list) else []


def _paper_import(run: ImportRun, note_code: str) -> PaperImport:
    """This paper's entry in one run's report (the last one, if a report lists it twice)."""
    report = _report(run)
    entries = report.get("sets")
    found = None
    for entry in entries if isinstance(entries, list) else []:
        if isinstance(entry, dict) and entry.get("note_code") == note_code:
            found = _set_result(entry)
    gone = next((w for w in _withdrawn(report) if w.note_code == note_code), None)
    return PaperImport(run=_run_item(run), set=found, withdrawn=gone)


def _course(course: Course, live: dict[str, int], hidden: dict[str, int], held: dict[str, int]) -> AdminCourse:
    return AdminCourse(
        id=course.id,
        title=AdminLabel(en=course.title_en, bn=course.title_bn),
        university_code=course.university_code,
        unit_code=course.unit_code,
        language=course.language,
        is_demo=course.is_demo,
        is_active=course.is_active,
        papers_live=live.get(course.id, 0),
        papers_hidden=hidden.get(course.id, 0),
        held_questions=held.get(course.id, 0),
    )


class ContentService:
    def __init__(self, session: AsyncSession, ranked: RankedSets) -> None:
        self._session = session
        self._ranked = ranked

    async def courses(self) -> AdminCourseList:
        s = self._session
        live, hidden = await repo.papers_by_course(s)
        held = await repo.held_by_course(s)
        return AdminCourseList(items=[_course(c, live, hidden, held) for c in await repo.all_courses(s)])

    async def course(self, course_id: str) -> AdminCourseDetail:
        s = self._session
        found = await repo.course(s, course_id)
        if found is None:
            raise CourseNotFoundError("No course has this id.", {"course_id": course_id})
        live, hidden = await repo.papers_by_course(s, course_id)
        held = await repo.held_by_course(s, course_id)
        papers = await repo.course_papers(s, course_id)
        codes = [p.note_code for p in papers]
        visible = await repo.visible_codes(s, course_id)
        ranked = await ranked_among(s, self._ranked, codes)
        rows = await repo.releases(s, codes)
        marks = await repo.held_and_bonus(s, [r.id for r in rows])
        by_set: dict[str, list[AdminRelease]] = {c: [] for c in codes}
        current = {p.note_code: p.current_release for p in papers}
        for r in rows:
            held_nums, bonus = marks.get(r.id, ([], 0))
            by_set[r.note_code].append(
                AdminRelease(
                    release=r.release,
                    current=current.get(r.note_code) == r.release,
                    imported_at=r.imported_at,
                    total_questions=r.total_questions,
                    duration_min=r.duration_min,
                    negative_marking=format(r.negative_marking, "f"),
                    held=len(held_nums),
                    bonus=bonus,
                    held_nums=held_nums,
                )
            )
        return AdminCourseDetail(
            course=_course(found, live, hidden, held),
            papers=[
                AdminPaper(
                    note_code=p.note_code,
                    academic_year=p.academic_year,
                    set_label=p.set_label,
                    twin_note_code=p.twin_note_code,
                    status=p.status,
                    visible=p.note_code in visible,
                    ranked=p.note_code in ranked,
                    releases=by_set[p.note_code],
                )
                for p in papers
            ],
        )

    async def import_runs(self, page: int, per_page: int) -> ImportRunPage:
        runs, total = await repo.import_runs(self._session, offset=(page - 1) * per_page, limit=per_page)
        running = await repo.import_running(self._session)
        return ImportRunPage(
            items=[_run_item(r) for r in runs], page=page, per_page=per_page, total=total, import_running=running
        )

    async def import_run_item(self, run_id: uuid.UUID) -> ImportRunItem:
        run = await repo.import_run(self._session, run_id)
        if run is None:
            raise ImportRunNotFoundError("No import run has this id.", {"run_id": str(run_id)})
        return _run_item(run)

    async def import_run(self, run_id: uuid.UUID) -> ImportRunDetail:
        run = await repo.import_run(self._session, run_id)
        if run is None:
            raise ImportRunNotFoundError("No import run has this id.", {"run_id": str(run_id)})
        report = _report(run)
        entries = report.get("sets")
        sets = [_set_result(e) for e in entries if isinstance(e, dict)] if isinstance(entries, list) else []
        return ImportRunDetail(
            run=_run_item(run),
            sets=[x for x in sets if x is not None],
            withdrawn=_withdrawn(report),
            error=_str(report.get("error")),
            import_running=await repo.import_running(self._session),
            withdrawal_error=_str(report.get("withdrawal_refused")),
        )

    async def paper_imports(self, note_code: str, page: int, per_page: int) -> PaperImportPage:
        runs, total = await repo.runs_with_set(self._session, note_code, offset=(page - 1) * per_page, limit=per_page)
        return PaperImportPage(
            note_code=note_code,
            items=[_paper_import(r, note_code) for r in runs],
            page=page,
            per_page=per_page,
            total=total,
        )

    async def ranked(self) -> RankedList:
        listed = sorted(self._ranked.sets)
        stored = await repo.sets_named(self._session, listed)
        named_by = await repo.sets_twinned_to(self._session, listed)  # the link stored on the twin's side
        linked = {c: s.twin_note_code for c, s in stored.items() if s.twin_note_code is not None}
        twins = await repo.sets_named(self._session, set(linked.values()))
        items = []
        for code in listed:
            found = stored.get(code)
            twin = twins.get(linked[code]) if code in linked else named_by.get(code)
            items.append(
                RankedPaper(
                    note_code=code,
                    stored=found is not None,
                    course_id=found.course_id if found else None,
                    status=found.status if found else None,
                    twin_note_code=linked.get(code) or (twin.note_code if twin else None),
                    twin_stored=twin is not None,
                    twin_status=twin.status if twin else None,
                )
            )
        return RankedList(
            source=RANKED_SOURCE, grace_hours=int(self._ranked.grace.total_seconds() // 3600), items=items
        )


def get_content_service(request: Request, session: SessionDep) -> ContentService:
    ranked: RankedSets = request.app.state.ranked_sets
    return ContentService(session, ranked)


ContentServiceDep = Annotated[ContentService, Depends(get_content_service)]
