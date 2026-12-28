"""A set's offline exam page → typed `ExamSet` (FR-10.2, docs/Content_Pipeline.md §1 and §4 steps 2-3).

The page embeds `const EXAM = {...};` as valid JSON. It is decoded with `json.JSONDecoder.raw_decode` from the marker,
never evaluated. Every check runs and all problems are reported together; any problem rejects the whole set, because a
wrong answer key or a missing question costs students marks. Text is kept exactly as received (Rule A1): the only
change is that empty optional strings (`svg`, `explanation`, `bonus_reason`) become None.

Answers (D-018): a held question (answer under review) or a bonus question may have `answer: null` (seen on the live
site: every held question, and a bonus question with no correct option). Any other question needs A-D. The *mark* of a
held or bonus question never depends on the answer (Exam_Engine_Spec §2); how a null-answer bonus is *counted*
(right/wrong) is undecided (Q-14). The source page treats a non-held question as bonus when its answer is null, so a
`bonus_reason` on a question that has an answer is rejected: the two definitions must never disagree silently.

Unknown keys: ignored at the top level, rejected on a question (a new question field, e.g. a second answer, could
change marking and must never be dropped silently).
"""

import copy
import datetime
import json
import re
from decimal import Decimal
from typing import Any, Literal, Self
from urllib.parse import quote

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    StrictBool,
    StrictInt,
    ValidationError,
    field_validator,
    model_validator,
)

from app.importer.catalog import CatalogNote
from app.importer.fetch import Fetcher
from app.importer.paths import old_format_file

EXAM_MARKER = "const EXAM = "
_MARKER = re.compile(r"\bconst\s+EXAM\s*=\s*")
CHOICES = ("A", "B", "C", "D")  # every question has these
FIVE = ("A", "B", "C", "D", "E")  # a five-option question (F105, D-083)
Choice = Literal["A", "B", "C", "D", "E"]
_MAX_LISTED = 15


class ExamParseError(ValueError):
    pass


def _exam_error(note_code: str, problems: list[str]) -> ExamParseError:
    listed = "\n".join(f"       - {p}" for p in problems[:_MAX_LISTED])
    more = f"\n       … and {len(problems) - _MAX_LISTED} more" if len(problems) > _MAX_LISTED else ""
    return ExamParseError(
        f"ERROR  {note_code}: the exam page failed {len(problems)} check(s)\n{listed}{more}\n"
        "WHY    A wrong answer key or a missing question costs students real marks, so a set is imported only when "
        "every check passes.\n"
        "FIX    Open the set's offline page and compare it with docs/Content_Pipeline.md §1 and §4. A problem in the "
        "source goes to the question bank team; never fix questions or answers by hand (Rule A1)."
    )


def _blank_to_none(value: object) -> object:
    return None if isinstance(value, str) and not value.strip() else value


