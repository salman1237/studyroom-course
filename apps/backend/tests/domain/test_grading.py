"""F019: the Python grading engine passes every case in content/grading/golden_cases.json (held, bonus, all-held, JU
0.2 marking, per-subject breakdown, decimal strings, half-up rounding) and readiness cases, with the real rules.json.

The golden file is the shared contract with the Dart engine (F034); these tests read it, never a copy."""

import copy
import json
from decimal import Decimal
from pathlib import Path
from typing import Any

import pytest

from app.domain.grading import GradedQuestion, GradingError, GradingRules, grade, load_rules, round_half_up
from app.domain.readiness import ReadinessRules, readiness
from app.importer.paths import bundles_dir, content_dir

GRADING_DIR = content_dir() / "grading"
RULES_DATA: dict[str, Any] = json.loads((GRADING_DIR / "rules.json").read_text(encoding="utf-8"))
GOLDEN: dict[str, Any] = json.loads((GRADING_DIR / "golden_cases.json").read_text(encoding="utf-8"))
RULES = load_rules(GRADING_DIR / "rules.json")
READINESS = ReadinessRules.from_mapping(RULES_DATA)


def questions_of(case_input: dict[str, Any]) -> list[GradedQuestion]:
    return [
        GradedQuestion(
            id=q["id"],
            subject=q["subject"],
            answer=q["answer"],
            held=q["held"],
            bonus=q["bonus"],
            accepted=tuple(q.get("accepted", ())),
            options=tuple(q.get("options", "ABCD")),
        )
        for q in case_input["questions"]
    ]


def q(qid: str, answer: str | None = "A", *, subject: str = "physics", held: bool = False, bonus: bool = False) -> Any:
    return GradedQuestion(id=qid, subject=subject, answer=answer, held=held, bonus=bonus)


# --- golden cases ---------------------------------------------------------------------------------------------------


@pytest.mark.parametrize("case", GOLDEN["grading"], ids=[c["id"] for c in GOLDEN["grading"]])
def test_golden_grading_case(case: dict[str, Any]) -> None:
    inp = case["input"]
    own = inp.get("mark_per_correct")
    result = grade(
        questions_of(inp),
        inp["answers"],
        Decimal(inp["negative_marking"]),
        RULES,
        None if own is None else Decimal(own),
    )
    assert result.as_dict() == case["expected"]
    c = result.counts
    keyless = sum(1 for x in inp["questions"] if x["bonus"] and x["answer"] is None and not x["held"])
    assert c.right + c.wrong + c.blank + c.held + keyless == len(inp["questions"])  # bonus only: in none of them
    assert sum(s.mark for s in result.by_subject.values()) == result.mark  # subjects sum to the total, exactly
    assert sum(s.scored_total for s in result.by_subject.values()) == result.scored_total


@pytest.mark.parametrize("bad", ["0", "-1", "NaN", "Infinity", "1.255"])
def test_a_paper_mark_that_cannot_be_graded_exactly_is_refused(bad: str) -> None:
    with pytest.raises(GradingError, match="mark_per_correct"):
        grade([q("a")], {}, Decimal("0.25"), RULES, Decimal(bad))


def test_a_paper_mark_of_one_marks_as_the_rules_do() -> None:
    questions = [q("a"), q("b"), q("c", None, bonus=True)]
    answers = {"a": "A", "b": "B"}
    plain = grade(questions, answers, Decimal("0.25"), RULES).as_dict()
    own = grade(questions, answers, Decimal("0.25"), RULES, Decimal("1")).as_dict()
    assert own.pop("full_marks") == "3.00"
    assert own == plain


@pytest.mark.parametrize("case", GOLDEN["readiness"], ids=[c["id"] for c in GOLDEN["readiness"]])
def test_golden_readiness_case(case: dict[str, Any]) -> None:
    inp = case["input"]
    got = readiness(
        [Decimal(p) for p in inp["mock_percents_oldest_first"]],
        Decimal(inp["coverage_percent"]),
        inp["minutes_last_7_days"],
        READINESS,
    )
    assert got == case["expected"]


def test_the_golden_file_covers_every_case_the_spec_requires() -> None:
    ids = " ".join(c["id"] for c in GOLDEN["grading"])
    for needed in ["all_right", "all_wrong", "all_blank", "ju_0_2", "held", "bonus_blank", "all_held", "by_subject",
                   "61_75", "half_up", "held_beats_bonus", "bonus_wrong"]:  # fmt: skip
        assert needed in ids, needed
    assert {c["expected"] is None for c in GOLDEN["readiness"]} == {True, False}  # null before the first mock, and not


