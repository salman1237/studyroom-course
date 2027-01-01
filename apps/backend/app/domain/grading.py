"""Mock grading (docs/Exam_Engine_Spec.md §2). Pure: no FastAPI, no SQLAlchemy, no I/O except `load_rules`.

The numbers come from `content/grading/rules.json` (Rule A5); the Dart engine (`lib/domain/grading.dart`) implements
the same rules and both pass `content/grading/golden_cases.json`. Course-service's result is the source of truth.

Per question, first match wins (rules `precedence`): held → not scored (held wins over bonus); bonus → `bonus_mark`
whatever the choice; blank → `blank_mark`; right → `mark_per_correct`; wrong → -negative_marking (from the bundle).
Right means the choice is the answer key, or one of `accepted` when the key lists several options (rules
`multiple_keys` = `any_listed_is_right`, F104).
Counts: right/wrong/blank by the student's choice for every non-held question that has an answer key (a bonus question
with a key too, and also in `bonus`); a bonus question without a key (rules `bonus_without_key` = `bonus_only`, Q-14,
F078) is only in `bonus` and its outcome is `bonus`, since no choice can be compared with it; held separately. So
right + wrong + blank + held + (bonus questions without a key) == number of questions.

Arithmetic is exact: marks are `Decimal` sums of values with at most `mark_decimals` places (negative marking and
rule values with more places are refused), so a mark is never rounded; percent is a `Fraction`, clamped at
`percent_floor`, then rounded half-up to `percent_decimals`.
"""

import json
import math
from collections.abc import Mapping, Sequence
from dataclasses import dataclass, field
from decimal import ROUND_HALF_UP, Decimal, InvalidOperation
from fractions import Fraction
from pathlib import Path
from typing import Any, Literal

FOUR = ("A", "B", "C", "D")
FIVE = ("A", "B", "C", "D", "E")  # a five-option question (F105)
CHOICES = frozenset(FIVE)
PRECEDENCE = ("held", "bonus", "blank", "right", "wrong")
SCHEMA = "studyroom.grading/1"
RULE_KEYS = frozenset({
    "schema", "$note", "mark_per_correct", "bonus_mark", "blank_mark", "negative_marking", "precedence",
    "mark_decimals", "percent_decimals", "rounding", "percent_floor", "readiness", "bonus_without_key",
    "multiple_keys", "paper_mark_per_correct",
})  # fmt: skip

Outcome = Literal["held", "right", "wrong", "blank", "bonus"]


class GradingError(ValueError):
    """The input cannot be graded as given (unknown question, bad choice, missing answer key, bad rules)."""


def parse_decimal(value: Any, what: str) -> Decimal:
    if not isinstance(value, str):  # rules.json keeps decimals as strings (no float drift)
        raise GradingError(f"{what} must be a decimal string, got {value!r}")
    try:
        result = Decimal(value)
    except InvalidOperation:
        raise GradingError(f"{what} is not a decimal: {value!r}") from None
    if not result.is_finite():
        raise GradingError(f"{what} must be finite, got {value!r}")
    return result


def _places(value: Any, what: str) -> int:
    if not isinstance(value, int) or isinstance(value, bool) or not 0 <= value <= 6:
        raise GradingError(f"{what} must be an integer 0-6, got {value!r}")
    return value


