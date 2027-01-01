"""Past papers from Campus365's own file, which their site hasn't published (F115, D-089, docs/Content_Pipeline.md §12).

Two steps. `python -m app.importer papers --originals ZIP` builds each paper of content/catalog/file_papers.json from
its `questions.json` and `keys.json` into `content/file_papers/<note_code>@<release>.json`, which is committed like the
demo's bundles. Every `import --all` (the daily sync too) then stores those files beside the site's papers; the site's
own copy of a paper wins once it publishes one.

Content is never changed (Rule A1): words, option order and keys are the file's. A question's passage stands before its
stem. What a student couldn't read or answer fairly is shown but never scored, from a reviewed list
(content/catalog/not_scored.json); a doubt of the paper's makers that is on no list refuses the paper."""

import json
import re
import zipfile
from dataclasses import dataclass
from decimal import Decimal
from pathlib import Path
from typing import Any, Literal, Self

from pydantic import BaseModel, ConfigDict, Field, ValidationError

from app.importer.bank_content import UNDERLINED, from_text
from app.importer.bundle import (
    SCHEMA_ID,
    BuiltBundle,
    Bundle,
    BundleError,
    BundleQuestion,
    BundleReport,
    CodedLabel,
    Label,
    Options,
    Rich,
    load_not_scored,
    source_hash,
)
from app.importer.catalog import PUBLISHED, Catalog, University
from app.importer.demo import CourseSpec, Title
from app.importer.paths import file_papers_dir, file_papers_file
from app.importer.subjects import SubjectMap

_FOLDER = "_extracted_zips/"
_LANGUAGE: Literal["bn"] = "bn"
_MISSING = re.compile(r"\[\?\]|\?\]|\[\?")
# The makers' words for a place they couldn't read, or typed without being sure.
_DOUBT = re.compile(
    r"unreadable|partly readable|\bfaint\b|\bcut\b|blurred|not certain|identical|typed as|\bread as\b|best possible",
    re.I,
)
_UNDERLINED = re.compile(
    r"""Underlined (?:in print|word): ['"]([^'"]+)['"]|^['"]([^'"]+)['"] is underlined in print"""
    r"""|^Underlined (?:word|expression): ([^'".]+)\.$""",
    re.I,
)
# "underlined" in English, or in Bangla: rekha-jukto, nimnorekh, rekhankito (Rule C1: written as code points)
_ASKS_UNDERLINED = re.compile(
    r"underlined|italici[sz]ed|\u09b0\u09c7\u0996\u09be\u09af\u09c1\u0995\u09cd\u09a4|\u09a8\u09bf\u09ae\u09cd\u09a8\u09b0\u09c7\u0996"
    r"|\u09b0\u09c7\u0996\u09be\u0999\u09cd\u0995\u09bf\u09a4",
    re.I,
)
# How the makers begin a proof: how the key was checked, not why it is right.
_CHECKED = re.compile(r"^(?:Printed key|Book key|S\d(?:(?:,| and) S\d)*) and own solve agree: ")
# A proof that still speaks of their sources ("Book B", "S1 marks A") is a working note, not an explanation to read.
_WORKING_NOTE = re.compile(r"\bbook\b|\bS\d\b|own solve|\bblind\b|\bprinted\b|\breprint\b", re.I)


class FilePaperError(BundleError):
    pass


def _error(code: str, why: str, fix: str) -> FilePaperError:
    return FilePaperError(f"ERROR  {code}: paper not built from the file\nWHY    {why}\nFIX    {fix}")


class _Spec(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)


class PaperSpec(_Spec):
    university: str
    folder: str
    release: str  # a corrected paper gets the next one: a stored release is immutable
    unit: CodedLabel
    academic_year: str
    year_label: Label
    set_label: str | None
    duration_min: int = Field(ge=1, le=300)
    negative_marking: Decimal = Field(ge=0, le=1, decimal_places=2)
    mark_per_correct: Decimal | None = Field(gt=0, le=10, decimal_places=2)
    questions: int = Field(ge=1)
    rules_source: Label | None
    rules_url: str | None
    read_and_accepted: frozenset[int]
    # we hold these back although the file scores them: number → why its key is in doubt (content review)
    under_review: dict[int, str] = Field(default_factory=dict)
    no_explanation: frozenset[int] = frozenset()  # the makers' proof is wrong in a detail, or only a note to themselves
    source: Label | None = None  # its own source line, when the common one isn't true of it
    course_title: Label


class FilePapers(BaseModel):
    """content/catalog/file_papers.json."""

    model_config = ConfigDict(extra="ignore", frozen=True)

    universities: dict[str, Label]
    source: Label
    papers: dict[str, PaperSpec]

    @classmethod
    def load(cls, path: Path | None = None) -> Self:
        path = path or file_papers_file()
        try:
            papers = cls.model_validate_json(path.read_text(encoding="utf-8"))
        except (OSError, ValidationError) as exc:
            raise _error(
                path.name, f"{type(exc).__name__}: {exc}", "Fix the file; its $note says what each field is."
            ) from None
        for code, paper in papers.papers.items():
            if paper.university not in papers.universities:
                raise _error(code, f"no name for university {paper.university}", f"Add it to {path.name}.")
        return papers