def test_the_marks_are_exact_decimals_not_floats() -> None:
    case = next(c for c in GOLDEN["grading"] if "61_75" in c["id"])
    result = grade(questions_of(case["input"]), case["input"]["answers"], Decimal("0.25"), RULES)
    assert result.mark == Decimal("61.75") and isinstance(result.mark, Decimal)
    assert result.mark_text == "61.75" and result.percent_text == "68.6"


# --- behaviour the golden cases leave open --------------------------------------------------------------------------


def test_a_question_missing_from_answers_is_blank() -> None:
    result = grade([q("a"), q("b")], {"a": "A"}, Decimal("0.25"), RULES)
    assert result.counts.as_dict() == {"right": 1, "wrong": 0, "blank": 1, "bonus": 0, "held": 0}
    assert result.outcomes == {"a": "right", "b": "blank"}


def test_outcomes_name_every_question() -> None:
    qs = [q("a"), q("b"), q("c"), q("d", held=True), q("e", bonus=True)]
    result = grade(qs, {"a": "A", "b": "C", "d": "A", "e": "A"}, Decimal("0.25"), RULES)
    assert result.outcomes == {"a": "right", "b": "wrong", "c": "blank", "d": "held", "e": "right"}
    assert result.mark_text == "1.75"  # 1 - 0.25 + 0 + (held) + 1


def test_a_bonus_question_without_a_key_is_bonus_only() -> None:
    """Q-14, F078: +1 whatever the choice, outcome `bonus`, never right, wrong or blank (a keyed bonus keeps its
    outcome by the choice)."""
    qs = [q("a"), q("b", bonus=True, answer=None), q("c", bonus=True, answer=None), q("d", bonus=True)]
    result = grade(qs, {"a": "A", "b": "C", "d": "B"}, Decimal("0.25"), RULES)
    assert result.outcomes == {"a": "right", "b": "bonus", "c": "bonus", "d": "wrong"}
    assert result.counts.as_dict() == {"right": 1, "wrong": 1, "blank": 0, "bonus": 3, "held": 0}
    assert result.mark_text == "4.00" and result.scored_total == 4
    assert result.by_subject["physics"].as_dict() == {
        "mark": "4.00", "percent": "100.0", "right": 1, "wrong": 1, "blank": 0,
    }  # fmt: skip


def test_rules_must_say_bonus_only_for_a_bonus_without_a_key() -> None:
    for value in (None, "by_choice"):
        changed = {**RULES_DATA, "bonus_without_key": value}
        with pytest.raises(GradingError, match="bonus_without_key"):
            GradingRules.from_mapping(changed)


def test_no_negative_zero_when_negative_marking_is_zero() -> None:
    result = grade([q("a"), q("b")], {"a": "B", "b": "C"}, Decimal("0"), RULES)
    assert result.mark_text == "0.00" and result.by_subject["physics"].mark_text == "0.00"
    assert result.percent_text == "0.0"


@pytest.mark.parametrize(
    "value, places, text",
    [("-0.00", 2, "0.00"), ("-0.004", 2, "0.00"), ("-0.125", 2, "-0.13"), ("0.125", 2, "0.13"), ("12.25", 1, "12.3")],
)
def test_round_half_up_ties_go_away_from_zero_and_zero_has_no_sign(value: str, places: int, text: str) -> None:
    assert round_half_up(Decimal(value), places) == text


@pytest.mark.parametrize(
    "right, total, percent",
    [(1, 8, "12.5"), (1, 3, "33.3"), (2, 3, "66.7"), (1, 6, "16.7"), (5, 7, "71.4"), (1, 16, "6.3"), (3, 16, "18.8")],
)
def test_percent_is_exact_and_rounds_half_up(right: int, total: int, percent: str) -> None:
    qs = [q(f"q{i}") for i in range(total)]
    answers = {f"q{i}": "A" for i in range(right)}
    assert grade(qs, answers, Decimal("0.25"), RULES).percent_text == percent


def test_a_bonus_question_without_an_answer_key_still_gives_the_bonus_mark() -> None:
    # Q-14 (OPEN) asks how such a question is *counted*; the mark (+1 for everyone) is settled (Exam_Engine_Spec §2).
    result = grade([q("a"), q("b", None, bonus=True)], {"a": "A", "b": "C"}, Decimal("0.25"), RULES)
    assert result.mark_text == "2.00" and result.counts.bonus == 1
    blank = grade([q("a"), q("b", None, bonus=True)], {"a": "A"}, Decimal("0.25"), RULES)
    assert blank.mark_text == "2.00"