@dataclass(frozen=True)
class GradingRules:
    mark_per_correct: Decimal
    bonus_mark: Decimal
    blank_mark: Decimal
    mark_decimals: int
    percent_decimals: int
    percent_floor: Decimal

    @classmethod
    def from_mapping(cls, data: Mapping[str, Any]) -> "GradingRules":
        """Parse rules.json. Anything this engine does not implement is refused, never ignored: a rule change must
        reach the code through the grading-rules skill."""
        unknown = sorted(set(data) - RULE_KEYS)
        if unknown:  # a new rule the engine does not implement must not be ignored
            raise GradingError(f"rules has keys this engine does not implement: {unknown}")
        if data.get("schema") != SCHEMA:
            raise GradingError(f"rules schema must be {SCHEMA!r}, got {data.get('schema')!r}")
        if tuple(data.get("precedence") or ()) != PRECEDENCE:
            raise GradingError(f"rules precedence must be {list(PRECEDENCE)}, got {data.get('precedence')!r}")
        if data.get("bonus_without_key") != "bonus_only":
            raise GradingError(f"rules bonus_without_key must be 'bonus_only', got {data.get('bonus_without_key')!r}")
        if data.get("multiple_keys") != "any_listed_is_right":
            raise GradingError(f"rules multiple_keys must be 'any_listed_is_right', got {data.get('multiple_keys')!r}")
        if data.get("paper_mark_per_correct") != "from_bundle_if_given":
            raise GradingError(
                "rules paper_mark_per_correct must be 'from_bundle_if_given', "
                f"got {data.get('paper_mark_per_correct')!r}"
            )
        if data.get("rounding") != "half_up":
            raise GradingError(f"rules rounding must be 'half_up', got {data.get('rounding')!r}")
        if data.get("negative_marking") != "from_bundle":
            raise GradingError(f"rules negative_marking must be 'from_bundle', got {data.get('negative_marking')!r}")
        percent_floor = parse_decimal(data.get("percent_floor"), "percent_floor")
        if percent_floor < 0:
            raise GradingError(f"percent_floor must be >= 0, got {percent_floor}")
        rules = cls(
            mark_per_correct=parse_decimal(data.get("mark_per_correct"), "mark_per_correct"),
            bonus_mark=parse_decimal(data.get("bonus_mark"), "bonus_mark"),
            blank_mark=parse_decimal(data.get("blank_mark"), "blank_mark"),
            mark_decimals=_places(data.get("mark_decimals"), "mark_decimals"),
            percent_decimals=_places(data.get("percent_decimals"), "percent_decimals"),
            percent_floor=percent_floor,
        )
        for name in ("mark_per_correct", "bonus_mark", "blank_mark"):
            if not rules.fits(getattr(rules, name)):
                raise GradingError(f"{name} has more decimal places than mark_decimals ({rules.mark_decimals})")
        return rules

    def fits(self, value: Decimal) -> bool:
        """True when `value` has at most `mark_decimals` places, so every mark is exact at the reported precision."""
        return value == value.quantize(Decimal(1).scaleb(-self.mark_decimals))


def load_rules(path: Path) -> GradingRules:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise GradingError(f"{path.name} must hold a JSON object")
    return GradingRules.from_mapping(data)


@dataclass(frozen=True)
class GradedQuestion:
    """What grading needs from a bundle question. `answer` may be None only for a held or bonus question (D-018).
    `accepted` lists every right option when the key names several (F104; `answer` among them); empty otherwise."""

    id: str
    subject: str
    answer: str | None
    held: bool
    bonus: bool
    accepted: tuple[str, ...] = ()
    options: tuple[str, ...] = FOUR  # F105: A-D, or A-E on a five-option question

    def is_right(self, choice: str) -> bool:
        return choice in self.accepted if self.accepted else choice == self.answer


@dataclass(frozen=True)
class Counts:
    right: int = 0
    wrong: int = 0
    blank: int = 0
    bonus: int = 0
    held: int = 0

    def as_dict(self) -> dict[str, int]:
        return {"right": self.right, "wrong": self.wrong, "blank": self.blank, "bonus": self.bonus, "held": self.held}


@dataclass(frozen=True)
class SubjectResult:
    mark: Decimal  # exact
    mark_text: str
    percent_text: str
    scored_total: int
    right: int
    wrong: int
    blank: int

    def as_dict(self) -> dict[str, Any]:
        return {
            "mark": self.mark_text,
            "percent": self.percent_text,
            "right": self.right,
            "wrong": self.wrong,
            "blank": self.blank,
        }


