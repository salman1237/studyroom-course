"""The client's master SQL → the question bank tables (F110, D-084, docs/Content_Pipeline.md §11).

Every row of the file is stored as given. What the file claims is not taken on trust: a question is ready only when
none of the rules below finds a reason against it, and its answer counts as verified only when Campus365's own
publication gives it. When in doubt a question is kept back: a wrong key costs a student marks.
"""

import json
import re
import sqlite3
import tempfile
from collections import Counter, defaultdict
from collections.abc import Iterable, Iterator
from dataclasses import dataclass, field, replace
from itertools import combinations
from pathlib import Path
from typing import Any

from sqlalchemy import delete, func, insert, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.domain.sittings import Sitting, different_tests, shared_listings
from app.domain.stem_key import stem_key
from app.importer.bank_content import Rich, from_html, from_text, misprinted
from app.importer.originals import Original, Originals, OriginalsError, read_originals
from app.importer.paths import bank_same_tests_file
from app.importer.same_question import SameQuestion
from app.importer.web_labels import from_another_paper, of_another_unit
from app.modules.bank.models import BankAppearance, BankExam, BankQuestion, BankWritten
from app.modules.content.models import QuestionSet, QuestionSetRelease

# The file's subject codes → ours (content/catalog/subjects.json); the ones we have no subject for are `other`.
SUBJECTS = {
    "PHY": "physics", "CHE": "chemistry", "HMATH": "math", "MATH": "math", "BIO": "biology", "ENG": "english",
    "BAN": "bangla", "ICT": "ict", "GK": "gk", "GSCI": "general_science", "ACC": "accounting",
    "BOM": "business_org_management", "FIN": "finance_banking_insurance", "MKT": "production_management_marketing",
    "IQ": "analytical_ability", "ECON": "economics", "HIST": "other", "GEO": "other", "STAT": "other", "CIV": "other",
    "ISLM": "other", "SOC": "other", "PSY": "other", "LOG": "other", "JMS": "other", "PALI": "other", "OTH": "other",
}  # fmt: skip

LETTERS = ("A", "B", "C", "D")
LOOK_AT_PART = 0.15
_TABLES = (
    "exams", "subjects", "canonical_questions", "question_appearances", "written_questions", "question_media",
    "question_cross_checks",
)  # fmt: skip

# The cross-check of a key against the paper Campus365 itself published.
PUBLICATION = "gold_drive_publication"

# --- the picture or the text a question speaks of is not there
_FIGURE = re.compile(r"\[[^\]]*(?:graph|figure|image|diagram|picture)[^\]]*\]", re.IGNORECASE)
_SHOWN = re.compile(
    r"\b(?:figure|diagram|graph|picture|image|circuit|table|chart|map)s?\s+(?:below|above|given|shown)\b"
    r"|\b(?:in|from|on|as shown in|according to|of) the (?:\w+ )?(?:figure|diagram|graph|picture|circuit|chart)\b"
    r"|\b(?:following|given|adjacent|this) (?:figure|diagram|graph|picture|circuit|chart)\b",
    re.IGNORECASE,
)
_CONTEXT = re.compile(
    r"\bpassage\b|\bunderlined?\b|\bthe (?:above|following|given) (?:text|paragraph|poem|extract|stanza)\b"
    r"|\b(?:fill|blank)\b[^.?]{0,12}\(\d+\)|\baccording to the (?:author|text|writer|paragraph)\b"
    r"|\b(?:this|the) (?:extract|excerpt|paragraph)\b|\bthe author (?:suggests|implies|means|says|thinks|believes)\b"
    r"|\bin lines? \d+|\bthe author (?:mentions?|refers|suggested|mentioned)\b|\baccording to (?:the )?extract\b"
    r"|\b(?:in|of) (?:the|this) (?:poem|stanza)\b|\bitalici[sz]ed\b|\bitalics\b"
    r"|\bbold(?:-faced|ed)?\b (?:word|part|letter)"
    # Bangla: underlined; the passage above, of the passage (not an article of the constitution)
    r"|\u09a8\u09bf\u09ae\u09cd\u09a8\u09b0\u09c7\u0996"
    r"|\u0985\u09a8\u09c1\u099a\u09cd\u099b\u09c7\u09a6\u099f\u09bf"
    r"|\u0989\u09aa\u09b0\u09c7\u09b0 \u0985\u09a8\u09c1\u099a\u09cd\u099b\u09c7\u09a6",
    re.IGNORECASE,
)
_UNREADABLE = re.compile(r"\[\s*\?+\s*\]|\ufffd")

