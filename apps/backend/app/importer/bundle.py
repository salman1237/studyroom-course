"""Build the question-set bundle the app downloads (FR-10.5, docs/Content_Pipeline.md §3 and §4 steps 4-6, D-020).

Input: the checked `ExamSet` (exam_html.py), the raw EXAM JSON it came from (for `source_hash`; checked to be the same
set), its catalogue note, the subject map, and the other-language twin (the caller reads it from
`content/catalog/demo_sets.json`, F015). Output: a `Bundle` that mirrors `content/catalog/bundle.schema.json` (the test
suite validates every built bundle against that file) plus a report of what the import must show: fields whose maths
fell back (`latex_ok: false`) and HTML that was removed.

Content is never changed (Rule A1): text, option order and answer letters are carried over; maths becomes `<tex>`;
the HTML is reduced to the bundle subset with its text kept. A removal that could change what a student sees
(html_clean `lossy`) refuses the whole set. Only lookup keys (subjects) are normalised.
"""

import datetime
import hashlib
import json
import re
from dataclasses import dataclass, field
from typing import Any, Literal, Self

from pydantic import BaseModel, ConfigDict, Field, StrictBool, model_validator

from app.importer.catalog import CatalogNote
from app.importer.exam_html import Choice, ExamQuestion, ExamSet, with_old_format_defaults
from app.importer.html_clean import clean_html, visible_text
from app.importer.mathml import convert_math_in_html
from app.importer.subjects import SubjectMap, UnknownSubjectError

SCHEMA_ID = "studyroom.bundle/1"
NOTE_CODE = r"^[A-Z]{2,6}_[A-Z]{1,4}_[0-9]{4}-[0-9]{2}(_[A-Z0-9]+)*$"  # ASCII digits only (no Bangla digits)
RELEASE = r"^v[0-9]+(-[0-9]{4}-[0-9]{2}-[0-9]{2})?$"
_MONTHS = {"Jan": 1, "Feb": 2, "Mar": 3, "Apr": 4, "May": 5, "Jun": 6,
           "Jul": 7, "Aug": 8, "Sep": 9, "Oct": 10, "Nov": 11, "Dec": 12}  # fmt: skip
_RELEASE_VERSION = re.compile(r"v([0-9]+)(?:\s*\(([0-9]{1,2}) ([A-Z][a-z]{2}) ([0-9]{4})\))?", re.ASCII)
_SOURCE_MARKUP = re.compile(r"<\s*/?\s*(?:tex|mathml)\b", re.I)  # only the converter may write these
_SOURCE_MATHS = re.compile(r"<math\b.*?</math\s*>", re.S | re.I)
_BUNDLE_MATHS = re.compile(r"<tex\b[^>]*>.*?</tex>|<mathml>.*?</mathml>", re.S)


class BundleError(ValueError):
    pass


def _error(note_code: str, why: str, fix: str) -> BundleError:
    return BundleError(f"ERROR  {note_code}: bundle not built\nWHY    {why}\nFIX    {fix}")


# --- the bundle (mirrors content/catalog/bundle.schema.json) -------------------------------------------------------


class _Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)


class Label(_Strict):
    en: str
    bn: str


class CodedLabel(_Strict):
    code: str = Field(min_length=1)
    en: str
    bn: str


class Rich(_Strict):
    html: str
    latex_ok: StrictBool


class Options(_Strict):
    A: Rich
    B: Rich
    C: Rich
    D: Rich
    E: Rich | None = None  # F105: only on a five-option question; absent from the JSON otherwise