@dataclass(frozen=True)
class GradeResult:
    mark: Decimal  # exact; `mark_text` is the reported (rounded) string
    mark_text: str
    percent_text: str
    scored_total: int
    counts: Counts
    by_subject: dict[str, SubjectResult]  # in order of first appearance
    outcomes: dict[str, Outcome] = field(repr=False)  # per question id, for review and coverage
    # the marks of every scored question together, on a paper with its own mark per right answer (F115); None: 1 each
    full_marks_text: str | None = None

    def as_dict(self) -> dict[str, Any]:
        """The golden-case shape (`expected` in golden_cases.json)."""
        return {
            "mark": self.mark_text,
            "percent": self.percent_text,
            "scored_total": self.scored_total,
            **({} if self.full_marks_text is None else {"full_marks": self.full_marks_text}),
            "counts": self.counts.as_dict(),
            "by_subject": {name: s.as_dict() for name, s in self.by_subject.items()},
        }


def round_half_up(value: Decimal, places: int) -> str:
    rounded = value.quantize(Decimal(1).scaleb(-places), rounding=ROUND_HALF_UP)
    if not rounded:
        rounded = abs(rounded)  # never "-0.00"
    return str(rounded)


def half_up(value: Fraction, places: int) -> Decimal:
    """Exact half-up rounding of a non-negative fraction: floor(x * 10^places + 1/2) / 10^places."""
    whole: int = math.floor(value * 10**places + Fraction(1, 2))
    return Decimal(whole).scaleb(-places)


def _percent(mark: Decimal, scored: int, worth: Decimal, rules: GradingRules) -> str:
    if scored == 0:  # every question held: no division (golden G07)
        return round_half_up(Decimal(0), rules.percent_decimals)
    exact = max(Fraction(rules.percent_floor), Fraction(mark) * 100 / (scored * Fraction(worth)))
    return round_half_up(half_up(exact, rules.percent_decimals), rules.percent_decimals)


def _span(options: Sequence[str]) -> str:
    """ "A-D", or "A-E" for a five-option question, as the error messages say."""
    return f"{options[0]}-{options[-1]}"


def _check_paper_mark(value: Decimal, rules: GradingRules) -> None:
    if not isinstance(value, Decimal):
        raise GradingError(f"mark_per_correct must be a Decimal, got {type(value).__name__}")
    if not value.is_finite() or value <= 0:
        raise GradingError(f"mark_per_correct must be a finite decimal > 0, got {value}")
    if not rules.fits(value):
        raise GradingError(f"mark_per_correct {value} has more than {rules.mark_decimals} decimal places")


def _check(
    questions: Sequence[GradedQuestion],
    answers: Mapping[str, str | None],
    negative_marking: Decimal,
    rules: GradingRules,
) -> None:
    if not isinstance(negative_marking, Decimal):
        raise GradingError(f"negative_marking must be a Decimal, got {type(negative_marking).__name__}")
    if not negative_marking.is_finite() or negative_marking < 0:
        raise GradingError(f"negative_marking must be a finite decimal >= 0, got {negative_marking}")
    if not rules.fits(negative_marking):
        # e.g. Decimal(0.2) built from the bundle's JSON float is 0.2000000000000000111…: refuse, never mis-round.
        # Build it from the DB column or Decimal(str(value)) (content review, F019).
        raise GradingError(f"negative_marking {negative_marking} has more than {rules.mark_decimals} decimal places")
    ids: set[str] = set()
    for q in questions:
        if q.id in ids:
            raise GradingError(f"question {q.id} appears twice")
        ids.add(q.id)
        if q.answer is None and not (q.held or q.bonus):
            raise GradingError(f"question {q.id} has no answer key and is neither held nor bonus")
        if q.options not in (FOUR, FIVE):
            raise GradingError(f"question {q.id}: options must be A-D or A-E, got {list(q.options)}")
        if q.answer is not None and q.answer not in q.options:
            raise GradingError(f"question {q.id} has answer key {q.answer!r}, not one of {_span(q.options)}")
        if q.accepted:
            if len(q.accepted) < 2:
                raise GradingError(f"question {q.id}: accepted must list at least two options, got {list(q.accepted)}")
            if len(set(q.accepted)) != len(q.accepted):
                raise GradingError(f"question {q.id}: accepted repeats an option: {list(q.accepted)}")
            if not set(q.accepted) <= set(q.options):
                raise GradingError(
                    f"question {q.id}: accepted {list(q.accepted)} has an option not one of {_span(q.options)}"
                )
            if q.answer not in q.accepted:
                raise GradingError(
                    f"question {q.id}: accepted {list(q.accepted)} does not list its answer {q.answer!r}"
                )
    options = {q.id: q.options for q in questions}
    for qid, choice in answers.items():
        if qid not in ids:
            raise GradingError(f"answer for unknown question {qid}")
        if choice is not None and choice not in options[qid]:
            raise GradingError(f"answer {choice!r} for {qid} is not one of {_span(options[qid])} or null")


