"""F120: in which of the tests the SQL names a question really came. The SQL joins by the stem alone."""

from typing import Any

import pytest

from app.domain.sittings import Sitting
from app.domain.stem_key import stem_key
from app.importer.originals import Original
from app.importer.same_question import SameQuestion, no_words_of_its_own

MINE = ("Mass", "Force", "Time", "Work")
OTHERS = ("Speed", "Velocity", "Heat", "Power")


def question(stem: str, options: tuple[str, ...] = MINE, key: str | None = "B") -> dict[str, Any]:
    return {"stem": stem, "correct_key": key, **{f"option_{x}": o for x, o in zip("abcd", options, strict=True)}}


def original(file: str, options: tuple[str, ...], answer: str | None = "B") -> Original:
    texts = dict(zip("ABCD", options, strict=True))
    return Original(
        file=file, stem=None, options=dict.fromkeys(texts), option_texts=texts, answer=answer, accepted=(),
        state="verified", note="", passage=None, has_passage=False, needs_figure=False,
    )  # fmt: skip


def asked(
    q: dict[str, Any], papers: dict[str, tuple[str, ...]], *names: str, bank: tuple[dict[str, Any], ...] = ()
) -> dict[str, bool]:
    """[names] are tests written "DU A 2019-20"; [papers]: the options in the originals of some of them."""
    originals = {name: {stem_key(q["stem"]): [original(name, options)]} for name, options in papers.items()}
    tests = [(Sitting(*name.split(" ")), name) for name in names]
    return dict(zip(names, SameQuestion([q, *bank], originals).asked_in(q, tests), strict=True))


@pytest.mark.parametrize(
    ("stem", "is_open"),
    [
        ("Choose the correct sentence:", True),
        ("Which one of the following is <i>correctly</i> spelt?", True),
        ("শুদ্ধ বানান কোনটি?", True),
        ("নিচের কোনটি সঠিক নয়?", True),
        ("Which one is a vector?", False),
        ("x = 2 হলে নিচের কোনটি সঠিক?", False),
        ("টর্কের মাত্রা কোনটি?", False),
        ("$x$", False),
    ],
)
def test_stems_without_words_of_their_own(stem: str, is_open: bool) -> None:
    assert no_words_of_its_own(stem) is is_open


def test_an_open_stem_counts_only_where_the_paper_has_these_options() -> None:
    q = question("Choose the correct sentence:")
    found = asked(q, {"DU A 2019-20": MINE, "JU C 2020-21": OTHERS}, "DU A 2019-20", "JU C 2020-21", "RU B 2018-19")
    assert found == {"DU A 2019-20": True, "JU C 2020-21": False, "RU B 2018-19": False}  # RU: nobody knows


def test_a_stem_with_different_right_answers_is_open_too() -> None:
    q = question("Which one is a vector?")
    other = question("Which one is a vector?", OTHERS)
    assert asked(q, {}, "DU A 2019-20", "JU C 2020-21") == {"DU A 2019-20": True, "JU C 2020-21": True}
    assert asked(q, {}, "DU A 2019-20", "JU C 2020-21", bank=(other,)) == {"DU A 2019-20": False, "JU C 2020-21": False}


def test_a_stem_of_its_own_counts_where_the_sql_says() -> None:
    q = question("What changes the speed of a body?")
    found = asked(q, {"JU C 2020-21": ("Colour", "Force", "Smell", "Taste")}, "DU A 2019-20", "JU C 2020-21")
    assert found == {"DU A 2019-20": True, "JU C 2020-21": True}  # other wrong options, the same question
    # that paper answers it otherwise; then its stem is open, and only a paper's proof counts
    found = asked(q, {"JU C 2020-21": OTHERS, "DU A 2019-20": MINE}, "DU A 2019-20", "JU C 2020-21", "RU B 2018-19")
    assert found == {"DU A 2019-20": True, "JU C 2020-21": False, "RU B 2018-19": False}


def test_one_test_only_is_never_doubted() -> None:
    q = question("Choose the correct sentence:")
    assert asked(q, {}, "DU A 2019-20") == {"DU A 2019-20": True}
    assert asked(q, {}, "RU C 2017-18", "RU C 2017") == {"RU C 2017-18": True, "RU C 2017": True}


def test_a_set_that_proves_it_proves_the_test() -> None:
    q = question("Choose the correct sentence:")
    originals = {
        "set 1": {stem_key(q["stem"]): [original("set 1", OTHERS)]},
        "set 2": {stem_key(q["stem"]): [original("set 2", MINE)]},
    }
    du, ju = Sitting("DU", "A", "2019-20"), Sitting("JU", "C", "2020-21")
    assert SameQuestion([q], originals).asked_in(q, [(du, "set 1"), (du, "set 2"), (ju, "")]) == [True, True, False]


def test_options_are_compared_to_the_sign() -> None:
    """Spelling options differ by a vowel sign only, and maths by a plus or a minus."""
    q = question("শুদ্ধ বানান কোনটি?", ("মুমূর্ষু", "মুমুর্ষু", "মূমুর্ষু", "মূমূর্ষু"))
    other = ("মুমূর্ষু", "মুমুর্ষূ", "মূমুর্ষু", "মূমূর্ষূ")
    found = asked(q, {"DU A 2019-20": other, "JU C 2020-21": q_options(q)}, "DU A 2019-20", "JU C 2020-21")
    assert found == {"DU A 2019-20": False, "JU C 2020-21": True}


def q_options(q: dict[str, Any]) -> tuple[str, ...]:
    return tuple(f" {q[f'option_{x}']} " for x in "abcd")  # spaces don't matter