class BundleQuestion(_Strict):
    id: str = Field(min_length=1)
    num: int = Field(ge=1)
    subject: str = Field(min_length=1)
    stem: Rich
    options: Options
    answer: Choice | None  # null only on a held or bonus question (D-018)
    explanation: Rich | None
    svg: str | None
    held: StrictBool
    bonus_reason: str | None
    # F104: every right option when the key names several (`answer` among them); absent from the JSON otherwise, so a
    # one-key question is written exactly as before (stored releases are immutable)
    accepted: list[Choice] | None = None

    @model_validator(mode="after")
    def _null_answer_only_when_held_or_bonus(self) -> Self:
        if self.answer is None and not self.held and self.bonus_reason is None:
            raise ValueError(f"{self.id}: answer is null but the question is neither held nor bonus")
        return self

    @model_validator(mode="after")
    def _accepted_is_several_distinct_options_with_the_answer(self) -> Self:
        if self.accepted is not None and (
            len(self.accepted) < 2 or len(set(self.accepted)) != len(self.accepted) or self.answer not in self.accepted
        ):
            raise ValueError(f"{self.id}: accepted must list two or more distinct options including the answer")
        return self

    @model_validator(mode="after")
    def _key_is_one_of_its_options(self) -> Self:
        if "E" in ((self.answer,) if self.answer else ()) + tuple(self.accepted or ()) and self.options.E is None:
            raise ValueError(f"{self.id}: the key names E but the question has no option E (F105)")
        return self


class Bundle(_Strict):
    schema_: Literal["studyroom.bundle/1"] = Field(alias="schema", serialization_alias="schema")
    note_code: str = Field(pattern=NOTE_CODE)
    release: str = Field(pattern=RELEASE)
    source_hash: str = Field(pattern=r"^sha256:[0-9a-f]{64}$")
    university: CodedLabel
    unit: CodedLabel
    academic_year: Label
    set_label: str | None
    language: Literal["bn", "en"]
    twin_note_code: str | None = Field(pattern=NOTE_CODE)
    duration_min: int = Field(ge=1, le=300)
    negative_marking: float = Field(ge=0, le=1)
    source: Label
    subjects: list[str] = Field(min_length=1)
    questions: list[BundleQuestion] = Field(min_length=1)

    @model_validator(mode="after")
    def _consistent(self) -> Self:
        if len(set(self.subjects)) != len(self.subjects):
            raise ValueError("subjects must be unique")
        ids = [q.id for q in self.questions]
        if len(set(ids)) != len(ids):
            raise ValueError("question ids must be unique")
        if [q.num for q in self.questions] != list(range(1, len(self.questions) + 1)):
            raise ValueError("question numbers must be 1..n in order")
        stray = {q.subject for q in self.questions} - set(self.subjects)
        if stray:
            raise ValueError(f"question subjects {sorted(stray)} are not in the bundle's subjects list")
        if self.twin_note_code == self.note_code:
            raise ValueError("a set cannot be its own twin")
        return self

    @property
    def file_name(self) -> str:
        return f"{self.note_code}@{self.release}.json"

    def to_json(self) -> str:
        """Pretty JSON, UTF-8, sorted keys (Content_Pipeline §4 step 8), ending in a newline."""
        data = self.model_dump(mode="json", by_alias=True)
        for question in data["questions"]:
            if question.get("accepted") is None:
                question.pop("accepted", None)  # F104: only a several-keys question carries it
            if question["options"].get("E") is None:
                question["options"].pop("E", None)  # F105: only a five-option question carries it
        return json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


# --- report --------------------------------------------------------------------------------------------------------


@dataclass
class FieldIssue:
    question_id: str
    field: str  # "stem", "option A", "explanation", "svg"
    detail: str


@dataclass
class BundleReport:
    questions: int = 0
    held: int = 0
    bonus: int = 0
    latex_fallbacks: list[FieldIssue] = field(default_factory=list)  # maths shown in simplified form
    html_removed: list[FieldIssue] = field(default_factory=list)  # tags/attributes the cleaner dropped or unwrapped
    notes: list[str] = field(default_factory=list)  # what the importer did to the page as a whole (F102)


@dataclass
class _Problems:
    """Found while building; any one refuses the set."""

    items: list[str] = field(default_factory=list)  # a lossy cleaning step
    maths_closed: list[str] = field(default_factory=list)  # fields whose maths was closed like a browser (F103)
    forged: list[str] = field(default_factory=list)  # <tex>/<mathml> already in the source


@dataclass
class BuiltBundle:
    bundle: Bundle
    report: BundleReport


