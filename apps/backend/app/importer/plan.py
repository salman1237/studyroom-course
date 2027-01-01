"""Which sets an import run handles, and the course and twin of each (docs/Content_Pipeline.md §4, FR-2.4, FR-10.7).

`import --demo` / note codes: the sets of `content/catalog/demo_sets.json`, with the course and twin written there.

`import --all`: every PUBLISHED set of the catalogue. Each page is fetched and checked first; its language
(`language_primary`) must agree with the catalogue's `edition_version`. Then each set gets
- its course: the demo course from demo_sets.json for a demo set, otherwise the course of its target, id
  `<university>-<unit>-<language>` (`JU-A-bn`). A demo course with that id is used as it is (title, demo flag);
  a new target becomes a new course titled from content/catalog/course_titles.json (Q-24, ASSUMED);
- its twin: from demo_sets.json for a demo set; otherwise the other-language version of the same paper, when the
  catalogue has exactly one Bangla and one English PUBLISHED set (by `edition_version`) of the same university, unit,
  year and set label. From the catalogue alone, so links are stable and run both ways; a twin that failed to import is
  not served, and the API then reports none (D-024).
A set whose page fails, or a PUBLISHED entry the catalogue parser rejects, is reported as failed; the others go on.
A release that is already stored keeps the twin it was stored with (`keep_stored_twin`, see run.py): a release is
immutable (D-021), and an English version published later must not make its Bangla twin fail every night.
"""

import json
import re
import unicodedata
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path
from typing import Literal, Self

from pydantic import BaseModel, ConfigDict, model_validator

from app.importer.bundle import BundleError, unit_code
from app.importer.catalog import Catalog, CatalogError, CatalogNote
from app.importer.demo import CourseSpec, DemoSets, Title
from app.importer.exam_html import ExamParseError, ExamSet, fetch_exam_page, parse_exam_html
from app.importer.fetch import Fetcher, FetchError
from app.importer.file_papers import StoredPaper, course_of
from app.importer.paths import course_titles_file

COURSE_ID = re.compile(r"[A-Za-z0-9_\-]+")  # what the app accepts (apps/mobile/lib/core/api/course_api.dart)


class CourseTitlesError(ValueError):
    pass


class _TitleTemplates(BaseModel):
    model_config = ConfigDict(extra="ignore", frozen=True)  # ignores the "$note" comment key

    title: Title
    language: dict[Literal["bn", "en"], Title]

    @model_validator(mode="after")
    def _complete(self) -> Self:
        if set(self.language) != {"bn", "en"}:
            raise ValueError("language needs both bn and en")
        sample = {"university": "X", "university_bn": "X", "unit": "A", "language": "X"}
        self.title.en.format(**sample)
        self.title.bn.format(**sample)
        return self


class CourseTitles:
    """Titles of derived courses, from `content/catalog/course_titles.json` (Rule C1: no Bangla in code)."""

    def __init__(self, templates: _TitleTemplates) -> None:
        self._t = templates

    def title(self, university: str, university_bn: str, unit: str, language: Literal["bn", "en"]) -> Title:
        name = self._t.language[language]
        values = {"university": university, "university_bn": university_bn, "unit": unit}
        return Title(
            en=self._t.title.en.format(**values, language=name.en),
            bn=unicodedata.normalize("NFC", self._t.title.bn.format(**values, language=name.bn)),
        )

    @classmethod
    def load(cls, path: Path | None = None) -> Self:
        path = path or course_titles_file()
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            return cls(_TitleTemplates.model_validate(data))
        except (OSError, ValueError, KeyError, IndexError) as exc:  # ValidationError, JSON and format errors
            raise CourseTitlesError(
                f"ERROR  {path.name}: {type(exc).__name__}: {str(exc).splitlines()[0] if str(exc) else ''}\n"
                "WHY    import --all titles the courses it creates for new targets from this file.\n"
                "FIX    Fix the file: title.en/bn with {university}, {university_bn}, {unit}, {language}, and a "
                "name for bn and en under language."
            ) from None


