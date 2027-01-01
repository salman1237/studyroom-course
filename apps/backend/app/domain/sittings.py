"""In which different admission tests a question of the bank came (F120, D-092).

A test is a university, a unit and a session; another set, shift or language version of it is the same test. The
client's file also lists one test under several names, and a question that came once must not look repeated for it:

- a single year ("2017") beside a session it may be (2017-18, or 2016-17 held in 2017) of the same unit, and a listing
  of no real unit ("Combined", "General") beside any unit of that university in the same season;
- two listings of about the same time that share a good part of their questions, whatever they are called: a joint exam
  under each university's name, one paper under two unit letters, a site's own selection of a paper."""

import re
from collections import Counter, defaultdict
from collections.abc import Collection, Iterable, Mapping
from typing import NamedTuple

_YEAR = re.compile(r"\d{4}")
_SESSION = re.compile(r"(\d{4})-\d{2}")
_NO_UNIT = frozenset({"Combined", "General"})
# Two different tests of one season don't share this much; a real repeat is a question here and there.
SHARED_PART = 0.25
SHARED_LEAST = 5


class Sitting(NamedTuple):
    university: str
    unit: str
    session: str


def _starts(session: str) -> frozenset[int]:
    """The years its session may have started in; none when it names none."""
    if match := _SESSION.fullmatch(session):
        return frozenset({int(match[1])})
    if _YEAR.fullmatch(session):
        return frozenset({int(session), int(session) - 1})
    return frozenset()


def same_season(a: Sitting, b: Sitting) -> bool:
    return bool(_starts(a.session) & _starts(b.session))


def _one_year(p: Sitting) -> bool:
    return _YEAR.fullmatch(p.session) is not None


def same_by_name(a: Sitting, b: Sitting) -> bool:
    if a == b:
        return True
    if a.university != b.university or not same_season(a, b):
        return False
    if a.unit == b.unit:
        return not (_one_year(a) and _one_year(b))  # "2017" and "2018" of one unit are two years of it
    return a.unit in _NO_UNIT or b.unit in _NO_UNIT


def shared_listings(
    questions_of: Mapping[Sitting, Collection[str]], part: float = SHARED_PART
) -> dict[frozenset[Sitting], int]:
    """The pairs of listings that are one test by their questions, and how many they share."""
    tests_of: dict[str, list[Sitting]] = defaultdict(list)
    for test, questions in questions_of.items():
        for question in set(questions):
            tests_of[question].append(test)
    shared: Counter[frozenset[Sitting]] = Counter()
    for tests in tests_of.values():
        for i, a in enumerate(tests):
            for b in tests[i + 1 :]:
                shared[frozenset((a, b))] += 1
    found = {}
    for pair, n in shared.items():
        a, b = pair
        smaller = min(len(set(questions_of[a])), len(set(questions_of[b])))
        near = any(abs(x - y) <= 1 for x in _starts(a.session) for y in _starts(b.session))
        if near and n >= SHARED_LEAST and n >= part * smaller:
            found[pair] = n
    return found


def different_tests(
    places: Iterable[Sitting], same: Collection[frozenset[Sitting]] = (), size: Mapping[Sitting, int] | None = None
) -> list[Sitting]:
    """One name for each different test among [places]. Of two names for one test the fuller stays: a session before a
    single year, a real unit before none, the listing with more questions."""
    sizes = size or {}

    def fuller(p: Sitting) -> tuple[bool, bool, int, Sitting]:
        return (_one_year(p), p.unit in _NO_UNIT, -sizes.get(p, 0), p)

    kept: list[Sitting] = []
    for place in sorted(set(places), key=fuller):
        if not any(same_by_name(place, k) or frozenset((place, k)) in same for k in kept):
            kept.append(place)
    return kept