# --- maths that no longer reads as printed
# Maths between dollar signs is LaTeX the app can draw; LaTeX without them would be shown as code.
_LATEX = re.compile(r"\$[^$]*\$")
_BARE_LATEX = re.compile(r"\\[A-Za-z]+|[A-Za-z0-9)}][_^][{A-Za-z0-9(+-]|\$|[{}]")
# "C 6 12", "1 3", "x 2": a number on its own right after a letter, a number or a bracket was printed above or below it
_LOST_SCRIPT = re.compile(r"(?:(?<![^\W_])([A-Za-z\u0370-\u03ff]{1,2}|\d{1,4})|[)}])[ \u00a0]+\d{1,3}(?![^\W_])")
_SPLIT_DECIMAL = re.compile(r"\d \. \d|(?:^|\s)\^(?:\s|$)|(?:^|\s)[A-Za-z] \u2192 =")
# "k m s -1", "a b x": one word or product printed as separate letters
_SPACED_LETTERS = re.compile(r"(?<![^\W_])[A-Za-z\u0370-\u03ff] [B-HJ-Zb-hj-z\u0370-\u03ff](?![^\W_])")
# "m s-1" printed with a raised -1: a unit, a space, a minus and a digit
_LOST_POWER = re.compile(r"(?<![^\W_])(?:s|m|L|T|K|g|kg|mol|cm|km|N|J|V|Pa|M) [-\u2212] ?\d(?![^\W_])")
# "4.13x1016", "1.4x10-7", "ms-1", "3t3 + 5t2": a power printed on the line, glued to its number or unit
_GLUED_POWER = re.compile(
    r"[x\u00d7*]\s?10\s?[-\u2212\u2013]?\d"
    r"|(?<![^\W_])(?:\d+ ?)?(?:k|c|m)?(?:s|m|g|K|N|J|Pa|mol|rad|L|C|V|A)[-\u2212\u2013][1-4](?!\d)"
    r"|(?<![A-Za-z])[a-z]\d(?!\d)\s*[-+=\u2212\u2013)/]|[-+=\u2212\u2013(]\s*\d*[a-z]\d(?![\w.])"
)
_ONLY_POWER = re.compile(r"\s*(?:[\d.]+\s*[x\u00d7]\s*)?10 ?[-\u2212] ?\d{1,2}(?:\s*[A-Za-z]{1,3})?\s*")
# "1 x", "2 a": a fraction or a product whose sign is gone (not a unit)
_LOST_BAR = re.compile(r"(?<![^\W_])\d+ [abnpqrtuxyz\u03b8\u03bb\u03c0](?![^\W_])")
# short English words that may stand before a number
_WORDS = frozenset({
    "a", "an", "as", "at", "be", "by", "do", "go", "he", "if", "in", "is", "it", "me", "my", "no", "of", "oh", "on",
    "or", "pm", "am", "so", "to", "up", "us", "we", "vs", "nd", "rd", "st", "th",
})  # fmt: skip
_LONG_WORD = re.compile(r"[^\W\d_]{3,}")
_SCIENCES = frozenset({"PHY", "CHE", "HMATH", "MATH", "STAT", "IQ"})

# --- explanations that are the makers' own notes, not words for a student
_NOTES = re.compile(
    r"\bkeys\.json\b|\bstem fetched\b|\bSatt page\b|\bthe sheet\b|\bBook [A-Z]\b|\bown solve\b|\bblind solve"
    r"|\bprinted key\b|\bheld review\b|\bcheckbox\b|\bS1\b|\bJ[12]\b|\bsolver\b|\bOCR\b"
    r"|\bagree[sd]?\b",
    re.IGNORECASE,
)
# ... and what they say about the key: two options are right, or none is
_SEVERAL_KEYS = re.compile(
    r"\bprinted key\W+[A-E]\s*(?:,|/|&|and)\s*[A-E]\b|^\W*bonus\*?\s*:|\btwo (?:right|correct)\b"
    r"|\b(?:is|are) (?:also|equally) (?:right|correct)\b"
    r"|\b(?:right|correct|valid|true) (?:too|as well)\b|\balso (?:right|correct)\b"
    r"|\b[A-E]\b.{0,12}\band [A-E]\b.{0,12}\bare both\b|\bans\w*\W+[A-E]\s*(?:&|and|,)\s*[A-E]\b"
    r"|\bboth\W+[A-E]\W+(?:and|&)\W+[A-E] (?:are|is|were)\b|\bnot among the options\b|\bno (?:right|correct) option\b",
    re.IGNORECASE,
)
# ... and where the key came from when Campus365's own paper didn't give it
_KEY_FROM_ELSEWHERE = re.compile(
    r"verified_\dsrc|drive_satt|avijatra|satt\s?academy|archive|option-set match"
    r"|matched exact option|source key|real_mcq|cross-check db",
    re.IGNORECASE,
)

