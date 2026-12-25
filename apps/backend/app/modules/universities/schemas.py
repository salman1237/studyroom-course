from datetime import datetime

from pydantic import BaseModel, Field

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
