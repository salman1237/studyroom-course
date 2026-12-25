from datetime import date, datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, SecretStr

from app.modules.universities.document import AdmissionTest, Category, Division, Ownership, Text, University


class Guide(BaseModel):
    """The whole guide, for the app to keep offline (one download, revalidated with `If-None-Match`)."""

    universities: list[University] = Field(description="Every university, sorted by id")
    updated_at: datetime | None = Field(description="When any university last changed; null for an empty guide")


class UniversitySummary(BaseModel):
    id: str = Field(examples=["DU"])
    name: Text
    short_name: Text | None
    ownership: Ownership
    category: Category
    admission_test: AdmissionTest | None
    division: Division | None
    established: int | None
    unit_count: int


class UniversityPage(BaseModel):
    items: list[UniversitySummary]
    page: int
    per_page: int
    total: int


# --- the admin panel (F077) ----------------------------------------------------------------------------------------


class AdminSignIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    email: str = Field(min_length=3, max_length=254)
    password: SecretStr = Field(min_length=1, max_length=200)


class AdminSession(BaseModel):
    token: str = Field(description="The Campus365 access token: send it as `Authorization: Bearer` to the admin routes")
    uid: str
    username: str | None


class AdminUniversityRow(BaseModel):
    id: str
    name: Text
    ownership: Ownership
    category: Category
    division: Division | None = Field(description="Null when the document has no location")
    unit_count: int = Field(description="Admission units in the document")
    oldest_check: date | None = Field(
        description="The earliest `checked` date of the document's sources: when its stalest fact was last checked"
    )
    version: str = Field(description="The document's content hash: send it back when saving")
    updated_at: datetime
    edited_by: str | None = Field(description="Campus365 uid of the last panel save; null: as loaded from the files")
    edited_at: datetime | None


class AdminDocument(BaseModel):
    doc: dict[str, Any] = Field(description="The stored document (app/modules/universities/document.py)")
    version: str
    edited_by: str | None
    edited_at: datetime | None


class AdminSave(BaseModel):
    model_config = ConfigDict(extra="forbid")

    doc: dict[str, Any] = Field(description="The whole document, validated like a content file")
    version: str | None = Field(
        description="The version this edit started from (from GET); null to add a new university"
    )


class AdminSaved(BaseModel):
    version: str
    changed: bool = Field(description="False when the document was already exactly this; nothing was recorded")


class AdminChange(BaseModel):
    id: int
    university_id: str
    action: Literal["create", "update"]
    by_uid: str
    by_username: str | None
    at: datetime
    before_hash: str | None
    after_hash: str