def test_a_held_question_without_an_answer_key_is_not_scored() -> None:
    result = grade([q("a"), q("b", None, held=True)], {"a": "A", "b": "A"}, Decimal("0.25"), RULES)
    assert (result.mark_text, result.scored_total, result.counts.held) == ("1.00", 1, 1)


# --- input it must refuse ---------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    "questions, answers, negative, message",
    [
        ([q("a")], {"x": "A"}, "0.25", "unknown question x"),
        ([q("a")], {"a": "E"}, "0.25", "'E' for a is not one of A-D"),
        ([q("a")], {"a": "a"}, "0.25", "'a' for a is not one of A-D"),
        ([q("a")], {"a": ""}, "0.25", "'' for a is not one of A-D"),
        ([q("a"), q("a")], {}, "0.25", "question a appears twice"),
        ([q("a", None)], {}, "0.25", "has no answer key and is neither held nor bonus"),
        ([q("a", "E")], {}, "0.25", "answer key 'E'"),
        ([q("a")], {}, "-0.25", "negative_marking must be a finite decimal >= 0"),
        ([q("a")], {}, "NaN", "negative_marking must be a finite decimal >= 0"),
        ([q("a")], {}, "Infinity", "negative_marking must be a finite decimal >= 0"),
        ([q("a")], {}, "0.125", "more than 2 decimal places"),
        ([q("a")], {}, "0.004", "more than 2 decimal places"),
    ],
)
def test_input_it_cannot_grade_is_refused(
    questions: list[GradedQuestion], answers: dict[str, str | None], negative: str, message: str
) -> None:
    with pytest.raises(GradingError, match=message.replace("(", r"\(").replace(")", r"\)")):
        grade(questions, answers, Decimal(negative), RULES)


@pytest.mark.parametrize("negative", [0.2, 0.1, 0.3])
def test_a_negative_marking_built_from_a_float_is_refused_not_mis_rounded(negative: float) -> None:
    # Bundles store negative_marking as a JSON float; Decimal(0.2) is 0.2000000000000000111... and would turn the
    # G10 percent 12.3 into 12.2 (content review). Decimal(str(x)) or the DB column is exact and accepted.
    assert Decimal(negative) != Decimal(str(negative))  # none of these is exact in binary
    with pytest.raises(GradingError, match="decimal places"):
        grade([q("a")], {"a": "B"}, Decimal(negative), RULES)
    assert grade([q("a")], {"a": "B"}, Decimal(str(negative)), RULES).mark == -Decimal(str(negative))


def test_a_float_negative_marking_is_a_grading_error() -> None:
    with pytest.raises(GradingError, match="must be a Decimal, got float"):
        grade([q("a")], {}, 0.25, RULES)  # type: ignore[arg-type]


def test_no_questions_grades_to_zero() -> None:
    result = grade([], {}, Decimal("0.25"), RULES)
    assert (result.mark_text, result.percent_text, result.scored_total, result.by_subject) == ("0.00", "0.0", 0, {})


@pytest.mark.parametrize(
    "change, message",
    [
        (lambda r: r.update(schema="studyroom.grading/2"), "schema"),
        (lambda r: r.update(precedence=["bonus", "held", "blank", "right", "wrong"]), "precedence"),
        (lambda r: r.update(rounding="half_even"), "rounding"),
        (lambda r: r.update(negative_marking="0.25"), "negative_marking"),
        (lambda r: r.update(mark_per_correct=1), "mark_per_correct must be a decimal string"),
        (lambda r: r.update(bonus_mark=1.0), "bonus_mark must be a decimal string"),
        (lambda r: r.update(blank_mark="zero"), "blank_mark is not a decimal"),
        (lambda r: r.update(mark_decimals="2"), "mark_decimals"),
        (lambda r: r.update(percent_decimals=True), "percent_decimals"),
        (lambda r: r.update(percent_floor="-10"), "percent_floor must be >= 0"),
        (lambda r: r.pop("bonus_mark"), "bonus_mark must be a decimal string"),
        (lambda r: r.update(negative_marking_cap="1"), "does not implement: \\['negative_marking_cap'\\]"),
        (lambda r: r.update(mark_per_correct="1.125"), "mark_per_correct has more decimal places"),
    ],
)
def test_rules_it_does_not_implement_are_refused(change: Any, message: str) -> None:
    data = copy.deepcopy(RULES_DATA)
    change(data)
    with pytest.raises(GradingError, match=message):
        GradingRules.from_mapping(data)


