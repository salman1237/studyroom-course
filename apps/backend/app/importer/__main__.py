"""Importer CLI (docs/Content_Pipeline.md §4). `uv run python -m app.importer catalog [--file PATH]`."""

import argparse
import sys
from pathlib import Path
from typing import TextIO

from app.core.config import Settings
from app.importer.catalog import Catalog, CatalogError, CatalogNote, fetch_catalog
from app.importer.fetch import Fetcher, FetchError


def _row(note: CatalogNote) -> str:
    return (
        f"{note.note_code:<22} {note.unit_label or note.unit_code:<9} {note.academic_year:<8} "
        f"{note.set_label or '-':<7} {note.edition_version or '-':<16} {note.total_questions:>4} "
        f"{note.bonus_questions:>5}  {note.latest_qa_score if note.latest_qa_score is not None else '-':>6}  "
        f"{note.updated_at or '-'}"
    )


def _catalog(args: argparse.Namespace, stdout: TextIO, stderr: TextIO) -> int:
    if args.file:
        catalog = Catalog.load(Path(args.file))
    else:
        with Fetcher(Settings().publications_base) as fetcher:
            catalog = fetch_catalog(fetcher)
    published = catalog.published()
    header = f"{'note_code':<22} {'unit':<9} {'year':<8} {'set':<7} {'edition':<16} "
    header += f"{'qs':>4} {'bonus':>5}  {'qa':>6}  updated"
    stdout.write(header + "\n")
    for note in published:
        stdout.write(_row(note) + "\n")
    listed = len(catalog.notes) + len(catalog.invalid)
    stdout.write(f"\n{len(published)} published of {listed} listed")
    if catalog.generated_at_utc:
        stdout.write(f" (catalogue generated {catalog.generated_at_utc})")
    stdout.write("\n")
    for code, reason in sorted(catalog.invalid.items()):
        stderr.write(f"skipped {code}: {reason}\n")
    return 0


def main(argv: list[str] | None = None, *, stdout: TextIO = sys.stdout, stderr: TextIO = sys.stderr) -> int:
    parser = argparse.ArgumentParser(prog="python -m app.importer", description="Campus365 question bank importer")
    commands = parser.add_subparsers(dest="command", required=True)
    catalog = commands.add_parser("catalog", help="list published question sets")
    catalog.add_argument("--file", help="read a saved dashboard_data.json instead of fetching it")
    args = parser.parse_args(argv)
    try:
        return _catalog(args, stdout, stderr)
    except (CatalogError, FetchError) as exc:
        stderr.write(f"{exc}\n")
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