# A paper whose sections number their questions alike must not give them the same keys: by chance a quarter are equal.
_MISJOINED_PAIRS = 5
_MISJOINED_SHARE = 0.6


# Read by eye in the review of 2026-12-31 and wrong in a way no rule can see: both options right, or another one.
_KEPT_BACK = frozenset({
    "C365-ADM-000944", "C365-ADM-001613", "C365-ADM-004939", "C365-ADM-005094", "C365-ADM-005781", "C365-ADM-010430",
    "C365-ADM-014927", "C365-ADM-016731", "C365-ADM-050280",
    # 2027-01-02, from a sample of the archive before 2015: six wrong, four doubtful or with no single right option
    # (F124, D-096)
    "C365-ADM-027649", "C365-ADM-027782", "C365-ADM-030741", "C365-ADM-034304", "C365-ADM-039943", "C365-ADM-043520",
    "C365-ADM-043962", "C365-ADM-047461", "C365-ADM-049378", "C365-ADM-050964",
})  # fmt: skip

# In view since 2026-12-31, and the archive adds an older paper whose maths was MathML: read and solved by hand on
# 2027-01-02, nothing is lost in their options and every key is right (F124, D-096). The other rules still hold for
# them.
_READ_WHOLE = frozenset({
    "C365-ADM-019193", "C365-ADM-019202", "C365-ADM-019228", "C365-ADM-020151", "C365-ADM-027191", "C365-ADM-029409",
    "C365-ADM-029434", "C365-ADM-031298", "C365-ADM-033492", "C365-ADM-033514", "C365-ADM-035091", "C365-ADM-041765",
    "C365-ADM-044651", "C365-ADM-045957",
})  # fmt: skip


class BankFileError(ValueError):
    """The file can't be read as the master SQL."""


@dataclass(frozen=True)
class OurQuestion:
    """The same question in one of our papers' current releases."""

    options: frozenset[str]
    answer: str | None
    held: bool


@dataclass
class BankRows:
    exams: list[dict[str, Any]] = field(default_factory=list)
    questions: list[dict[str, Any]] = field(default_factory=list)
    appearances: list[dict[str, Any]] = field(default_factory=list)
    written: list[dict[str, Any]] = field(default_factory=list)
    misjoined: list[str] = field(default_factory=list)
    # listings that are one test under two names, by the questions they share (F120)
    one_test: dict[frozenset[Sitting], int] = field(default_factory=dict)
    # and the ones that share less: a human may find a second name or a mixed list there
    look_at: dict[frozenset[Sitting], int] = field(default_factory=dict)

    def summary(self) -> str:
        ready = Counter(q["verified"] for q in self.questions if not q["problems"])
        restored = sum(q["restored_from"] is not None and not q["problems"] for q in self.questions)
        why = Counter(p for q in self.questions for p in q["problems"])
        times = Counter(
            "repeated" if q["times_asked"] >= 2 else "once" if q["times_asked"] else "not known"
            for q in self.questions
            if not q["problems"]
        )
        lines = [
            f"papers {len(self.exams)}, questions {len(self.questions)}, appearances {len(self.appearances)}, "
            f"written {len(self.written)}",
            f"ready: {ready[True]} with Campus365's own answer, {ready[False]} whose answer is not verified",
            f"ready from their original papers: {restored}",
            f"already in our papers: {sum(q['in_papers'] for q in self.questions)}",
            "stored but not ready: " + ", ".join(f"{k} {n}" for k, n in why.most_common()),
            f"papers whose keys belong to other questions: {', '.join(self.misjoined) or 'none'}",
            f"ready by the number of tests they came in: repeated {times['repeated']}, once {times['once']}, "
            f"not known {times['not known']}",
            f"appearances without a tag: {sum(not a['tagged'] for a in self.appearances)} (another question with the "
            "same stem, or a second name of the same test)",
            f"listings taken as one test by the questions they share ({len(self.one_test)}; look at new ones):",
            *_pairs(self.one_test, " = "),
            f"listings that share a smaller part, still counted as different tests ({len(self.look_at)}):",
            *_pairs(self.look_at, " ? "),
        ]
        return "\n".join(lines) + "\n"


