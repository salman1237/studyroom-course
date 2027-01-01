from typing import Literal

from pydantic import BaseModel, Field


class Label(BaseModel):
    en: str
    bn: str


class CourseSummary(BaseModel):
    id: str = Field(examples=["DU-A-bn"])
    university_code: str
    unit_code: str
    language: Literal["bn", "en"]
    title: Label
    set_count: int = Field(description="Sets with an imported release")


class CoursePage(BaseModel):
    items: list[CourseSummary]
    page: int
    per_page: int
    total: int


class SetSummary(BaseModel):
    note_code: str = Field(examples=["DU_A_2025-26"])
    academic_year: str = Field(description="Sort key, newest first", examples=["2025-26"])
    year_label: Label = Field(description="As printed on the paper, from the release's bundle")
    set_label: str | None
    language: Literal["bn", "en"]
    release: str = Field(examples=["v2-2026-12-13"])
    question_count: int
    held_count: int = Field(description="Questions under review: shown, never scored")
    bonus_count: int
    bonus_only_count: int = Field(
        description="Bonus questions without an answer key (Q-14): +1 to everyone, never answered right or wrong, so "
        "left out of practice and of coverage. Included in bonus_count."
    )
    duration_min: int
    negative_marking: str = Field(description="Marks deducted per wrong answer, as a decimal string", examples=["0.25"])
    mark_per_correct: str | None = Field(
        description="The paper's own mark per right answer, as a decimal string (F115); null: 1", examples=["1.25"]
    )
    twin_note_code: str | None
    ranked: bool = Field(
        description="Ranked-only (F050): never practised; started and submitted through /api/v1/ranked, answers "
        "withheld until then"
    )


class CourseDetail(CourseSummary):
    sets: list[SetSummary]
