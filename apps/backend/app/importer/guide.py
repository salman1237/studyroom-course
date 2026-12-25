"""`python -m app.importer guide`: loads the university admission guide from content/universities/ (F074).

With `--check` it only validates the files (CI: scripts/verify.sh). Otherwise it makes `guide_university` hold
exactly the files' universities in one transaction, or nothing if any file is invalid; universities last saved in the
admin panel (F077) are left as the admins left them unless `--replace-panel-edits`."""

from datetime import UTC, datetime
from pathlib import Path
from typing import TextIO

from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.universities import repo
from app.modules.universities.files import GuideEntry, GuideFilesError, read_guide


def check(directory: Path, stdout: TextIO, stderr: TextIO) -> list[GuideEntry] | None:
    """The files' universities, or None after writing every problem to [stderr]."""
    try:
        entries = read_guide(directory)
    except GuideFilesError as exc:
        stderr.write(f"ERROR  the guide's files are not valid ({len(exc.problems)} problem(s)):\n")
        for problem in exc.problems:
            stderr.write(f"  {problem}\n")
        stderr.write(
            "WHY    A load is all or nothing, so the app never shows half the data; every fact needs a source.\n"
            "FIX    Correct the files (schema: app/modules/universities/document.py, content/universities/README.md).\n"
        )
        return None
    public = sum(1 for e in entries if e.university.profile.ownership == "public")
    stdout.write(f"guide: {len(entries)} universities ({public} public, {len(entries) - public} private) valid\n")
    return entries


class EmptyGuideError(Exception):
    """A load of no universities, which would empty the guide, without `--allow-empty`."""


async def load(
    session: AsyncSession,
    entries: list[GuideEntry],
    stdout: TextIO,
    *,
    allow_empty: bool = False,
    replace_panel_edits: bool = False,
) -> None:
    """Writes [entries]. Universities last saved in the admin panel (F077) are kept as the admins left them, and
    counted, unless [replace_panel_edits]."""
    if not entries and not allow_empty:
        raise EmptyGuideError("no university files to load")
    added, changed, removed, kept = await repo.replace_all(
        session, entries, datetime.now(UTC), replace_panel_edits=replace_panel_edits
    )
    await session.commit()
    line = f"guide: {added} added, {changed} changed, {removed} removed"
    if kept:
        line += f", {kept} kept as edited in the admin panel (--replace-panel-edits to overwrite them)"
    stdout.write(line + "\n")