def _pairs(pairs: dict[frozenset[Sitting], int], sign: str) -> list[str]:
    return sorted(f"  {sign.join(sorted(' '.join(test) for test in pair))}: {n}" for pair, n in pairs.items())


def flattened(text: str) -> bool:
    """Whether [text] has maths that no longer reads as printed: its layout is lost ("1 3" for a third, "x 2" for a
    square, "k m s -1") or it is LaTeX code without its dollar signs."""
    plain = _LATEX.sub(" ; ", text)
    if any(p.search(plain) for p in (_BARE_LATEX, _SPLIT_DECIMAL, _SPACED_LETTERS, _LOST_POWER, _LOST_BAR)):
        return True
    return any((m.group(1) or "").lower() not in _WORDS for m in _LOST_SCRIPT.finditer(plain))


def _bare_maths(option: str) -> bool:
    """A formula or a number without LaTeX and without a word that would show it is prose."""
    return "$" not in option and not _LONG_WORD.search(option)


def problems_of(row: sqlite3.Row, *, code: str, from_mathml: bool) -> list[str]:
    """Why the question is never shown, from its own row. [from_mathml]: one of its papers wrote its maths as MathML,
    which the file reduced to plain characters in the options: a lost root ("58" for √58) can't be seen there."""
    options = [(row[f"option_{letter.lower()}"] or "").strip() for letter in LETTERS]
    stem = row["stem"] or ""
    rich = row["stem_rich"] if row["stem_rich"] and "<" in row["stem_rich"] else None
    texts = (stem, *options)
    problems = []
    if row["correct_key"] not in LETTERS or _SEVERAL_KEYS.search(row["explanation_short"] or ""):
        problems.append("no_answer")  # also a key E: the file has no fifth option
    if row["verification_status"] in ("held", "needs_key"):
        problems.append("held")
    if not all(options):
        problems.append("option_missing")
    elif len({" ".join(o.split()) for o in options}) < len(LETTERS):
        problems.append("options_equal")
    if any(_UNREADABLE.search(t) for t in texts) or any(set(o) == {"?"} for o in options):
        problems.append("unreadable")
    if any(_FIGURE.search(t) for t in texts) or _SHOWN.search(stem):
        problems.append("figure_missing")
    if _CONTEXT.search(stem):
        problems.append("context_missing")
    rich_words = re.sub(r"<[^>]+>", " ", re.sub(r"<math.*?</math>", " ", rich, flags=re.DOTALL)) if rich else ""
    if (
        any(flattened(o) or _ONLY_POWER.fullmatch(o) for o in options)
        or (
            code in _SCIENCES
            and any(_GLUED_POWER.search(_LATEX.sub(" ; ", t)) for t in (*options, *([] if rich else [stem])))
        )
        or (flattened(stem) if rich is None else bool(_BARE_LATEX.search(_LATEX.sub(" ", rich_words))))
        or (from_mathml and code in _SCIENCES and all(_bare_maths(o) for o in options))
    ):
        problems.append("maths_flattened")
    if (row["conflict_details"] or "").strip():
        problems.append("answers_disagree")
    return problems


def _open(path: Path, directory: Path) -> sqlite3.Connection:
    """The file run into a new SQLite database of its own: tables and rows only, no other file can be reached."""
    db = sqlite3.connect(directory / "bank.db")
    db.row_factory = sqlite3.Row
    denied = {sqlite3.SQLITE_ATTACH, sqlite3.SQLITE_DETACH, sqlite3.SQLITE_PRAGMA}

    def allow(action: int, _a: str | None, name: str | None, _d: str | None, _t: str | None) -> int:
        if action in denied or (action == sqlite3.SQLITE_FUNCTION and name == "load_extension"):
            return sqlite3.SQLITE_DENY
        return sqlite3.SQLITE_OK

    db.set_authorizer(allow)
    try:
        db.executescript(path.read_text(encoding="utf-8"))
        for table in _TABLES:
            db.execute(f"SELECT 1 FROM {table} LIMIT 1")  # noqa: S608 (names from _TABLES)
    except (sqlite3.Error, UnicodeDecodeError) as exc:
        db.close()
        raise _not_the_file(path, exc) from exc
    return db