# --- building ------------------------------------------------------------------------------------------------------


def release_slug(release_version: str) -> str:
    """The page's `release_version` as a file-name slug: "v2 (13 Dec 2026)" → "v2-2026-12-13", "v3" → "v3"."""
    match = _RELEASE_VERSION.fullmatch(release_version.strip())
    if not match or (match.group(3) and match.group(3) not in _MONTHS):
        raise ValueError(f"release_version {release_version!r} is not like 'v2 (13 Dec 2026)'")
    number, day, month, year = match.groups()
    if not day:
        return f"v{int(number)}"
    try:
        date = datetime.date(int(year), _MONTHS[month], int(day))
    except ValueError:
        raise ValueError(f"release_version {release_version!r} has an impossible date") from None
    return f"v{int(number)}-{date.isoformat()}"


def source_hash(raw_exam: dict[str, Any]) -> str:
    """sha256 of the EXAM object as canonical JSON (sorted keys, no spaces): the same content always gives the same
    hash, whatever whitespace the page uses, so an unchanged set re-imports as a no-op (§4 step 7)."""
    canonical = json.dumps(raw_exam, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return "sha256:" + hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def unit_code(note: CatalogNote) -> str:
    """The catalogue's `Unit_A` as `A`; it must match the unit part of the note code (DU_A_2025-26)."""
    code = note.unit_code.removeprefix("Unit_")
    expected = note.note_code.split("_")[1] if note.note_code.count("_") >= 2 else None
    if code != expected:
        raise ValueError(
            f"catalogue unit_code {note.unit_code!r} does not match the unit in note code {note.note_code!r}"
        )
    return code


def _cleaned(source: str, markup: str, question_id: str, where: str, report: BundleReport, problems: _Problems) -> str:
    """Clean `markup` (the source field, maths already converted) and check it against the untouched `source`."""
    if _SOURCE_MARKUP.search(source):
        problems.forged.append(f"{question_id} {where}")
    cleaned = clean_html(markup)
    if cleaned.removed:
        report.html_removed.append(FieldIssue(question_id, where, ", ".join(cleaned.removed)))
    problems.items += [f"{question_id} {where}: {item}" for item in cleaned.lossy]
    # Backstop independent of the cleaner's parser: the text a student reads must be the source's, maths aside.
    if visible_text(_SOURCE_MATHS.sub("", source)) != visible_text(_BUNDLE_MATHS.sub("", cleaned.html)):
        problems.items.append(f"{question_id} {where}: the visible text would change")
    return cleaned.html


def _rich(html_text: str, question_id: str, where: str, report: BundleReport, problems: _Problems) -> Rich:
    maths = convert_math_in_html(html_text)
    problems.maths_closed += [f"{question_id} {where}"] * maths.repaired
    for failure in maths.failures:
        report.latex_fallbacks.append(FieldIssue(question_id, where, failure))
    return Rich(html=_cleaned(html_text, maths.html, question_id, where, report, problems), latex_ok=maths.latex_ok)


def _question(q: ExamQuestion, subject_id: str, report: BundleReport, problems: _Problems) -> BundleQuestion:
    def rich(text: str, where: str) -> Rich:
        return _rich(text, q.id, where, report, problems)

    return BundleQuestion(
        id=q.id,
        num=q.num,
        subject=subject_id,
        stem=rich(q.q_html, "stem"),
        options=Options(**{k: rich(q.options[k], f"option {k}") for k in q.options}),
        answer=q.answer,
        explanation=None if q.explanation is None else rich(q.explanation, "explanation"),
        svg=None if q.svg is None else _cleaned(q.svg, q.svg, q.id, "svg", report, problems),
        held=q.held,
        bonus_reason=q.bonus_reason,
        accepted=list(q.accepted) or None,
    )


def build_bundle(
    exam: ExamSet,
    raw_exam: dict[str, Any],
    note: CatalogNote,
    subjects: SubjectMap,
    *,
    twin_note_code: str | None,
) -> BuiltBundle:
    """Build and check the bundle for one set. Raises BundleError (ERROR/WHY/FIX) or UnknownSubjectError."""
    code = exam.note_code
    if note.note_code != code or raw_exam.get("note_code") != code:
        why = f"the page, its EXAM JSON and the catalogue name different sets ({note.note_code})"
        raise _error(code, why, "Check that the page was fetched for this catalogue note; report it upstream.")
    checked_raw, old_format_notes = with_old_format_defaults(raw_exam, note)  # as parse_exam_html read it (F103)
    try:
        same_source = ExamSet.model_validate(checked_raw) == exam
    except ValueError:
        same_source = False
    if not same_source:  # source_hash must describe exactly the content that is built (F015 skips equal hashes)
        why = "the raw EXAM JSON is not the one the checked set was parsed from"
        raise _error(code, why, "Pass extract_exam_json() of the same page that parse_exam_html() checked.")
    try:
        release = release_slug(exam.release_version)
        unit = unit_code(note)
    except ValueError as exc:
        raise _error(
            code, str(exc), "Extend app/importer/bundle.py only after checking the new format by hand."
        ) from None

    report = BundleReport()
    page_order = [q.get("num") for q in raw_exam.get("questions", []) if isinstance(q, dict)]
    if page_order != [q.num for q in exam.questions]:
        report.notes.append("questions sorted by number: the page lists them out of order")
    report.notes += old_format_notes
    problems = _Problems()
    questions: list[BundleQuestion] = []
    subject_ids: list[str] = []
    try:
        for q in exam.questions:
            subject_id = subjects.subject_id(q.subject, context=f"{code} Q{q.num}")
            if subject_id not in subject_ids:
                subject_ids.append(subject_id)
            questions.append(_question(q, subject_id, report, problems))
            report.held += q.held
            report.bonus += q.bonus_reason is not None and not q.held
        report.questions = len(questions)
        bundle = Bundle(
            schema=SCHEMA_ID,
            note_code=code,
            release=release,
            source_hash=source_hash(raw_exam),
            university=CodedLabel(code=note.university_code, en=exam.university_en, bn=exam.university_bn),
            unit=CodedLabel(code=unit, en=exam.unit_display_en, bn=exam.unit_display_bn),
            academic_year=Label(en=exam.academic_year_en, bn=exam.academic_year_bn),
            set_label=note.set_label,
            language=exam.language_primary,
            twin_note_code=twin_note_code,
            duration_min=exam.duration_min,
            negative_marking=float(exam.negative_marking),
            source=Label(en=exam.source_en, bn=exam.source_bn),
            subjects=subject_ids,
            questions=questions,
        )
    except UnknownSubjectError:
        raise
    except ValueError as exc:  # pydantic.ValidationError is a ValueError
        fix = "Fix the importer (never the bundle); see content/catalog/bundle.schema.json."
        raise _error(code, f"the built bundle breaks the bundle schema: {exc}", fix) from None
    if problems.maths_closed:
        closed_fields = sorted(set(problems.maths_closed))
        listed = ", ".join(closed_fields[:10]) + (
            f", … {len(closed_fields) - 10} more" if len(closed_fields) > 10 else ""
        )
        report.notes.append(
            f"{len(problems.maths_closed)} formula(s) had elements left open before </math>, closed there as browsers "
            f"do: {listed}"
        )
    if problems.forged:
        fields = ", ".join(problems.forged)
        why = f"the source already contains <tex> or <mathml>, which only our maths converter may write ({fields})"
        fix = "Report these fields to the publications team; never pass such markup through (it bypasses D-019)."
        raise _error(code, why, fix)
    if problems.items:
        listed = "; ".join(problems.items[:15]) + (
            f"; … {len(problems.items) - 15} more" if len(problems.items) > 15 else ""
        )
        why = f"cleaning the HTML would change what a student sees ({listed})"
        fix = (
            "Look at these fields on the publications site. If the markup is harmless, add it to the harmless list "
            "in app/importer/html_clean.py with a test; otherwise report it to the publications team (Rule A1)."
        )
        raise _error(code, why, fix)
    return BuiltBundle(bundle=bundle, report=report)