class ExamQuestion(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    num: StrictInt = Field(ge=1)
    id: str
    subject: str
    q_html: str
    svg: str | None = None
    options: dict[str, str]
    answer: Choice | None  # required key; null only for held/bonus questions
    explanation: str | None = None
    held: StrictBool  # required: a missing flag must never make a held question scored
    bonus_reason: str | None = None
    # F104: a key naming several options ("A,B,D") keeps them all here, the first as `answer`; never sent by the page
    accepted: tuple[Choice, ...] = ()

    _blank = field_validator("svg", "explanation", "bonus_reason", mode="before")(_blank_to_none)

    @model_validator(mode="before")
    @classmethod
    def _several_keys(cls, data: object) -> object:
        # F104 (D-083): "A,B,D" means any of them is right. Only a comma-separated list is read this way; each part
        # must still be one of A-D (checked by the field types), and the page can't send `accepted` itself.
        if not isinstance(data, dict):
            return data
        if "accepted" in data:
            raise ValueError("accepted is not a field of the page (it is read from an answer like 'A,B,D')")
        answer = data.get("answer")
        if isinstance(answer, str) and "," in answer:
            parts = [part.strip() for part in answer.split(",")]
            return {**data, "answer": parts[0], "accepted": tuple(parts)}
        return data

    @field_validator("id", "subject")
    @classmethod
    def _not_blank(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("must not be empty")
        return value

    @field_validator("options")
    @classmethod
    def _exactly_a_to_d(cls, value: dict[str, str]) -> dict[str, str]:
        if tuple(value) not in (CHOICES, FIVE):
            raise ValueError(f"keys must be exactly A, B, C, D (or A-E) in order, got {', '.join(value) or 'none'}")
        return value

    @model_validator(mode="after")
    def _accepted_lists_distinct_options(self) -> Self:
        if self.accepted and len(set(self.accepted)) != len(self.accepted):
            raise ValueError(f"answer lists an option twice: {', '.join(self.accepted)}")
        return self

    @model_validator(mode="after")
    def _answer_is_one_of_its_options(self) -> Self:
        # F105: E only exists on a five-option question
        if any(letter not in self.options for letter in ((self.answer,) if self.answer else ()) + self.accepted):
            raise ValueError(f"answer {self.answer!r} is not one of the question's options {', '.join(self.options)}")
        return self

    @model_validator(mode="after")
    def _answer_or_held_or_bonus(self) -> Self:
        if self.answer is None and not self.held and self.bonus_reason is None:
            raise ValueError("answer is null but the question is neither held nor bonus")
        if self.bonus_reason is not None and self.answer is not None and not self.held:
            raise ValueError(
                "bonus_reason is set but the question has an answer; the source page would score it normally (Q-14)"
            )
        return self


class ExamSet(BaseModel):
    model_config = ConfigDict(extra="ignore", frozen=True)

    note_code: str = Field(min_length=1)
    release_version: str = Field(min_length=1)
    university_en: str
    university_bn: str
    unit_display_en: str
    unit_display_bn: str
    academic_year_en: str
    academic_year_bn: str
    duration_min: StrictInt = Field(gt=0, le=600)
    negative_marking: Decimal = Field(ge=0, le=1)
    language_primary: Literal["bn", "en"]
    source_en: str = Field(min_length=1)  # FR-3.4 / Rule A4: every set shows its source line
    source_bn: str = Field(min_length=1)
    corrections_url: str | None = None
    subjects: list[str] = Field(default_factory=list)
    questions: list[ExamQuestion]

    @field_validator("questions")
    @classmethod
    def _in_number_order(cls, value: list[ExamQuestion]) -> list[ExamQuestion]:
        # F102 (D-083): a page may list its questions out of order. When the numbers are exactly 1..n, the questions
        # are put in number order (each one unchanged, as printed on the paper and its OMR sheet); any gap or repeat
        # is left as listed, so the consistency check still refuses it.
        nums = [q.num for q in value]
        if sorted(nums) == list(range(1, len(nums) + 1)):
            return sorted(value, key=lambda q: q.num)
        return value

    @field_validator("negative_marking", mode="before")
    @classmethod
    def _json_number(cls, value: object) -> object:
        if isinstance(value, bool) or not isinstance(value, int | float):
            raise ValueError("expected a JSON number")
        return value


def extract_exam_json(html: str) -> dict[str, Any]:
    """The `const EXAM = {...}` object as parsed JSON. Raises ValueError with the reason."""
    matches = list(_MARKER.finditer(html))
    if not matches:
        raise ValueError("no `const EXAM = {...}` object found on the page")
    if len(matches) > 1:
        raise ValueError(f"`const EXAM =` appears {len(matches)} times; expected exactly 1")
    try:
        exam, _ = json.JSONDecoder().raw_decode(html, matches[0].end())
    except json.JSONDecodeError as exc:
        raise ValueError(f"the EXAM object is not valid JSON ({exc.msg} at line {exc.lineno})") from None
    if not isinstance(exam, dict):
        raise ValueError("the EXAM value is not a JSON object")
    return exam


def _label(raw: dict[str, Any], loc: tuple[int | str, ...]) -> str:
    # ("questions", 6, "answer") → "Q7 answer", using the question's own num when it has one.
    if len(loc) >= 2 and loc[0] == "questions" and isinstance(loc[1], int):
        questions = raw.get("questions")
        num: object = None
        if isinstance(questions, list) and loc[1] < len(questions) and isinstance(questions[loc[1]], dict):
            num = questions[loc[1]].get("num")
        prefix = f"Q{num}" if isinstance(num, int) else f"questions[{loc[1]}]"
        rest = ".".join(str(p) for p in loc[2:])
        return f"{prefix} {rest}".strip()
    return ".".join(str(p) for p in loc) or "EXAM"


def _validation_problems(raw: dict[str, Any], exc: ValidationError) -> list[str]:
    problems = []
    for error in exc.errors(include_url=False, include_input=False):
        message = error["msg"].removeprefix("Value error, ")
        problems.append(f"{_label(raw, tuple(error['loc']))}: {message}")
    return problems


def _is_blank_artefact(option: str | None) -> bool:
    """An option E whose whole text is "Blank" (JU 2021-22 pages): the bank's form artefact, not a real option."""
    return option is not None and re.sub(r"<[^>]*>|\s|&nbsp;", "", option).casefold() == "blank"


def _consistency_problems(exam: ExamSet, note: CatalogNote) -> list[str]:
    problems = []
    if exam.note_code != note.note_code:
        problems.append(f"the page is for {exam.note_code}, but the catalogue entry is {note.note_code}")
    if len(exam.questions) != note.total_questions:
        problems.append(
            f"{len(exam.questions)} questions on the page, catalogue total_questions is {note.total_questions}"
        )
    nums = [q.num for q in exam.questions]
    if nums != list(range(1, len(nums) + 1)):
        problems.append("question num values are not 1..n (a number is missing or repeated)")
    ids = [q.id for q in exam.questions]
    duplicates = sorted({i for i in ids if ids.count(i) > 1})
    if duplicates:
        problems.append(f"duplicate question id: {', '.join(duplicates)}")
    artefacts = [q.num for q in exam.questions if _is_blank_artefact(q.options.get("E"))]
    if artefacts:  # D-083: shown but never scored, which needs F106; until then such a set is not imported
        listed = ", ".join(f"Q{n}" for n in artefacts)
        problems.append(
            f"option E reads only 'Blank' (a form artefact, not an option) in {listed}: such a question is shown "
            "unscored from F106 on (D-083)"
        )
    bonus = sum(q.bonus_reason is not None and not q.held for q in exam.questions)  # held wins over bonus
    if bonus != note.bonus_questions:
        problems.append(f"{bonus} bonus question(s) on the page, catalogue bonus_questions is {note.bonus_questions}")
    return problems


_MONTH_NAMES = ("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")


def _old_format_bonus_reason() -> str:
    data = json.loads(old_format_file().read_text(encoding="utf-8"))
    reason = data.get("bonus_reason") if isinstance(data, dict) else None
    if not isinstance(reason, str) or not reason.strip():
        raise ValueError(f"{old_format_file()}: bonus_reason must be a non-empty string")
    return reason


def with_old_format_defaults(raw: dict[str, Any], note: CatalogNote) -> tuple[dict[str, Any], list[str]]:
    """An older-format page with the defaults the human chose (F103, D-083), and a note saying so; else `raw` as is.

    Older pages have neither `release_version` nor any question's `held` flag. Only when *both* are missing (and the
    catalogue gives an update date to name the release) is the page read with: every question not held, a question
    with no answer and no `bonus_reason` as bonus (the page itself treats such a question as bonus; the catalogue's
    `bonus_questions` counts them), and release "v1 (<update date>)". A page missing only one of them is left as it
    is, so the checks refuse it. Text, options and answers are never touched.
    """
    questions = raw.get("questions")
    if (
        "release_version" in raw
        or not isinstance(questions, list)
        or not questions
        or not all(isinstance(q, dict) and "held" not in q for q in questions)
    ):
        return raw, []
    try:
        updated = datetime.datetime.strptime((note.updated_at or "").strip(), "%Y-%m-%d %H:%M:%S").date()
    except ValueError:
        return raw, []  # no date to name the release: the missing fields are refused as usual
    release = f"v1 ({updated.day} {_MONTH_NAMES[updated.month - 1]} {updated.year})"
    reason = _old_format_bonus_reason()
    upgraded = copy.deepcopy(raw)
    upgraded["release_version"] = release
    bonus = 0
    for q in upgraded["questions"]:
        q["held"] = False
        if q.get("answer") is None and not (isinstance(q.get("bonus_reason"), str) and q["bonus_reason"].strip()):
            q["bonus_reason"] = reason
            bonus += 1
    note_text = (
        f"older page format (no held flags, no release_version): read as not held, {bonus} unanswered question(s) "
        f"as bonus, release {release} from the catalogue's update date"
    )
    return upgraded, [note_text]


def parse_exam_html(html: str, note: CatalogNote) -> ExamSet:
    """Parse and check the offline exam page of `note`. Raises ExamParseError listing every problem."""
    try:
        raw = extract_exam_json(html)
    except ValueError as exc:
        raise _exam_error(note.note_code, [str(exc)]) from None
    try:
        raw, _ = with_old_format_defaults(raw, note)
    except (OSError, ValueError) as exc:  # content/catalog/old_format.json missing or invalid: refuse this set only
        raise _exam_error(note.note_code, [f"older-format defaults could not be read: {exc}"]) from None
    try:
        exam = ExamSet.model_validate(raw)
    except ValidationError as exc:
        raise _exam_error(note.note_code, _validation_problems(raw, exc)) from None
    problems = _consistency_problems(exam, note)
    if problems:
        raise _exam_error(note.note_code, problems)
    return exam


def fetch_exam_page(fetcher: Fetcher, note: CatalogNote) -> str:
    """Fetch the offline exam page of a PUBLISHED catalogue note (its path is relative to PUBLICATIONS_BASE)."""
    if not note.is_published or not note.offline_html_url:
        raise _exam_error(note.note_code, [f"status is {note.status}; only PUBLISHED sets are imported"])
    return fetcher.get_text("/" + quote(note.offline_html_url, safe="/"))


def fetch_exam(fetcher: Fetcher, note: CatalogNote) -> ExamSet:
    """Fetch and parse the offline exam page of a PUBLISHED catalogue note."""
    return parse_exam_html(fetch_exam_page(fetcher, note), note)