def _not_the_file(path: Path, problem: object) -> BankFileError:
    return BankFileError(
        f"ERROR  {path.name} is not the master SQL ({problem})\n"
        f"WHY    The bank is read from its tables {', '.join(_TABLES)}.\n"
        "FIX    Give the file as downloaded: python -m app.importer bank PATH.sql --dry-run\n"
    )


def _language(value: str | None) -> str | None:
    return value.lower() if value else None


def read(path: Path, ours: dict[str, list[OurQuestion]], originals: Path | None = None) -> BankRows:
    """Every row of the file, ready to store. [ours]: our own papers' questions by `stem_key` (see [our_questions]).
    [originals]: the ZIP of Campus365's original papers."""
    try:
        papers = read_originals(originals) if originals else {}
    except OriginalsError as exc:
        raise BankFileError(str(exc)) from exc
    with tempfile.TemporaryDirectory() as directory:
        db = _open(path, Path(directory))
        try:
            return _rows(db, ours, papers)
        except (KeyError, IndexError) as exc:  # a row that names an exam or subject the file doesn't have, or a column
            raise _not_the_file(path, f"nothing found for {exc}") from exc
        finally:
            db.close()


def _misjoined(asked: dict[str, dict[int, set[str]]], keys: dict[str, str | None]) -> set[str]:
    """The papers whose keys were joined by question number alone: their sections start again at 1, and every
    section's question 6 was given the last section's key."""
    papers = set()
    for exam, numbers in asked.items():
        pairs = equal = 0
        for questions in numbers.values():
            known = [keys[q] for q in sorted(questions) if keys[q]]
            for a, b in combinations(known, 2):
                pairs += 1
                equal += a == b
        if pairs >= _MISJOINED_PAIRS and equal >= _MISJOINED_SHARE * pairs:
            papers.add(exam)
    return papers


@dataclass(frozen=True)
class _Found:
    """What a question's own original papers say about it."""

    original: Original | None
    problem: str | None


def _original_of(options: dict[str, str | None], candidates: list[Original]) -> _Found | None:
    """The one original to take, or why none can be taken; None when no original has the question. The same stem can
    stand over different options ("Choose the correct sentence:"), so those with this question's options come first."""
    if not candidates:
        return None

    def texts(values: Iterable[str | None]) -> frozenset[str]:
        return frozenset(stem_key(v or "") for v in values)

    mine = texts(options.values())
    same = [o for o in candidates if texts(o.option_texts.values()) == mine]
    if not same:  # a fifth option the SQL dropped, or a sign it wrote otherwise in the only one there is
        same = [o for o in candidates if mine < texts(o.option_texts.values())]
        same = same or (candidates if len(candidates) == 1 else [])
    if not same:
        return None
    if any(o.state == "held" for o in same):
        return _Found(None, "held")

    def right(o: Original) -> frozenset[str]:
        return frozenset(stem_key(o.option_texts[letter]) or letter for letter in o.accepted or (o.answer or "",))

    # a page only shows its key; the paper's own file says when it was worked out and not printed
    solved = any(o.state == "solved" for o in same)
    known = [o for o in same if o.state == "verified" and not (solved and o.file.endswith(".html"))] or same
    if len({(texts(o.option_texts.values()), right(o)) for o in known}) > 1:
        return _Found(None, "originals_disagree")
    best = min(known, key=_difficulties)
    return _Found(replace(best, state="solved") if solved and best.file.endswith(".html") else best, None)


def _difficulties(o: Original) -> tuple[int, str]:
    missing = sum(t is None for t in (o.stem, *o.options.values()))
    return (missing + o.needs_figure + (o.has_passage and o.passage is None), o.file)


