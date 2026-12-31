"""Which bank questions must stay on the server because a ranked-only paper has them (F050, F111).

Decided when asked, never at load time: a ranked paper is listed before its first import, so the bank can't know it.
Left out are every question asked at the university and session of a ranked paper, and every question with the stem
of one of its questions, whatever its options look like. With no ranked paper listed nothing is read or hidden."""

import re
from dataclasses import dataclass

from sqlalchemy.ext.asyncio import AsyncSession

from app.domain.ranked import RankedSets
from app.domain.stem_key import stem_key
from app.modules.bank import repo
from app.modules.ranked import repo as ranked_repo

_NOTE_CODE = re.compile(r"(?P<university>[A-Za-z]+)_.*?(?P<start>\d{4})-(?P<end>\d{2})")


@dataclass(frozen=True)
class _Known:
    """What the last answer was worked out from: the same facts give the same questions."""

    facts: tuple[object, ...]
    hidden: frozenset[str]


_last: _Known | None = None


def places(codes: frozenset[str]) -> frozenset[tuple[str, str]]:
    """University and session of each code, also as the single years the bank writes for some papers. A code that can't
    be read raises: guessing "nowhere" would tell its answers."""
    found: set[tuple[str, str]] = set()
    for code in codes:
        match = _NOTE_CODE.match(code)
        if match is None:
            raise ValueError(f"ranked note code {code!r} names no university and session")
        start = int(match["start"])
        for session in (f"{start}-{match['end']}", str(start), str(start + 1)):
            found.add((match["university"], session))
    return frozenset(found)


async def hidden_questions(session: AsyncSession, ranked: RankedSets) -> frozenset[str]:
    global _last
    if not ranked.sets:
        return frozenset()
    families = await ranked_repo.families(session, sorted(ranked.sets))
    codes = ranked.sets.union(*families.values())
    facts = (codes, await repo.loaded_at(session), await repo.releases(session, codes))
    if _last is None or _last.facts != facts:
        keys = {stem_key(stem) for stem in await repo.paper_stems(session, codes)}
        same = {qid for qid, stem in await repo.ready_stems(session) if stem_key(stem) in keys}
        _last = _Known(facts, frozenset(same | await repo.asked_at(session, places(codes))))
    return _last.hidden