def grade(
    questions: Sequence[GradedQuestion],
    answers: Mapping[str, str | None],
    negative_marking: Decimal,
    rules: GradingRules,
    mark_per_correct: Decimal | None = None,
) -> GradeResult:
    """Grade one mock. A question missing from `answers` is blank. Raises GradingError on input it cannot grade.
    `mark_per_correct`: the paper's own mark per right answer, a bonus question's too (F115); None: the rules' marks."""
    _check(questions, answers, negative_marking, rules)
    if mark_per_correct is not None:
        _check_paper_mark(mark_per_correct, rules)
    worth = (
        Decimal(1) if mark_per_correct is None else mark_per_correct
    )  # what one scored question adds to the full marks
    right_mark = rules.mark_per_correct if mark_per_correct is None else mark_per_correct
    bonus_mark = rules.bonus_mark if mark_per_correct is None else mark_per_correct
    total = Decimal(0)
    counts = {"right": 0, "wrong": 0, "blank": 0, "bonus": 0, "held": 0}
    subjects: dict[str, dict[str, Any]] = {}
    outcomes: dict[str, Outcome] = {}
    for q in questions:
        s = subjects.setdefault(q.subject, {"mark": Decimal(0), "scored": 0, "right": 0, "wrong": 0, "blank": 0})
        if q.held:  # held wins over bonus: never scored, not in scored_total
            counts["held"] += 1
            outcomes[q.id] = "held"
            continue
        choice = answers.get(q.id)
        if q.bonus and q.answer is None:  # bonus only (Q-14): +1 for everyone, never right, wrong or blank
            counts["bonus"] += 1
            outcomes[q.id] = "bonus"
            total += bonus_mark
            s["mark"] += bonus_mark
            s["scored"] += 1
            continue
        outcome: Outcome = "blank" if choice is None else ("right" if q.is_right(choice) else "wrong")
        if q.bonus:
            counts["bonus"] += 1
            mark = bonus_mark
        else:
            mark = {"blank": rules.blank_mark, "right": right_mark, "wrong": -negative_marking}[outcome]
        counts[outcome] += 1
        outcomes[q.id] = outcome
        total += mark
        s["mark"] += mark
        s["scored"] += 1
        s[outcome] += 1
    scored = sum(s["scored"] for s in subjects.values())
    return GradeResult(
        mark=total,
        mark_text=round_half_up(total, rules.mark_decimals),
        percent_text=_percent(total, scored, worth, rules),
        scored_total=scored,
        counts=Counts(**counts),
        by_subject={
            name: SubjectResult(
                mark=s["mark"],
                mark_text=round_half_up(s["mark"], rules.mark_decimals),
                percent_text=_percent(s["mark"], s["scored"], worth, rules),
                scored_total=s["scored"],
                right=s["right"],
                wrong=s["wrong"],
                blank=s["blank"],
            )
            for name, s in subjects.items()
        },
        outcomes=outcomes,
        full_marks_text=None if mark_per_correct is None else round_half_up(scored * worth, rules.mark_decimals),
    )
