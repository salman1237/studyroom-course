"""F120: when two appearances of a question are two different tests, and when one test has two names in the file."""

import pytest

from app.domain.sittings import Sitting, different_tests, shared_listings


def places(*texts: str) -> list[Sitting]:
    return [Sitting(*text.split(" ")) for text in texts]


@pytest.mark.parametrize(
    ("given", "kept"),
    [
        (["DU A 2019-20"], ["DU A 2019-20"]),
        # another set or language of the same test
        (["DU A 2019-20", "DU A 2019-20"], ["DU A 2019-20"]),
        # another session, unit or university
        (
            ["DU A 2019-20", "DU A 2020-21", "DU D 2019-20", "JU A 2019-20"],
            ["DU A 2019-20", "DU A 2020-21", "DU D 2019-20", "JU A 2019-20"],
        ),
        # a single year that the session may be: one test under two names
        (["RU C 2017-18", "RU C 2017"], ["RU C 2017-18"]),
        (["RU C 2017", "RU C 2016-17"], ["RU C 2016-17"]),
        # a single year that no session here may be, or of another real unit: a test of its own
        (["RU C 2017", "RU C 2018-19"], ["RU C 2017", "RU C 2018-19"]),
        (["RU C 2017", "RU B 2017-18"], ["RU C 2017", "RU B 2017-18"]),
        (["RU C 2017", "RU C 2018"], ["RU C 2017", "RU C 2018"]),
        # a site's list without a unit is no test beside that university's own of the season
        (["JU Combined 2019", "JU A 2018-19"], ["JU A 2018-19"]),
        (["JU A 2018-19", "JU D 2018-19", "JU Combined 2019"], ["JU A 2018-19", "JU D 2018-19"]),
        (["JU Combined 2019", "JU General 2019"], ["JU Combined 2019"]),
        (["KUET General 2024-25", "KUET Engineering 2024-25"], ["KUET Engineering 2024-25"]),
        (["JU Combined 2019", "JU A 2016-17"], ["JU Combined 2019", "JU A 2016-17"]),
        (["JU Combined 2019", "RU A 2018-19"], ["JU Combined 2019", "RU A 2018-19"]),
        # "General" with a whole session is a test's real name (KUET has one unit)
        (["KUET General 2018-19", "KUET General 2019-20"], ["KUET General 2018-19", "KUET General 2019-20"]),
        ([], []),
    ],
)
def test_the_different_tests_by_name(given: list[str], kept: list[str]) -> None:
    assert sorted(different_tests(places(*given))) == sorted(places(*kept))


def listing(prefix: str, n: int) -> set[str]:
    return {f"{prefix}{i}" for i in range(n)}


def test_listings_that_share_a_good_part_are_one_test_whatever_their_names() -> None:
    joint, ruet, kuet, late, other = places(
        "CKRUET Engineering 2021-22", "RUET General 2021-22", "KUET General 2021-22", "BUET General 2016-17",
        "JU A 2021-22",
    )  # fmt: skip
    questions = {
        joint: listing("q", 60),
        ruet: listing("q", 9) | listing("r", 6),
        kuet: listing("q", 9) | listing("r", 6),
        late: listing("q", 30),  # as many, but five years earlier: real repeats
        other: listing("q", 2) | listing("j", 80),  # a question here and there
    }
    same = shared_listings(questions)
    assert same == {frozenset((joint, ruet)): 9, frozenset((joint, kuet)): 9, frozenset((ruet, kuet)): 15}
    size = {test: len(q) for test, q in questions.items()}
    assert sorted(different_tests([ruet, kuet, joint, other], same, size)) == sorted([joint, other])
    assert different_tests([ruet, kuet], same, size) == [kuet]
    assert sorted(different_tests([ruet, late], same, size)) == sorted([ruet, late])


def test_a_few_shared_questions_or_tiny_lists_are_no_proof() -> None:
    a, b = places("DU A 2019-20", "JU A 2019-20")
    assert shared_listings({a: listing("q", 4), b: listing("q", 4)}) == {}
    assert shared_listings({a: listing("q", 5), b: listing("q", 5)}) == {frozenset((a, b)): 5}
    assert shared_listings({a: listing("q", 100), b: listing("q", 24) | listing("x", 76)}) == {}
