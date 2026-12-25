"""GET /api/v1/me/corrections shapes (F052, API_Design §3). Marks are decimal strings, never floats."""

import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field


class CorrectionOut(BaseModel):
    correction_id: uuid.UUID
    attempt_id: uuid.UUID
    note_code: str
    course_id: str
    mode: Literal["mock", "practice", "drill", "ranked"]
    from_release: str
    to_release: str
    old_mark: str | None = Field(description="Mocks only", examples=["58.00"])
    new_mark: str | None = Field(description="Mocks only", examples=["59.25"])
    old_percent: str | None = Field(description="Mocks only")
    new_percent: str | None = Field(description="Mocks only")
    corrected_question_ids: list[str] = Field(description="The corrected questions this attempt was graded on")
    created_at: datetime


class CorrectionList(BaseModel):
    items: list[CorrectionOut]
