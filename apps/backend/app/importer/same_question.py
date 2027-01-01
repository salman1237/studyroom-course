"""Whether a question really came in each test the master SQL names for it (F120, D-092).

The SQL joins questions by their stem alone, so "Choose the correct sentence:" is one question there, asked in 58 tests,
each with sentences of its own. Calling that "came 58 times" would be false. A stem is *open* when the question can't be
told from it: it has no words of its own (content/catalog/open_stem_words.json), or the same stem has different right
answers in the bank or in Campus365's original papers. An open stem counts only in the tests whose original paper has
these very options. Any other stem counts where the SQL says, unless that test's original paper answers it otherwise.

Nothing of a question is changed here, and what is left out stays stored."""

import html
import json
import re
import unicodedata
from collections import defaultdict
from collections.abc import Iterable, Mapping
from functools import cache
from typing import Any

from app.domain.sittings import Sitting, different_tests
from app.domain.stem_key import stem_key
from app.importer.originals import Original, Originals
from app.importer.paths import open_stem_words_file

_WORD = re.compile(r"[a-z]+|[\u0980-\u09ff]+")
_OWN = re.compile(r"[0-9$\\=\u09e6-\u09ef]")  # a number or maths: the stem says something of its own
LETTERS = ("a", "b", "c", "d")


@cache
def _open_words() -> frozenset[str]:
    return frozenset(json.loads(open_stem_words_file().read_text(encoding="utf-8"))["words"])


def no_words_of_its_own(stem: str) -> bool:
    words = _WORD.findall(unicodedata.normalize("NFC", re.sub(r"<[^>]+>", " ", stem)).casefold())
    return bool(words) and _OWN.search(stem) is None and all(w in _open_words() for w in words)


def exact(text: str) -> str:
    """A text for comparing options: unlike stem_key it keeps vowel signs and the signs of maths, which are all that
    tells the options of a spelling or a formula apart."""
    return re.sub(r"\s+", "", unicodedata.normalize("NFKC", html.unescape(re.sub(r"<[^>]+>", "", text))).casefold())


def _answer(original: Original) -> str:
    return stem_key(original.option_texts[original.answer]) if original.answer else ""


class SameQuestion:
    """Made once per load from the SQL's questions and the original papers."""

    def __init__(self, questions: Iterable[Mapping[str, Any]], originals: Originals) -> None:
        self._originals = originals
        self._answers: dict[str, set[str]] = defaultdict(set)
        for q in questions:
            self._answers[stem_key(q["stem"])].add(self._key(q))
        for paper in originals.values():
            for stem, found in paper.items():
                self._answers[stem].update(_answer(o) for o in found)

    @staticmethod
    def _key(question: Mapping[str, Any]) -> str:
        key = (question["correct_key"] or "").lower()
        return stem_key(question[f"option_{key}"] or "") if key in LETTERS else ""

    def is_open(self, question: Mapping[str, Any]) -> bool:
        different = self._answers[stem_key(question["stem"])] - {""}
        return len(different) > 1 or no_words_of_its_own(question["stem"])

    def asked_in(self, question: Mapping[str, Any], tests: list[tuple[Sitting, str]]) -> list[bool]:
        """For each of [tests] (the test, and the file its appearance came from) whether this question was in it. One
        test only: the SQL joined nothing, so it is right."""
        if len(different_tests(test for test, _ in tests)) < 2:
            return [True] * len(tests)
        stem, mine = stem_key(question["stem"]), {exact(question[f"option_{x}"] or "") for x in LETTERS}
        is_open, answer = self.is_open(question), self._key(question)
        proven: set[Sitting] = set()
        denied: set[Sitting] = set()
        for test, file in tests:
            found = self._originals.get(file, {}).get(stem)
            if not found:
                continue
            if any(mine <= {exact(text) for text in o.option_texts.values()} for o in found):
                proven.add(test)
            elif not any(_answer(o) == answer != "" for o in found):
                denied.add(test)
        # another set of the same test may hold the question, so a test proven once is proven
        return [test in proven or (not is_open and test not in denied) for test, _ in tests]
