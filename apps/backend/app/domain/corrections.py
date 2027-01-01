"""Which questions a new release of a set corrects, and whether attempts on the old release can be re-graded on it
(FR-16, docs/Content_Pipeline.md §8, D-047). Pure: no FastAPI, no SQLAlchemy.

A correction changes how a question is marked: its answer key, its held flag, or whether it is a bonus question.
A stored attempt keeps the student's choices (letters), so re-grading it on the new release is fair only when each
letter still means what the student saw:
- both releases have exactly the same question ids (a question added or removed would change `scored_total` for
  reasons that have nothing to do with the student), and
- every corrected question kept its stem, options and figure word for word (a reordered or reworded question with a
  new key is a different question; the student's letter can't be carried over), and
- the negative marking is the same (a changed penalty is not a corrected answer; the student is told only about
  corrected answers).
Otherwise the attempt stays graded on its own release (`comparable` is False, with the reason). Questions that changed
in what the student read without a marking change are listed in `reworded`: an attempt that answered one of them is
not moved either (review would show the student's letter against text they never saw).
"""

from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from decimal import Decimal
from typing import Any


@dataclass(frozen=True)
class ReleaseQuestion:
    id: str
    stem: str
    options: tuple[str, ...]  # A, B, C, D (and E on a five-option question, F105)
    answer: str | None
    held: bool
    bonus: bool
    svg: str | None = None  # the question's figure, as stored
    accepted: tuple[str, ...] = ()  # F104: several right options (empty: only `answer`)

    @property
    def marking(self) -> tuple[str | None, bool, bool, tuple[str, ...]]:
        return (self.answer, self.held, self.bonus, tuple(sorted(self.accepted)))  # the set of right options

    @property
    def seen(self) -> tuple[str, tuple[str, ...], str | None]:
        """What the student read: stem, options and figure."""
        return (self.stem, self.options, self.svg)


@dataclass(frozen=True)
class Comparison:
    comparable: bool
    corrected: frozenset[str]  # questions whose marking changed (empty when nothing affects marks)
    reason: str | None = None  # why the releases can't be compared, if they can't
    reworded: frozenset[str] = frozenset()  # questions whose text or figure changed but not their marking


def questions_from_bundle(bundle: Mapping[str, Any]) -> list[ReleaseQuestion]:
    """The parts of a stored bundle (Content_Pipeline §3) that decide marking and what the student read."""
    return [
        ReleaseQuestion(
            id=q["id"],
            stem=q["stem"]["html"],
            options=tuple(q["options"][k]["html"] for k in "ABCDE" if k in q["options"]),  # E: F105
            answer=q["answer"],
            held=bool(q["held"]) or q.get("not_scored") is not None,  # F106: graded as held
            bonus=q.get("bonus_reason") is not None,
            svg=q.get("svg"),
            accepted=tuple(q.get("accepted") or ()),
        )
        for q in bundle["questions"]
    ]


def compare_releases(
    old: Iterable[ReleaseQuestion],
    new: Iterable[ReleaseQuestion],
    *,
    negative_marking: tuple[Decimal, Decimal] | None = None,
    mark_per_correct: tuple[Decimal | None, Decimal | None] = (None, None),
) -> Comparison:
    """[negative_marking]: the old and new release's penalty per wrong answer (None: the same). [mark_per_correct]:
    their own mark per right answer (F115; None: 1)."""
    before = {q.id: q for q in old}
    after = {q.id: q for q in new}
    if before.keys() != after.keys():
        added, removed = len(after.keys() - before.keys()), len(before.keys() - after.keys())
        return Comparison(False, frozenset(), f"questions differ ({added} added, {removed} removed)")
    corrected = frozenset(qid for qid in before if before[qid].marking != after[qid].marking)
    changed = frozenset(qid for qid in before if before[qid].seen != after[qid].seen)
    if negative_marking is not None and negative_marking[0] != negative_marking[1]:
        old_nm, new_nm = negative_marking
        return Comparison(False, corrected, f"negative marking changed ({old_nm} → {new_nm})", changed - corrected)
    old_mark, new_mark = (Decimal(1) if m is None else m for m in mark_per_correct)
    if old_mark != new_mark:
        why = f"mark per right answer changed ({old_mark} → {new_mark})"
        return Comparison(False, corrected, why, changed - corrected)
    reworded = sorted(corrected & changed)
    if reworded:
        return Comparison(
            False, corrected, f"corrected question(s) also reworded: {', '.join(reworded[:5])}", changed - corrected
        )
    return Comparison(True, corrected, None, changed - corrected)