def _problems_of_original(o: Original, stem: str) -> list[str]:
    problems = []
    texts = list(o.option_texts.values())
    if o.needs_figure or _FIGURE.search(stem):
        problems.append("figure_missing")
    if any(not t.strip() for t in texts):
        problems.append("option_missing")
    elif len({" ".join(t.split()) for t in texts}) < len(texts):
        problems.append("options_equal")
    if any(_UNREADABLE.search(t) for t in (stem, *texts)):
        problems.append("unreadable")
    if misprinted(o.stem) or any(misprinted(t) for t in o.options.values()):
        problems.append("maths_flattened")
    if len(o.accepted) == len(texts) or (not o.accepted and _SEVERAL_KEYS.search(o.note)):
        problems.append("no_answer")  # every option right is no question; several by the note, but not which
    marked = o.stem is not None and "<u>" in o.stem["html"]
    if (o.has_passage and o.passage is None) or (not o.has_passage and not marked and _CONTEXT.search(stem)):
        problems.append("context_missing")
    return problems


def _content(
    stem: Rich | None, options: dict[str, Rich | None], passage: Rich | None, explanation: str | None
) -> dict[str, Any] | None:
    if stem is None or any(o is None for o in options.values()):
        return None
    return {
        "stem": stem, "options": options, "passage": passage,
        "explanation": from_text(explanation) if explanation else None,
    }  # fmt: skip


def _against_ours(
    options: dict[str, str | None], answer: str | None, ours: list[OurQuestion]
) -> tuple[bool, str | None]:
    """Whether our papers have this very question (its options too), and the problem if we answer it otherwise."""
    texts = {letter: stem_key(o or "") for letter, o in options.items()}
    same = [q for q in ours if q.options == frozenset(texts.values())]
    if not same:
        return False, None
    if any(q.held for q in same):
        return True, "held"
    if answer is not None and all(q.answer != texts[answer] for q in same):
        return True, "differs_from_our_key"
    return True, None


