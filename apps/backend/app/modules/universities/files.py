"""Reading the guide's content files: `content/universities/<ID>.json`, one university each (F074).

Every file must be a valid document (app/modules/universities/document.py) whose `id` is the file's name, with no
explicit nulls. A load is all or nothing: one bad file and nothing is written, so the guide never shows half of it."""

import hashlib
import json
from dataclasses import dataclass
from pathlib import Path

from pydantic import ValidationError

from app.modules.universities.document import University


class GuideFilesError(Exception):
    """The content files can't be loaded. `problems` holds one line per file problem, never file contents."""

    def __init__(self, problems: list[str]) -> None:
        super().__init__(f"{len(problems)} problem(s) in the guide's files")
        self.problems = problems


@dataclass(frozen=True)
class GuideEntry:
    university: University
    doc: dict[str, object]  # the document as JSON (dates and URLs as strings), stored and served as is
    content_hash: str


def canonical(doc: dict[str, object]) -> str:
    return json.dumps(doc, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def content_hash(doc: dict[str, object]) -> str:
    return "sha256:" + hashlib.sha256(canonical(doc).encode("utf-8")).hexdigest()


def entry(university: University) -> GuideEntry:
    doc = university.model_dump(mode="json", exclude_none=True)
    return GuideEntry(university=university, doc=doc, content_hash=content_hash(doc))


def nulls(value: object, where: str = "") -> list[str]:
    """Paths of explicit nulls in a file's JSON: an unknown fact is an absent key, so a null is a mistake."""
    if value is None:
        return [where or "(document)"]
    if isinstance(value, dict):
        return [p for k, v in value.items() for p in nulls(v, f"{where}.{k}" if where else str(k))]
    if isinstance(value, list):
        return [p for i, v in enumerate(value) for p in nulls(v, f"{where}.{i}")]
    return []


def parse_document(raw: object) -> tuple[University | None, list[str]]:
    """[raw] (parsed JSON) as a valid document, or None with one line per problem ("where: what"), never its
    contents. Used for the content files and the admin panel's saves alike (D-053: validated when written)."""
    found = nulls(raw)
    if found:
        return None, [f"{where}: null (leave the key out when a fact is unknown)" for where in found]
    try:
        return University.model_validate(raw), []
    except ValidationError as exc:
        problems = []
        for error in exc.errors():
            where = ".".join(str(p) for p in error["loc"]) or "(document)"
            problems.append(f"{where}: {error['msg']}")
        return None, problems


def read_guide(directory: Path) -> list[GuideEntry]:
    """Every university in [directory], sorted by id. Raises [GuideFilesError] listing every problem found."""
    if not directory.is_dir():
        raise GuideFilesError([f"{directory}: not a directory"])
    problems: list[str] = []
    entries: list[GuideEntry] = []
    for path in sorted(directory.glob("*.json")):
        try:
            raw = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
            problems.append(f"{path.name}: not readable JSON ({type(exc).__name__})")
            continue
        university, found = parse_document(raw)
        if university is None:
            problems += [f"{path.name}: {problem}" for problem in found]
            continue
        if university.id != path.stem:
            problems.append(f"{path.name}: id {university.id!r} differs from the file name")
            continue
        entries.append(entry(university))
    if problems:
        raise GuideFilesError(problems)
    return entries