@dataclass(frozen=True)
class StoredPaper:
    """One of our file's papers, as an import stores it."""

    bundle: Bundle
    academic_year: str
    university: University
    course_title: Label
    status: str = PUBLISHED


def _rich(text: str, where: str, code: str) -> Rich:
    made = from_text(text)
    if made is None:
        raise _error(
            code, f"{where}: its maths can't be drawn as written", "Keep the paper out, or extend bank_content.py."
        )
    return Rich(html=str(made["html"]), latex_ok=bool(made["latex_ok"]))


def _stem(question: dict[str, Any], passage: str | None, where: str, code: str) -> tuple[Rich, bool]:
    """The stem after its passage, and whether the word it calls underlined is marked (the file writes which word in its
    notes; it is marked only where the stem has it exactly once)."""
    text = str(question["stem"])
    marked = UNDERLINED.search(text) is not None  # "____" alone is a blank to fill
    for note in question.get("uncertain") or ():
        if (found := _UNDERLINED.search(note)) and not marked:
            words = found[1] or found[2] or found[3]
            if text.count(words) == 1:
                text, marked = text.replace(words, f"__{words}__"), True
    stem = _rich(text, where, code)
    if passage is not None:
        stem = Rich(html=f"<p>{_rich(passage, where, code).html}</p><p>{stem.html}</p>", latex_ok=stem.latex_ok)
    return stem, marked


def build_paper(
    code: str, spec: PaperSpec, papers: FilePapers, paper: dict[str, Any], keys: dict[str, Any], subjects: SubjectMap
) -> BuiltBundle:
    """One paper from its two files. Raises BundleError or UnknownSubjectError."""
    rows = {(k["subject"], k["question_number"]): k for k in keys["questions"]}
    questions = sorted(paper["questions"], key=lambda q: int(q["no"]))
    if [q["no"] for q in questions] != list(range(1, spec.questions + 1)) or len(rows) != len(keys["questions"]):
        raise _error(code, f"its questions aren't 1 to {spec.questions}, each once", "A mock needs the whole paper.")
    listed = spec.read_and_accepted | spec.no_explanation | set(spec.under_review)
    if unknown := sorted(n for n in listed if not 1 <= n <= spec.questions):
        fix = "Correct file_papers.json: a wrong number would leave the doubtful question scored."
        raise _error(code, f"its lists name {unknown}, which it doesn't have", fix)
    passages = {p["id"]: str(p["text"]) for p in paper.get("passages") or []}
    not_scored, _ = load_not_scored(code)
    report = BundleReport()
    built: list[BundleQuestion] = []
    order: list[str] = []
    doubts: list[int] = []
    for q in questions:
        num, qid, where = int(q["no"]), f"{code}-Q{int(q['no']):03d}", f"Q{q['no']}"
        row = rows.get((q["subject"], q["no"]))
        # the row repeats its question: a key that belongs to another one is never used
        if row is None or " ".join(str(row["question"]).split())[:20] != " ".join(str(q["stem"]).split())[:20]:
            raise _error(code, f"{where}: its key row is missing or names another question", "Check the two files.")
        answer = row["key"]
        held = row["status"] == "held" or num in spec.under_review
        if row["status"] not in ("verified", "changed", "held") or (not held and answer not in q["options"]):
            raise _error(
                code, f"{where}: no key that Campus365 checked ({row['status']})", "Keep the paper practice only."
            )
        accepted = sorted(row.get("accepted_keys") or ())
        reason = not_scored.get(qid)
        passage = passages[q["passage"]] if q.get("passage") else None
        stem, marked = _stem(q, passage, where, code)
        doubt = (
            any(_MISSING.search(t) for t in (str(q["stem"]), *q["options"].values()))
            or any(_DOUBT.search(note) for note in q.get("uncertain") or ())
            or bool(q.get("figure") or q.get("has_figure_or_formula_image"))
            or (_ASKS_UNDERLINED.search(str(q["stem"])) is not None and not marked)
        )
        if doubt and not held and reason is None and num not in spec.read_and_accepted:
            doubts.append(num)
        subject = subjects.subject_id(q["subject"], context=f"{code} {where}")
        if subject not in order:
            order.append(subject)
        proof = _CHECKED.sub("", str(row.get("proof_or_reason") or "")).strip()
        explains = bool(proof) and not held and num not in spec.no_explanation and _WORKING_NOTE.search(proof) is None
        built.append(
            BundleQuestion(
                id=qid,
                num=num,
                subject=subject,
                stem=stem,
                options=Options(**{k: _rich(str(t), f"{where} option {k}", code) for k, t in q["options"].items()}),
                answer=None if held else answer,
                explanation=_rich(proof, f"{where} explanation", code) if explains else None,
                svg=None,
                held=held,
                bonus_reason=None,
                accepted=accepted if len(accepted) > 1 and not held else None,
                not_scored=reason,
            )
        )
        report.held += held
    if doubts:
        raise _error(
            code,
            f"a word the makers weren't sure of, a figure or an underline is missing in {[f'Q{n}' for n in doubts]}",
            "Read each one: list it in not_scored.json, or in read_and_accepted when the right option is clear.",
        )
    report.questions = len(built)
    name = papers.universities[spec.university]
    line = spec.source or papers.source
    words = {
        lang: getattr(line, lang).format(
            university=getattr(name, lang), year=getattr(spec.year_label, lang), unit=getattr(spec.unit, lang)
        )
        for lang in ("en", "bn")
    }
    try:
        bundle = Bundle(
            schema=SCHEMA_ID,
            note_code=code,
            release=spec.release,
            source_hash=source_hash({"paper": paper, "keys": keys}),
            university=CodedLabel(code=spec.university, en=name.en, bn=name.bn),
            unit=spec.unit,
            academic_year=spec.year_label,
            set_label=spec.set_label,
            language=_LANGUAGE,
            twin_note_code=None,
            duration_min=spec.duration_min,
            negative_marking=float(spec.negative_marking),
            mark_per_correct=None if spec.mark_per_correct is None else float(spec.mark_per_correct),
            rules_source=spec.rules_source,
            source=Label(**words),
            subjects=order,
            questions=built,
        )
    except ValidationError as exc:
        raise _error(code, f"the built bundle breaks the bundle schema: {exc}", "Fix file_papers.py.") from None
    return BuiltBundle(bundle=bundle, report=report)