def _rows(db: sqlite3.Connection, ours: dict[str, list[OurQuestion]], papers: Originals) -> BankRows:
    rows = BankRows()
    sources: dict[str, str] = {}
    for e in db.execute("SELECT * FROM exams ORDER BY exam_id"):
        sources[e["exam_id"]] = "web" if (e["source_file"] or "").startswith("http") else "campus365"
        rows.exams.append({
            "id": e["exam_id"], "university": e["university"], "unit": e["unit"], "session": e["session"],
            "year": e["exam_year"], "exam_type": e["exam_type"], "set_label": e["shift_or_group"],
            "language": _language(e["version_lang"]), "question_count": e["question_count"],
            "duration_min": e["duration_min"], "qa_status": e["qa_status"], "source": sources[e["exam_id"]],
            "source_ref": e["source_file"], "raw": dict(e),
        })  # fmt: skip

    questions = db.execute("SELECT * FROM canonical_questions ORDER BY canonical_id").fetchall()
    keys = {q["canonical_id"]: q["correct_key"] for q in questions}
    exams_of: dict[str, set[str]] = defaultdict(set)
    files_of: dict[str, set[str]] = defaultdict(set)
    asked: dict[str, dict[int, set[str]]] = defaultdict(lambda: defaultdict(set))
    test_of = {e["id"]: Sitting(e["university"], e["unit"], e["session"]) for e in rows.exams}
    came_in: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for a in db.execute("SELECT * FROM question_appearances ORDER BY appearance_id"):
        exam, question = a["exam_id"], a["canonical_id"]
        if exam not in sources or question not in keys:
            raise KeyError(f"appearance {a['appearance_id']}")
        exams_of[question].add(exam)
        files_of[question].add(a["source_ref"] or "")
        if a["question_no"] is not None:
            asked[exam][a["question_no"]].add(question)
        rows.appearances.append({
            "id": a["appearance_id"], "question_id": question, "exam_id": exam, "question_no": a["question_no"],
            "language": _language(a["version_lang"]), "raw": dict(a),
        })  # fmt: skip
        came_in[question].append(rows.appearances[-1])
    misjoined = _misjoined(asked, keys)
    rows.misjoined = sorted(misjoined)
    mathml = {
        exam for q in questions if "<math" in (q["stem_rich"] or "") for exam in exams_of[q["canonical_id"]]
    }  # fmt: skip

    codes = {s["subject_id"]: s["code"] for s in db.execute("SELECT * FROM subjects")}
    media: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for m in db.execute("SELECT * FROM question_media ORDER BY media_id"):
        media[m["canonical_id"]].append(dict(m))
    checks: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for c in db.execute("SELECT * FROM question_cross_checks ORDER BY check_id"):
        checks[c["canonical_id"]].append(dict(c))
    same = SameQuestion(questions, papers)
    sources_of = {e["id"]: e["source_ref"] or "" for e in rows.exams}
    questions_of: dict[Sitting, set[str]] = defaultdict(set)
    own_papers: dict[Sitting, set[str]] = defaultdict(set)
    for question, came in came_in.items():
        for a in came:
            if from_another_paper(a["raw"]["source_ref"] or "", sources_of[a["exam_id"]]):
                continue
            questions_of[test_of[a["exam_id"]]].add(question)
            if sources[a["exam_id"]] == "campus365":
                own_papers[test_of[a["exam_id"]]].add(question)
    rows.one_test = shared_listings(questions_of)
    rows.look_at = {
        pair: n for pair, n in shared_listings(questions_of, LOOK_AT_PART).items() if pair not in rows.one_test
    }
    named = json.loads(bank_same_tests_file().read_text(encoding="utf-8"))["pairs"]
    one_test = rows.one_test.keys() | {frozenset(Sitting(*name.split(" ")) for name in pair) for pair in named}
    size_of = {test: len(found) for test, found in questions_of.items()}
    # one explanation on questions with different options belongs to at most one of them
    explained: dict[str, set[frozenset[str]]] = defaultdict(set)
    for q in questions:
        explained[stem_key(q["explanation_short"] or "")].add(
            frozenset(stem_key(q[f"option_{letter.lower()}"] or "") for letter in LETTERS)
        )

    for q in questions:
        qid, code = q["canonical_id"], codes[q["subject_id"]]
        if code not in SUBJECTS:
            raise BankFileError(
                f"ERROR  unknown subject code {code!r} ({qid})\n"
                "WHY    Every question needs one of our subjects; the importer never guesses one.\n"
                "FIX    Add it to SUBJECTS in app/importer/bank.py. If its meaning is unclear, ask the human.\n"
            )
        options: dict[str, str | None] = {letter: q[f"option_{letter.lower()}"] for letter in LETTERS}
        key = q["correct_key"] if q["correct_key"] in LETTERS else None
        from_mathml = bool(exams_of[qid] & mathml) and qid not in _READ_WHOLE
        problems = problems_of(q, code=code, from_mathml=from_mathml)
        if media[qid]:
            problems.append("figure_missing")  # the file names its pictures but doesn't carry them
        if qid in _KEPT_BACK:
            problems.append("reviewed")
        if exams_of[qid] & misjoined:
            problems.append("key_misjoined")
        if any(not c["agreed_with_final"] for c in checks[qid]):
            problems.append("answers_disagree")
        tests = [(test_of[a["exam_id"]], a["raw"]["source_ref"] or "") for a in came_in[qid]]
        for appearance, is_same in zip(came_in[qid], same.asked_in(q, tests), strict=True):
            own_page = sources_of[appearance["exam_id"]]
            appearance["same_question"] = is_same and not from_another_paper(
                appearance["raw"]["source_ref"] or "", own_page
            )
        # a web list's word for the unit, against Campus365's own papers
        misfiled = {
            test for test in {test_of[a["exam_id"]] for a in came_in[qid]} if of_another_unit(qid, test, own_papers)
        }
        names = different_tests(
            {test_of[a["exam_id"]] for a in came_in[qid] if a["same_question"]} - misfiled, one_test, size_of
        )
        for appearance in came_in[qid]:
            appearance["tagged"] = appearance["same_question"] and test_of[appearance["exam_id"]] in names
        source = "campus365" if any(sources[e] == "campus365" for e in exams_of[qid]) else "web"
        verified = (
            source == "campus365"
            and not _KEY_FROM_ELSEWHERE.search(q["explanation_short"] or "")
            and any(c["source_name"] == PUBLICATION and c["agreed_with_final"] for c in checks[qid])
        )
        known = stem_key(q["stem"])
        found = _original_of(options, [o for f in sorted(files_of[qid]) for o in papers.get(f, {}).get(known, [])])
        original = found.original if found else None
        if found and found.problem:
            problems.append(found.problem)
        if original:
            # its own paper settles what the file lost: the key, the options, the maths
            problems = _problems_of_original(original, q["stem"])
            options, key, verified = dict(original.option_texts), original.answer, original.state == "verified"
            if qid in _KEPT_BACK:
                problems.append("reviewed")
        in_papers, against = _against_ours(options, key, ours.get(stem_key(q["stem"]), []))
        if against:
            problems.append(against)
        note = q["explanation_short"] or ""
        # only words somebody wrote for this question: not the template cards, the makers' notes or another one's text
        written = (q["explanation_quality"] or "").startswith("rich") and not (
            _NOTES.search(note) or _KEY_FROM_ELSEWHERE.search(note)
        )
        mine = written and len(explained[stem_key(note)]) == 1 and not exams_of[qid] & misjoined
        explanation = note if mine and key == q["correct_key"] and not flattened(note) else None
        if original:
            content = _content(original.stem, original.options, original.passage, explanation)
        else:
            rich = q["stem_rich"] if q["stem_rich"] and "<" in q["stem_rich"] else None
            content = _content(
                from_html(rich) if rich else from_text(q["stem"]),
                {letter: from_text(o or "") for letter, o in options.items()}, None, explanation,
            )  # fmt: skip
        if content is None:
            problems.append("not_drawable")
        rows.questions.append({
            "id": qid, "source": source, "subject_id": SUBJECTS[code], "subject_code": code,
            "chapter": None if (q["chapter"] or "").endswith("General") else q["chapter"],
            "language": _language(q["language"]) or "bn", "stem": q["stem"],
            "stem_html": q["stem_rich"] if q["stem_rich"] and q["stem_rich"] != q["stem"] else None,
            "options": options, "answer": key,
            "accepted": list(original.accepted) if original and original.accepted else None,
            "key_raw": q["correct_key"], "verification": q["verification_status"],
            "verified": verified,
            "explanation": explanation, "restored_from": original.file if original else None, "content": content,
            "problems": sorted(set(problems)), "in_papers": in_papers, "times_asked": len(names),
            "raw": {**dict(q), "cross_checks": checks[qid], "media": media[qid]},
        })  # fmt: skip

    for w in db.execute("SELECT * FROM written_questions ORDER BY written_id"):
        if w["exam_id"] not in sources:
            raise KeyError(f"written question {w['written_id']}")
        rows.written.append({
            "id": w["written_id"], "exam_id": w["exam_id"], "question_no": w["question_no"], "subject": w["subject"],
            "text": w["question_text"], "answer": w["solution_or_answer"] or None, "raw": dict(w),
        })  # fmt: skip
    return rows