# Why a set wasn't imported (run.py SetResult.error_kind; the admin console splits refused from failed, F082).
ErrorKind = Literal["content", "fetch", "store", "file", "bug"]


@dataclass(frozen=True)
class PlannedSet:
    note_code: str
    course: CourseSpec | None = None  # None only when `error` is set
    twin_note_code: str | None = None
    html: str | None = None  # the page, when the plan already fetched it (`--all`)
    keep_stored_twin: bool = False
    error: str | None = None  # the set failed while planning; it is reported, never built
    error_kind: ErrorKind | None = None  # with `error`: `fetch` when the page couldn't be fetched, else `content`
    from_file: bool = False  # one of our own file's papers (F115): never withdrawn for not being in the catalogue
    paper: StoredPaper | None = None  # its bundle, already built


def plan_demo(demo: DemoSets, note_codes: list[str]) -> list[PlannedSet]:
    """The demo sets to import (all, or the named ones), each with its course and twin from demo_sets.json."""
    return [
        PlannedSet(note_code=s.note_code, course=demo.course(s.course_id), twin_note_code=s.twin_note_code)
        for s in demo.select(note_codes)
    ]


def derived_course(note: CatalogNote, exam: ExamSet, unit: str, titles: CourseTitles) -> CourseSpec:
    """The course of a target no demo course covers (Q-24): `DU Unit-A, Bangla version`. The Bangla title is NFC:
    the sets spell the same university name with different code points."""
    language = exam.language_primary
    return CourseSpec(
        id=f"{note.university_code}-{unit}-{language}",
        university_code=note.university_code,
        unit_code=unit,
        language=language,
        title=titles.title(note.university_code, exam.university_bn, unit, language),
        is_demo=False,
    )


@dataclass(frozen=True)
class _Fetched:
    note: CatalogNote
    html: str
    exam: ExamSet
    unit: str


def _unit_error(note: CatalogNote, exc: ValueError) -> str:
    return (
        f"ERROR  {note.note_code}: {exc}\n"
        "WHY    A set's course and twin come from its unit; a catalogue entry that disagrees with its note code "
        "could put the set in the wrong course.\n"
        "FIX    Report the entry to the question bank team; the set is imported once the catalogue is consistent."
    )


def edition_language(note: CatalogNote) -> Literal["bn", "en"] | None:
    """The language the catalogue's `edition_version` names ("Bangla-Version", "English-Version"), if any."""
    edition = (note.edition_version or "").casefold()
    if edition.startswith("bangla"):
        return "bn"
    if edition.startswith("english"):
        return "en"
    return None


def catalogue_twins(catalog: Catalog) -> dict[str, str]:
    """note_code -> its other-language version: a paper (university, unit, year, set label) with exactly one Bangla and
    one English PUBLISHED set. From the catalogue alone, so a link is stable and runs both ways whichever sets import;
    the API reports a twin that is not served as none (D-024)."""
    papers: dict[tuple[str, str, str, str | None], dict[str, list[str]]] = defaultdict(lambda: defaultdict(list))
    for note in catalog.published():
        language = edition_language(note)
        try:
            unit = unit_code(note)
        except ValueError:
            continue
        if language is not None:
            papers[(note.university_code, unit, note.academic_year, note.set_label)][language].append(note.note_code)
    twins: dict[str, str] = {}
    for versions in papers.values():
        if len(versions["bn"]) == 1 and len(versions["en"]) == 1:
            bn, en = versions["bn"][0], versions["en"][0]
            twins[bn], twins[en] = en, bn
    return twins


def _language_error(note: CatalogNote, edition: str, page: str) -> str:
    return (
        f"ERROR  {note.note_code}: the catalogue says {note.edition_version} but the page's language is {page}\n"
        "WHY    The set's course (Bangla or English version) and its twin come from its language; with two answers "
        "the set could land in the wrong course.\n"
        "FIX    Report it to the question bank team; the set is imported once the catalogue and the page agree."
    )


