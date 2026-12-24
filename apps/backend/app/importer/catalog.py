"""The question bank's set catalogue: `GET {PUBLICATIONS_BASE}/data/dashboard_data.json` (FR-10.1).

Only the fields in docs/Content_Pipeline.md §1 are read; everything else is ignored. The site is external, so parsing
is defensive: a broken top level (no `notes[]`/`universities[]`, a duplicate note or university code) fails the whole
catalogue, while one bad note, or a bad university with its notes, is skipped and reported in `Catalog.invalid`, so one
broken entry never blocks the others.
"""

import json
from decimal import Decimal
from pathlib import Path
from typing import Any, Self
from urllib.parse import urlsplit

from pydantic import BaseModel, ConfigDict, Field, ValidationError, field_validator, model_validator

from app.importer.fetch import Fetcher

CATALOG_PATH = "/data/dashboard_data.json"
PUBLISHED = "PUBLISHED"


class CatalogError(ValueError):
    pass


_FORMAT_FIX = (
    "Open the catalogue URL and compare it with docs/Content_Pipeline.md §1. If the site changed its format, update "
    "app/importer/catalog.py and add a fixture for the new shape."
)


def _catalog_error(problem: str, fix: str = _FORMAT_FIX) -> CatalogError:
    return CatalogError(
        f"ERROR  catalogue: {problem}\n"
        "WHY    The importer chooses and checks question sets from the catalogue (dashboard_data.json notes[]).\n"
        f"FIX    {fix}"
    )


class University(BaseModel):
    model_config = ConfigDict(extra="ignore", frozen=True)

    code: str = Field(alias="university_code", min_length=1)
    name_en: str = Field(min_length=1)
    negative_marking_default: Decimal = Field(ge=0, le=1)


class CatalogNote(BaseModel):
    model_config = ConfigDict(extra="ignore", frozen=True)

    note_code: str = Field(min_length=1)
    university_code: str = Field(min_length=1)
    university_name: str | None = None
    unit_code: str = Field(min_length=1)
    unit_label: str | None = None
    academic_year: str = Field(min_length=1)
    set_label: str | None = None
    edition_version: str | None = None
    title_en: str | None = None
    title_bn: str | None = None
    subjects: list[str] | None = Field(default=None, alias="subjects_json")
    total_questions: int = Field(ge=0)
    bonus_questions: int = Field(default=0, ge=0)
    has_explanations: bool = False
    status: str = Field(min_length=1)
    latest_qa_score: Decimal | None = None
    offline_html_url: str | None = None
    local_pdf_url: str | None = None
    updated_at: str | None = None  # "YYYY-MM-DD HH:MM:SS", time zone not stated by the source: kept as text
    published_at: str | None = None

    @field_validator("total_questions", "bonus_questions", mode="before")
    @classmethod
    def _no_bool_counts(cls, value: object) -> object:
        if isinstance(value, bool):  # pydantic would read true as 1
            raise ValueError("expected a number, got a boolean")
        return value

    @field_validator("offline_html_url", "local_pdf_url")
    @classmethod
    def _relative_path_only(cls, value: str | None) -> str | None:
        # The source gives paths relative to PUBLICATIONS_BASE (Content_Pipeline §4 step 2). Anything else could make
        # the importer fetch from another host or outside the publications tree.
        if value is None:
            return value
        parts = urlsplit(value)
        if parts.scheme or parts.netloc or value.startswith(("/", "\\")) or "\\" in value:
            raise ValueError("must be a path relative to PUBLICATIONS_BASE")
        if ".." in parts.path.split("/"):
            raise ValueError("must not contain '..'")
        return value

    @field_validator("subjects", mode="before")
    @classmethod
    def _parse_subjects_json(cls, value: object) -> object:
        # The source sends a JSON *string* holding a list of subject names, or null.
        if value is None or isinstance(value, list):
            return value
        if not isinstance(value, str):
            raise ValueError("expected a JSON string")
        try:
            parsed = json.loads(value)
        except json.JSONDecodeError:
            raise ValueError("not valid JSON") from None
        if not isinstance(parsed, list):
            raise ValueError("not a JSON list")
        return parsed

    @model_validator(mode="after")
    def _published_needs_questions(self) -> Self:
        if self.is_published:
            if not self.offline_html_url:
                raise ValueError("offline_html_url is missing for a PUBLISHED set")
            if self.total_questions <= 0:
                raise ValueError("total_questions must be > 0 for a PUBLISHED set")
        return self

    @property
    def is_published(self) -> bool:
        return self.status == PUBLISHED


def _describe(exc: ValidationError) -> str:
    parts = []
    for error in exc.errors(include_url=False, include_input=False):
        field = ".".join(str(p) for p in error["loc"]) or "note"
        parts.append(f"{field}: {error['msg']}")
    return "; ".join(parts)


