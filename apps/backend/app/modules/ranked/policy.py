"""Which papers are ranked-only (F050, D-060). A paper and its language twin (Q-24) are one paper, so they are one
ranked mock: either is ranked when either is listed in ranked_sets.json, both have their answers withheld, neither is
ever a mock, practice or drill paper, and the learner takes it once, in either language."""

from collections.abc import Collection

from sqlalchemy.ext.asyncio import AsyncSession

from app.domain.ranked import RankedSets
from app.modules.ranked import repo


async def ranked_family(session: AsyncSession, ranked: RankedSets, note_code: str) -> frozenset[str]:
    """The ranked mock [note_code] belongs to: it and its twin when either is listed; empty when it isn't ranked."""
    if not ranked.sets:
        return frozenset()
    family = (await repo.families(session, [note_code]))[note_code]
    return family if family & ranked.sets else frozenset()


async def ranked_among(session: AsyncSession, ranked: RankedSets, codes: Collection[str]) -> set[str]:
    """The ranked ones among [codes] (each, or its twin, listed)."""
    if not ranked.sets or not codes:
        return set()
    return {c for c, family in (await repo.families(session, codes)).items() if family & ranked.sets}
