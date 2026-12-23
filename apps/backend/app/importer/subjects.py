"""Subject strings from the question bank → one `subject_id` (docs/Content_Pipeline.md §6, FR-10.4).

The same subject arrives in many spellings and in different Unicode forms of the same Bangla text, so lookups compare
`lookup_key()` values (NFC, spaces collapsed, case-folded). Question content is never normalised (Rule A1): only keys.
Note that NFC *decomposes* the precomposed Bangla YYA U+09DF into U+09AF U+09BC (a composition exclusion),
which is the form the catalogue uses.
"""

import json
import re
import unicodedata
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Self

from app.importer.paths import subjects_file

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
        nfc = unicodedata.normalize("NFC", raw).strip()
        code_points = " ".join(f"U+{ord(c):04X}" for c in raw if ord(c) > 0x7F)
        shown = f"\n       code points: {code_points}" if code_points else ""
        super().__init__(
            f"ERROR  unknown subject {raw!r}{where}{shown}\n"
            "WHY    Every question needs a subject_id for drills and progress; the importer never guesses one.\n"
            f"FIX    Add {json.dumps(nfc, ensure_ascii=False)} (its NFC form) as an alias of the right subject in "
            "content/catalog/subjects.json. If its meaning is unclear, ask the human."
        )


@dataclass(frozen=True)
class Subject:
    id: str
    en: str
    bn: str


def _invalid(path: Path, problem: str) -> SubjectMapError:
    return SubjectMapError(
        f"ERROR  {path}: {problem}\n"
        "WHY    The importer maps every question's subject through this file.\n"
        'FIX    Each entry needs "en", "bn" and a list of "aliases" (NFC strings), and an alias may belong to one '
        "subject only."
    )


class SubjectMap:
    def __init__(self, subjects: dict[str, Subject], keys: dict[str, str]) -> None:
        self._subjects = subjects
        self._keys = keys

    @classmethod
    def load(cls, path: Path | None = None) -> Self:
        path = path or subjects_file()
        try:
            data: Any = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise _invalid(path, f"cannot read it ({type(exc).__name__})") from exc
        entries = data.get("subjects") if isinstance(data, dict) else None
        if not isinstance(entries, dict) or not entries:
            raise _invalid(path, 'missing the "subjects" object')
        subjects: dict[str, Subject] = {}
        keys: dict[str, str] = {}
        for subject_id, entry in entries.items():
            if not isinstance(entry, dict):
                raise _invalid(path, f"{subject_id!r} is not an object")
            en, bn, aliases = entry.get("en"), entry.get("bn"), entry.get("aliases")
            if not isinstance(en, str) or not isinstance(bn, str) or not en.strip() or not bn.strip():
                raise _invalid(path, f'{subject_id!r} needs non-empty "en" and "bn" labels')
            if not isinstance(aliases, list) or not all(isinstance(a, str) for a in aliases):
                raise _invalid(path, f'{subject_id!r} needs an "aliases" list of strings')
            subjects[subject_id] = Subject(id=subject_id, en=en, bn=bn)
            for alias in [en, *aliases]:
                owner = keys.setdefault(lookup_key(alias), subject_id)
                if owner != subject_id:
                    raise _invalid(path, f"alias {alias!r} belongs to both {owner!r} and {subject_id!r}")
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