@pytest.mark.parametrize(
    "change, message",
    [
        (lambda r: r["readiness"]["weights"].update(accuracy="0.7"), "sum to 1"),
        (lambda r: r["readiness"]["weights"].pop("consistency"), "exactly"),
        (lambda r: r["readiness"].update(last_mocks=0), "last_mocks"),
        (lambda r: r["readiness"].update(rounding="half_even"), "rounding"),
        (lambda r: r["readiness"].update(null_until_first_mock="yes"), "null_until_first_mock"),
        (lambda r: r.pop("readiness"), "no 'readiness'"),
        (lambda r: r["readiness"].update(decay="0.9"), "does not implement: \\['decay'\\]"),
    ],
)
def test_readiness_rules_it_does_not_implement_are_refused(change: Any, message: str) -> None:
    data = copy.deepcopy(RULES_DATA)
    change(data)
    with pytest.raises(GradingError, match=message):
        ReadinessRules.from_mapping(data)


@pytest.mark.parametrize(
    "mocks, coverage, minutes, message",
    [(["101"], "0", 0, "mock percent"), (["50"], "-1", 0, "coverage_percent"), (["50"], "0", -5, "minutes")],
)
def test_readiness_input_out_of_range_is_refused(mocks: list[str], coverage: str, minutes: int, message: str) -> None:
    with pytest.raises(GradingError, match=message):
        readiness([Decimal(m) for m in mocks], Decimal(coverage), minutes, READINESS)


def test_readiness_rounds_half_up_exactly() -> None:
    # 0.6*A + 0.3*C + 0.1*S = 0.6*0.5 + 0.3*0 + 0.1*2 = 0.5 → 1 (banker's rounding would give 0)
    assert readiness([Decimal("0.5")], Decimal(0), 6, READINESS) == 1


# --- every rule value reaches the result (Rule A5) ------------------------------------------------------------------
# The real rules use 1/1/0/0 and 2/1 decimals, so a hard-coded constant would pass the golden cases. These rules make
# every value distinct; expected values are worked out by hand in the comments.

OTHER_RULES = GradingRules.from_mapping(
    {**RULES_DATA, "mark_per_correct": "1.5", "bonus_mark": "2", "blank_mark": "0.5", "percent_floor": "10",
     "mark_decimals": 3, "percent_decimals": 0}
)  # fmt: skip


def test_every_grading_rule_value_is_used() -> None:
    qs = [q("a"), q("b"), q("c"), q("d", bonus=True), q("e", held=True)]
    result = grade(qs, {"a": "A", "b": "B", "d": "C", "e": "A"}, Decimal("0.25"), OTHER_RULES)
    # a right +1.5, b wrong -0.25, c blank +0.5, d bonus +2, e held: 3.75 over 4 scored → 93.75% → "94" (0 places)
    assert (result.mark_text, result.percent_text, result.scored_total) == ("3.750", "94", 4)
    assert result.by_subject["physics"].mark_text == "3.750"


def test_the_percent_floor_and_places_come_from_the_rules() -> None:
    low = grade([q("a")], {"a": "B"}, Decimal("0.25"), OTHER_RULES)
    assert (low.mark_text, low.percent_text) == ("-0.250", "10")  # -25% clamped to the floor 10
    all_held = grade([q("a", held=True)], {}, Decimal("0.25"), OTHER_RULES)
    assert (all_held.mark_text, all_held.percent_text) == ("0.000", "0")


OTHER_READINESS = ReadinessRules.from_mapping(
    {"readiness": {"weights": {"accuracy": "0.5", "coverage": "0.25", "consistency": "0.25"}, "last_mocks": 2,
                   "minutes_for_full_consistency": 600, "rounding": "half_up", "null_until_first_mock": False}}
)  # fmt: skip


def test_every_readiness_rule_value_is_used() -> None:
    # last 2 of [10, 60, 80] → A=70; C=40; S=300/600 → 50: 0.5*70 + 0.25*40 + 0.25*50 = 57.5 → 58
    assert readiness([Decimal(10), Decimal(60), Decimal(80)], Decimal(40), 300, OTHER_READINESS) == 58
    # null_until_first_mock false: no mocks → A=0: 0 + 10 + 12.5 = 22.5 → 23, not None
    assert readiness([], Decimal(40), 300, OTHER_READINESS) == 23


# --- the real demo bundles ------------------------------------------------------------------------------------------


def bundle_questions(path: Path) -> tuple[list[GradedQuestion], Decimal, dict[str, Any]]:
    bundle = json.loads(path.read_text(encoding="utf-8"))
    questions = [
        GradedQuestion(
            id=item["id"], subject=item["subject"], answer=item["answer"], held=item["held"],
            bonus=item["bonus_reason"] is not None, accepted=tuple(item.get("accepted") or ()),
            options=tuple(item["options"]),
        )
        for item in bundle["questions"]
    ]  # fmt: skip
    return questions, Decimal(str(bundle["negative_marking"])), bundle


