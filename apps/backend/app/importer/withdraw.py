"""`import --all`: hide the sets the question bank withdrew (Q-25, F079, docs/Content_Pipeline.md §4).

A stored set that is PUBLISHED here but no longer PUBLISHED in the catalogue (another status, or gone from it) takes
the catalogue's status (`WITHDRAWN` when it is gone). Every course-service read shows only PUBLISHED sets
(courses/repo.py `visible_sets`), so it leaves the course lists, the bundle route and practice; attempts on it and
their results stay, and the bundle route still serves its releases to a learner who has an attempt on it.
Nothing is deleted: a set published again is imported as usual and its status is PUBLISHED again.

Not withdrawn: a set whose catalogue entry is invalid (its status is unknown, so the parser, not the bank, may be at
fault). Nothing at all is withdrawn when an invalid entry has no readable note code: it may be any stored set.
Refused: hiding more than half of the stored PUBLISHED sets (and more than `MASS_LIMIT`) in one run: a truncated
catalogue is far more likely than the bank withdrawing most of its papers overnight
(`import --all --allow-mass-withdrawal` does it anyway).
"""

from dataclasses import dataclass, field

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.importer.catalog import PUBLISHED, Catalog
from app.importer.store import lock_set
from app.modules.content.models import QuestionSet

WITHDRAWN = "WITHDRAWN"  # the status of a set that is gone from the catalogue
MASS_LIMIT = 5  # up to this many sets may always be withdrawn in one run


@dataclass
class Withdrawal:
    withdrawn: list[dict[str, str]] = field(default_factory=list)  # [{note_code, status}]
    refused: str | None = None  # ERROR/WHY/FIX when the run would hide too many sets


def withdrawn_status(catalog: Catalog, note_code: str) -> str | None:
    """The status a stored PUBLISHED set takes after this catalogue, or None to leave it as it is."""
    if note_code in catalog.invalid or any(key.startswith("notes[") for key in catalog.invalid):
        return None
    note = catalog.notes.get(note_code)
    if note is None:
        return WITHDRAWN
    return None if note.is_published else note.status


async def withdraw_sets(
    session: AsyncSession, catalog: Catalog, *, allow_mass: bool = False, keep: frozenset[str] = frozenset()
) -> Withdrawal:
    """Mark the withdrawn sets in one transaction (the caller's session must not be in one). `keep`: the papers of our
    own file (F115), which the catalogue never listed."""
    result = Withdrawal()
    async with session.begin():
        published = list(await session.scalars(select(QuestionSet.note_code).where(QuestionSet.status == PUBLISHED)))
        plan = {
            code: status
            for code in published
            if code not in keep and (status := withdrawn_status(catalog, code)) is not None
        }
        listed = len([code for code in published if code not in keep])  # ours can't be withdrawn: they don't count
        if not allow_mass and len(plan) > MASS_LIMIT and 2 * len(plan) > listed:
            result.refused = (
                f"ERROR  catalogue: {len(plan)} of {listed} published sets would be withdrawn\n"
                "WHY    A catalogue that lost most of its papers is far more likely truncated or broken than the "
                "question bank withdrawing them overnight; hiding them would empty the app for every student.\n"
                "FIX    Nothing was hidden. Open the catalogue URL and compare it with the stored sets; if the bank "
                "really withdrew them, run import --all --allow-mass-withdrawal once."
            )
            return result
        for code in sorted(plan):
            await lock_set(session, code)
            row = await session.get(QuestionSet, code, with_for_update=True, populate_existing=True)
            if row is None or row.status != PUBLISHED:
                continue  # changed by another importer since the read above
            row.status = plan[code]
            result.withdrawn.append({"note_code": code, "status": plan[code]})
    return result