async def our_questions(session: AsyncSession) -> dict[str, list[OurQuestion]]:
    """The questions of every paper's current release, by the `stem_key` of their stem."""
    bundles = await session.scalars(
        select(QuestionSetRelease.bundle).join(
            QuestionSet,
            (QuestionSet.note_code == QuestionSetRelease.note_code)
            & (QuestionSet.current_release == QuestionSetRelease.release),
        )
    )
    ours: dict[str, list[OurQuestion]] = defaultdict(list)
    for bundle in bundles:
        for q in bundle["questions"]:
            options = {letter: stem_key(o["html"]) for letter, o in q["options"].items()}
            ours[stem_key(q["stem"]["html"])].append(
                OurQuestion(frozenset(options.values()), options.get(q["answer"] or ""), bool(q["held"]))
            )
    return ours


def _batches(rows: list[dict[str, Any]], size: int = 1000) -> Iterator[Iterable[dict[str, Any]]]:
    for i in range(0, len(rows), size):
        yield rows[i : i + size]


async def store(session: AsyncSession, rows: BankRows, *, allow_shrink: bool = False) -> None:
    """Replaces the whole bank in one transaction: a failure leaves the bank as it was. A file with less than half of
    the questions stored now is refused, unless [allow_shrink]: a cut-off download must not empty the bank."""
    stored = await session.scalar(select(func.count()).select_from(BankQuestion)) or 0
    if not rows.questions or (len(rows.questions) * 2 < stored and not allow_shrink):
        raise BankFileError(
            f"ERROR  the file has {len(rows.questions)} questions, the bank {stored}; nothing was written\n"
            "WHY    A load replaces the whole bank, so an incomplete file would empty it.\n"
            "FIX    Check the file; if it really should shrink the bank, pass --allow-shrink.\n"
        )
    for table in (BankWritten, BankAppearance, BankQuestion, BankExam):
        await session.execute(delete(table))
    for model, values in (
        (BankExam, rows.exams), (BankQuestion, rows.questions), (BankAppearance, rows.appearances),
        (BankWritten, rows.written),
    ):  # fmt: skip
        for batch in _batches(values):
            await session.execute(insert(model), list(batch))
    await session.commit()
