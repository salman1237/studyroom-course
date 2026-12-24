"""The demo's courses and sets: `content/catalog/demo_sets.json` (FR-10.6, Q-11).

The file is ours (not the question bank's), so it is checked strictly: unknown keys, a duplicate id, a set naming a
missing course or itself as its twin all fail the run before anything is fetched.
"""

import json
from pathlib import Path
from typing import Literal, Self

from pydantic import BaseModel, ConfigDict, Field, ValidationError, model_validator

from app.importer.paths import demo_sets_file


class DemoSetsError(ValueError):
    pass


class _Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)


class Title(_Strict):
    en: str = Field(min_length=1)
    bn: str = Field(min_length=1)


class CourseSpec(_Strict):
    """A course row as the importer writes it: from demo_sets.json, or derived from a set's target (`import --all`)."""

    id: str = Field(min_length=1)
    university_code: str = Field(min_length=1)
    unit_code: str = Field(min_length=1)
    language: Literal["bn", "en"]
    title: Title
    is_demo: bool


class DemoCourse(CourseSpec):
    is_demo: Literal[True] = True


class DemoSet(_Strict):
    note_code: str = Field(min_length=1)
    course_id: str = Field(min_length=1)
    twin_note_code: str | None


class DemoSets(BaseModel):
    model_config = ConfigDict(extra="ignore", frozen=True)  # ignores the "$note" comment key

    courses: list[DemoCourse] = Field(min_length=1)
    sets: list[DemoSet] = Field(min_length=1)

    @model_validator(mode="after")
    def _consistent(self) -> Self:
        course_ids = [c.id for c in self.courses]
        if len(set(course_ids)) != len(course_ids):
            raise ValueError("a course id appears more than once")
        codes = [s.note_code for s in self.sets]
        if len(set(codes)) != len(codes):
            raise ValueError("a note_code appears more than once")
        for s in self.sets:
            if s.course_id not in course_ids:
                raise ValueError(f"{s.note_code}: course {s.course_id!r} is not in courses")
            if s.twin_note_code == s.note_code:
                raise ValueError(f"{s.note_code} names itself as its twin")
        return self

    def course(self, course_id: str) -> DemoCourse:
        return next(c for c in self.courses if c.id == course_id)

    def select(self, note_codes: list[str]) -> list[DemoSet]:
        """The sets to import: all of them, or the named ones (each must be a demo set)."""
        if not note_codes:
            return list(self.sets)
        known = {s.note_code: s for s in self.sets}
        missing = [code for code in note_codes if code not in known]
        if missing:
            raise DemoSetsError(
                f"ERROR  not a demo set: {', '.join(missing)}\n"
                "WHY    Note codes name demo sets: their course comes from content/catalog/demo_sets.json.\n"
                "FIX    Check the note code, add the set to content/catalog/demo_sets.json, or import every published "
                "set with --all."
            )
        return [known[code] for code in dict.fromkeys(note_codes)]

    @classmethod
    def load(cls, path: Path | None = None) -> Self:
        path = path or demo_sets_file()
        try:
            return cls.model_validate(json.loads(path.read_text(encoding="utf-8")))
        except (OSError, json.JSONDecodeError, UnicodeDecodeError, ValidationError) as exc:
            detail = str(exc).splitlines()[0] if not isinstance(exc, ValidationError) else _describe(exc)
            raise DemoSetsError(
                f"ERROR  {path.name}: {detail}\n"
                "WHY    The importer takes the demo's courses, sets and twin links from this file.\n"
                "FIX    Fix the file (see docs/Content_Pipeline.md §4); every set needs a course that is listed."
            ) from None


def _describe(exc: ValidationError) -> str:
    return "; ".join(
        f"{'.'.join(str(p) for p in e['loc']) or 'file'}: {e['msg']}"
        for e in exc.errors(include_url=False, include_input=False)
    )