def build_papers(originals: Path, subjects: SubjectMap, papers: FilePapers | None = None) -> list[BuiltBundle]:
    """Every listed paper from the ZIP, read in memory; nothing in it is run or unpacked."""
    papers = papers or FilePapers.load()
    out = []
    try:
        with zipfile.ZipFile(originals) as archive:
            for code, spec in papers.papers.items():
                folder = f"{_FOLDER}{spec.folder}/"
                paper = json.loads(archive.read(folder + "questions.json"))
                keys = json.loads(archive.read(folder + "keys.json"))
                out.append(build_paper(code, spec, papers, paper, keys, subjects))
    except (OSError, zipfile.BadZipFile, KeyError, TypeError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise _error(
            originals.name,
            f"{type(exc).__name__}: {exc}",
            "Give gold_drive_publications_extracted_snapshot.zip as downloaded.",
        ) from exc
    return out


def stored_papers(
    catalog: Catalog, papers: FilePapers | None = None, folder: Path | None = None
) -> dict[str, StoredPaper | str]:
    """note_code → the committed paper, or why its file can't be used. A paper the site has published is left to it."""
    papers = papers or FilePapers.load()
    folder = folder or file_papers_dir()
    out: dict[str, StoredPaper | str] = {}
    for code, spec in papers.papers.items():
        note = catalog.notes.get(code)
        if code in catalog.invalid or (note is not None and note.is_published):
            continue  # only announced there (UPCOMING, IN_REVIEW): ours stays until theirs is out
        files = sorted(folder.glob(f"{code}@*.json"))
        try:
            if len(files) != 1:
                raise ValueError(f"{len(files)} files of it in {folder.name}/, not one")
            bundle = Bundle.model_validate_json(files[0].read_text(encoding="utf-8"))
            if bundle.note_code != code or files[0].name != bundle.file_name:
                raise ValueError(f"{files[0].name} holds {bundle.file_name}")
        except (OSError, ValueError) as exc:
            out[code] = str(
                _error(
                    code,
                    f"{type(exc).__name__}: {exc}",
                    "Build it again: python -m app.importer papers --originals ZIP.",
                )
            )
            continue
        name = papers.universities[spec.university]
        university = catalog.universities.get(spec.university) or University(
            university_code=spec.university, name_en=name.en, negative_marking_default=spec.negative_marking
        )
        out[code] = StoredPaper(
            bundle=bundle, academic_year=spec.academic_year, university=university, course_title=spec.course_title
        )
    return out


def course_of(paper: StoredPaper) -> CourseSpec:
    """The course of the paper's target. Its title names the group (RU's A is Humanities, DU's is Science)."""
    b = paper.bundle
    return CourseSpec(
        id=f"{b.university.code}-{b.unit.code}-{b.language}",
        university_code=b.university.code,
        unit_code=b.unit.code,
        language=b.language,
        title=Title(en=paper.course_title.en, bn=paper.course_title.bn),
        is_demo=False,
    )
