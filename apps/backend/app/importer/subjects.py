"""Subject strings from the question bank → one `subject_id` (docs/Content_Pipeline.md §6, FR-10.4).

The same subject arrives in many spellings and in different Unicode forms of the same Bangla text, so lookups compare
`lookup_key()` values (NFC, spaces collapsed, case-folded). Question content is never normalised (Rule A1): only keys.
"""

import json
import re
import unicodedata
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Self

from app.importer.paths import SUBJECTS_FILE

_SPACES = re.compile(r"\s+")


def lookup_key(raw: str) -> str:
    return _SPACES.sub(" ", unicodedata.normalize("NFC", raw)).strip().casefold()


class SubjectMapError(ValueError):
    """`subjects.json` itself is invalid."""


class UnknownSubjectError(ValueError):
    def __init__(self, raw: str, context: str) -> None:
        self.raw = raw
        self.context = context
        where = f" ({context})" if context else ""
        super().__init__(
            f"ERROR  unknown subject {raw!r}{where}\n"
            "WHY    Every question needs a subject_id for drills and progress; the importer never guesses one.\n"
            "FIX    Add this exact string as an alias of the right subject in content/catalog/subjects.json "
            "(any Unicode form is fine). If its meaning is unclear, ask the human."
        )


@dataclass(frozen=True)
class Subject:
    id: str
    en: str
    bn: str


class SubjectMap:
    def __init__(self, subjects: dict[str, Subject], keys: dict[str, str]) -> None:
        self._subjects = subjects
        self._keys = keys

    @classmethod
    def load(cls, path: Path = SUBJECTS_FILE) -> Self:
        data: dict[str, Any] = json.loads(path.read_text(encoding="utf-8"))
        subjects: dict[str, Subject] = {}
        keys: dict[str, str] = {}
        for subject_id, entry in data["subjects"].items():
            subjects[subject_id] = Subject(id=subject_id, en=entry["en"], bn=entry["bn"])
            for alias in [subject_id, entry["en"], *entry["aliases"]]:
                key = lookup_key(alias)
                owner = keys.setdefault(key, subject_id)
                if owner != subject_id:
                    raise SubjectMapError(
                        f"ERROR  {path}: alias {alias!r} belongs to both {owner!r} and {subject_id!r}\n"
                        "WHY    A subject string must map to exactly one subject_id.\n"
                        "FIX    Keep the alias under one subject only."
                    )
        return cls(subjects, keys)

    @property
    def ids(self) -> frozenset[str]:
        return frozenset(self._subjects)

    def get(self, subject_id: str) -> Subject:
        return self._subjects[subject_id]

    def subject_id(self, raw: str, *, context: str = "") -> str:
        """The subject_id for a subject string as it appears in the catalogue or a question. `context` (e.g. the
        note code and question number) goes into the error message."""
        try:
            return self._keys[lookup_key(raw)]
        except KeyError:
            raise UnknownSubjectError(raw, context) from None