def _invalid_error(code: str, reason: str) -> str:
    return (
        f"ERROR  {code}: the catalogue lists it as PUBLISHED but its entry is invalid: {reason}\n"
        "WHY    import --all imports every published set; one the importer cannot read must not go missing silently.\n"
        "FIX    Report the entry to the question bank team; the set is imported once its entry is valid."
    )


def _course_id_error(code: str, course_id: str) -> str:
    return (
        f"ERROR  {code}: its course id {course_id!r} has characters the app does not accept\n"
        "WHY    Course ids are used in URLs; the app opens only letters, digits, '_' and '-'.\n"
        "FIX    Ask the question bank team about the university or unit code, or add the course to "
        "content/catalog/demo_sets.json with a valid id."
    )


def plan_all(
    fetcher: Fetcher,
    catalog: Catalog,
    demo: DemoSets,
    titles: CourseTitles | None = None,
    papers: dict[str, StoredPaper | str] | None = None,
) -> list[PlannedSet]:
    """Every PUBLISHED set in catalogue order, fetched and checked, with its course and twin; then `papers`, the ones of
    our own file (F115): the built paper, or why it can't be used."""
    titles = titles or CourseTitles.load()
    demo_sets = {s.note_code: s for s in demo.sets}
    demo_courses = {c.id: c for c in demo.courses}
    planned: dict[str, PlannedSet] = {}
    fetched: list[_Fetched] = []
    for note in catalog.published():
        try:
            html = fetch_exam_page(fetcher, note)
            exam = parse_exam_html(html, note)
        except (CatalogError, FetchError, ExamParseError, BundleError) as exc:
            kind: ErrorKind = "fetch" if isinstance(exc, FetchError) else "content"
            planned[note.note_code] = PlannedSet(note_code=note.note_code, error=str(exc), error_kind=kind)
            continue
        try:
            unit = unit_code(note)
        except ValueError as exc:
            planned[note.note_code] = PlannedSet(
                note_code=note.note_code, error=_unit_error(note, exc), error_kind="content"
            )
            continue
        edition = edition_language(note)
        if edition is not None and edition != exam.language_primary:
            planned[note.note_code] = PlannedSet(
                note_code=note.note_code,
                error=_language_error(note, edition, exam.language_primary),
                error_kind="content",
            )
            continue
        fetched.append(_Fetched(note, html, exam, unit))

    twins = catalogue_twins(catalog)

    courses: dict[str, CourseSpec] = dict(demo_courses)
    for item in fetched:
        code = item.note.note_code
        demo_set = demo_sets.get(code)
        if demo_set is not None:
            planned[code] = PlannedSet(
                note_code=code,
                course=demo.course(demo_set.course_id),
                twin_note_code=demo_set.twin_note_code,
                html=item.html,
            )
            continue
        course = derived_course(item.note, item.exam, item.unit, titles)
        if not COURSE_ID.fullmatch(course.id):
            planned[code] = PlannedSet(note_code=code, error=_course_id_error(code, course.id), error_kind="content")
            continue
        course = courses.setdefault(course.id, course)  # a demo course, or the first set's title for a new one
        planned[code] = PlannedSet(
            note_code=code, course=course, twin_note_code=twins.get(code), html=item.html, keep_stored_twin=True
        )
    listed_invalid = [
        PlannedSet(note_code=code, error=_invalid_error(code, catalog.invalid[code]), error_kind="content")
        for code in sorted(catalog.invalid_published)
    ]
    from_file = []
    for code, paper in (papers or {}).items():
        if isinstance(paper, str):
            from_file.append(PlannedSet(note_code=code, error=paper, error_kind="file", from_file=True))
            continue
        course = course_of(paper)
        course = courses.setdefault(course.id, course)
        from_file.append(PlannedSet(note_code=code, course=course, from_file=True, paper=paper))
    return [planned[note.note_code] for note in catalog.published()] + listed_invalid + from_file