class Catalog:
    def __init__(
        self,
        notes: dict[str, CatalogNote],
        universities: dict[str, University],
        invalid: dict[str, str],
        generated_at_utc: str | None,
        invalid_published: frozenset[str] = frozenset(),
    ) -> None:
        self.notes = notes
        self.universities = universities
        self.invalid = invalid
        self.generated_at_utc = generated_at_utc
        self.invalid_published = invalid_published  # invalid entries whose raw status is PUBLISHED (import --all)

    @classmethod
    def from_data(cls, data: object) -> Self:
        if not isinstance(data, dict):
            raise _catalog_error("the top level is not a JSON object")
        raw_universities = data.get("universities")
        raw_notes = data.get("notes")
        if not isinstance(raw_universities, list):
            raise _catalog_error('"universities" is missing or not a list')
        if not isinstance(raw_notes, list):
            raise _catalog_error('"notes" is missing or not a list')

        # A broken university entry only invalidates the notes that use it (most listed universities have no
        # published sets yet). A duplicate code is fatal: negative marking is a grading input, never picked silently.
        universities: dict[str, University] = {}
        bad_universities: dict[str, str] = {}
        for index, raw in enumerate(raw_universities):
            code = raw.get("university_code") if isinstance(raw, dict) else None
            key = code if isinstance(code, str) and code else f"universities[{index}]"
            if key in universities or key in bad_universities:
                raise _catalog_error(
                    f"university_code {key!r} appears more than once",
                    "Ask the question bank team which entry is current; the importer never picks one itself.",
                )
            try:
                universities[key] = University.model_validate(raw)
            except ValidationError as exc:
                bad_universities[key] = _describe(exc)

        notes: dict[str, CatalogNote] = {}
        invalid: dict[str, str] = {}
        invalid_published: set[str] = set()
        seen: set[str] = set()
        for index, raw in enumerate(raw_notes):
            code = raw.get("note_code") if isinstance(raw, dict) else None
            key = code if isinstance(code, str) and code else f"notes[{index}]"
            if key in seen:
                raise _catalog_error(
                    f"note_code {key!r} appears more than once",
                    "Ask the question bank team which entry is current; the importer never picks one itself.",
                )
            seen.add(key)
            if isinstance(raw, dict) and raw.get("status") == PUBLISHED:
                invalid_published.add(key)  # dropped again below if the note turns out valid
            try:
                note = CatalogNote.model_validate(raw)
            except ValidationError as exc:
                invalid[key] = _describe(exc)
                continue
            if note.university_code in bad_universities:
                invalid[key] = (
                    f"university {note.university_code!r} is invalid ({bad_universities[note.university_code]})"
                )
                continue
            if note.university_code not in universities:
                invalid[key] = f"university_code: {note.university_code!r} is not in universities[]"
                continue
            notes[key] = note
            invalid_published.discard(key)

        generated = data.get("generated_at_utc")
        return cls(
            notes,
            universities,
            invalid,
            generated if isinstance(generated, str) else None,
            frozenset(invalid_published),
        )

    @classmethod
    def load(cls, path: Path) -> Self:
        try:
            data: Any = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError, UnicodeDecodeError) as exc:
            raise _catalog_error(
                f"cannot read {path} ({type(exc).__name__})",
                "Pass a saved copy of dashboard_data.json "
                "(e.g. content/fixtures/publications/dashboard_data.sample.json).",
            ) from None
        return cls.from_data(data)

    def published(self) -> list[CatalogNote]:
        """Published, valid sets in a stable order: university, unit, newest year first, then note code."""
        published = [n for n in self.notes.values() if n.is_published]
        published.sort(key=lambda n: n.note_code)
        published.sort(key=lambda n: n.academic_year, reverse=True)
        published.sort(key=lambda n: (n.university_code, n.unit_code))
        return published

    def get(self, note_code: str) -> CatalogNote:
        if note_code in self.notes:
            return self.notes[note_code]
        if note_code in self.invalid:
            raise _catalog_error(
                f"{note_code} is listed but invalid: {self.invalid[note_code]}",
                "Check this entry on the dashboard and ask the question bank team to fix it; then import again.",
            )
        raise _catalog_error(
            f"{note_code} is not in the catalogue",
            "Check the spelling (note codes look like DU_A_2025-26); `python -m app.importer catalog` lists them.",
        )

    def university(self, code: str) -> University:
        try:
            return self.universities[code]
        except KeyError:
            raise _catalog_error(f"university {code!r} is not in universities[]") from None

    def university_for(self, note: CatalogNote) -> University:
        return self.university(note.university_code)


def fetch_catalog(fetcher: Fetcher) -> Catalog:
    response = fetcher.get(CATALOG_PATH)
    try:
        data = response.json()
    except (json.JSONDecodeError, UnicodeDecodeError):
        raise _catalog_error(
            f"{response.url} did not return JSON",
            "Open the URL in a browser: the site may be in maintenance. Retry later, or pass --file.",
        ) from None
    return Catalog.from_data(data)
