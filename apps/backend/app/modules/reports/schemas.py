"""POST /api/v1/reports and the staff list's shapes (F061, API_Design §3)."""

import uuid
from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator

from app.modules.reports.models import NOTE_MAX

Reason = Literal["wrong_answer", "wrong_question", "typo", "image", "other"]
Status = Literal["open", "done"]
Code = Annotated[str, StringConstraints(min_length=1, max_length=64)]


class ReportIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    note_code: Code
    release: Code = Field(description="The release of the set the student saw (the attempt's or the bundle's)")
    question_id: Code
    reason: Reason
    note: str | None = Field(default=None, max_length=NOTE_MAX, description="Optional; blank is no note")

    @field_validator("note")
    @classmethod
    def _blank_is_none(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None


class ReportOut(BaseModel):
    report_id: uuid.UUID
    status: Status
    created_at: datetime


class AdminReport(BaseModel):
    """One report as staff see it: the question and what was said about it, never who said it."""

    report_id: uuid.UUID
    note_code: str
    release: str
    question_id: str
    num: int
    subject_id: str
    reason: Reason
    note: str | None
    status: Status
    created_at: datetime
    updated_at: datetime = Field(description="When the student last sent it (a resend replaces reason and note)")
    reporters: int = Field(description="Open reports on this question of this set, this one included")
    done_by_username: str | None
    done_at: datetime | None


class AdminReportList(BaseModel):
    items: list[AdminReport]
