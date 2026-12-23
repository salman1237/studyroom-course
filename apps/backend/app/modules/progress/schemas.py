"""GET /api/v1/me/progress shapes (FR-7, Exam_Engine_Spec §6). Percents are decimal strings, never floats."""

import uuid

from pydantic import AwareDatetime, BaseModel, Field


class SubjectProgress(BaseModel):
    subject: str
    right: int
    wrong: int
    answered: int = Field(description="right + wrong (blanks and held questions are not answers); FR-7.3 needs >= 10")
    accuracy: str | None = Field(description="right / answered x 100, 1 decimal; null before any answer")


class MockMark(BaseModel):
    attempt_id: uuid.UUID
    release: str
    mark: str
    percent: str
    submitted_at: AwareDatetime


class SetProgress(BaseModel):
    note_code: str
    mock_count: int
    best: MockMark = Field(description="Highest mark (latest on a tie), any release")
    last: MockMark = Field(description="Latest submitted mock")


class ReadinessInputs(BaseModel):
    accuracy: str | None = Field(description="A: mean percent of the last 3 mocks; null before the first mock")
    coverage: str = Field(description="C: % of the course's scorable questions answered right at least once")
    minutes_last_7_days: int = Field(description="Feeds S (consistency)")


class Progress(BaseModel):
    course_id: str
    mock_count: int
    readiness: int | None = Field(description="0-100 estimate; null until the first mock (shown as —)")
    readiness_inputs: ReadinessInputs
    by_subject: list[SubjectProgress] = Field(description="Every subject answered in this course, by subject id")
    sets: list[SetProgress] = Field(description="Sets with at least one mock, latest mock first")