@pytest.mark.parametrize("path", sorted(bundles_dir().glob("*.json")), ids=lambda p: p.name)
def test_every_demo_bundle_grades_its_own_answer_key_as_full_marks(path: Path) -> None:
    questions, negative, bundle = bundle_questions(path)
    key = {item.id: item.answer for item in questions if item.answer is not None}

    full = grade(questions, key, negative, RULES)
    held = sum(1 for item in bundle["questions"] if item["held"])
    assert full.scored_total == len(questions) - held
    assert full.mark == full.scored_total and full.percent_text == "100.0"
    assert full.counts.held == held and full.counts.wrong == 0

    blank = grade(questions, {}, negative, RULES)
    assert blank.mark_text == "0.00" and blank.counts.blank == blank.scored_total

    wrong = {item.id: ("B" if item.answer == "A" else "A") for item in questions}
    all_wrong = grade(questions, wrong, negative, RULES)
    assert all_wrong.mark == -negative * all_wrong.scored_total and all_wrong.percent_text == "0.0"


# --- F104: several listed options ---------------------------------------------------------------------------------


def several(qid: str, accepted: tuple[str, ...], answer: str | None = "A", *, bonus: bool = False) -> GradedQuestion:
    return GradedQuestion(id=qid, subject="physics", answer=answer, held=False, bonus=bonus, accepted=accepted)


@pytest.mark.parametrize(
    ("choice", "outcome"), [("A", "right"), ("B", "right"), ("D", "right"), ("C", "wrong"), (None, "blank")]
)
def test_any_listed_option_is_right(choice: str | None, outcome: str) -> None:
    result = grade([several("a", ("A", "B", "D"))], {"a": choice}, Decimal("0.25"), RULES)
    assert result.outcomes["a"] == outcome


@pytest.mark.parametrize(
    ("accepted", "answer", "bonus", "problem"),
    [
        (("A",), "A", False, "at least two"),
        (("A", "A"), "A", False, "repeats"),
        (("A", "E"), "A", False, "not one of A-D"),
        (("B", "C"), "A", False, "does not list its answer"),
        (("A", "B"), None, True, "does not list its answer"),  # a keyless bonus question can't list options
    ],
)
def test_a_bad_accepted_list_is_refused(
    accepted: tuple[str, ...], answer: str | None, bonus: bool, problem: str
) -> None:
    with pytest.raises(GradingError, match=problem):
        grade([several("a", accepted, answer, bonus=bonus)], {}, Decimal("0.25"), RULES)


def test_rules_without_the_several_keys_rule_are_refused() -> None:
    data = {k: v for k, v in RULES_DATA.items() if k != "multiple_keys"}
    with pytest.raises(GradingError, match="multiple_keys"):
        GradingRules.from_mapping(data)


# --- F105: five options --------------------------------------------------------------------------------------------

FIVE = ("A", "B", "C", "D", "E")


def test_e_is_a_choice_on_a_five_option_question_only() -> None:
    five = GradedQuestion(id="a", subject="math", answer="E", held=False, bonus=False, options=FIVE)
    assert grade([five], {"a": "E"}, Decimal("0.25"), RULES).outcomes["a"] == "right"
    four = q("b")
    with pytest.raises(GradingError, match="'E' for b is not one of A-D"):
        grade([four], {"b": "E"}, Decimal("0.25"), RULES)


@pytest.mark.parametrize(
    ("options", "answer", "accepted", "problem"),
    [
        (("A", "B", "C"), "A", (), "options must be A-D or A-E"),
        (("A", "B", "C", "D", "F"), "A", (), "options must be A-D or A-E"),
        (("A", "B", "C", "D"), "E", (), "not one of A-D"),
        (("A", "B", "C", "D"), "A", ("A", "E"), "not one of"),
    ],
)
def test_a_key_outside_the_questions_options_is_refused(
    options: tuple[str, ...], answer: str, accepted: tuple[str, ...], problem: str
) -> None:
    bad = GradedQuestion(
        id="a", subject="math", answer=answer, held=False, bonus=False, accepted=accepted, options=options
    )
    with pytest.raises(GradingError, match=problem):
        grade([bad], {}, Decimal("0.25"), RULES)


def test_several_keys_may_include_e_on_a_five_option_question() -> None:
    five = GradedQuestion(
        id="a", subject="math", answer="D", held=False, bonus=False, accepted=("D", "E"), options=FIVE
    )
    assert grade([five], {"a": "E"}, Decimal("0.25"), RULES).outcomes["a"] == "right"
