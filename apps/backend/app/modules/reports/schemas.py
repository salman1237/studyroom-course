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


class ReportedField(BaseModel):
    """One field of the question as imported: the bundle's HTML subset (Content_Pipeline §3), maths as <tex>."""

    html: str
    latex_ok: bool = Field(description="False: a formula couldn't be converted and is shown as imported MathML")


class ReportedOption(BaseModel):
    letter: Literal["A", "B", "C", "D", "E"]
    field: ReportedField


class ReportedQuestion(BaseModel):
    """The question exactly as imported in the release the student saw, with its key. Read-only (Rule A1)."""

    id: str
    num: int
    subject: str
    stem: ReportedField
    svg: str | None = Field(description="A diagram of the whole question, when the source has one")
    options: list[ReportedOption]
    answer: str | None = Field(
        description="The key: A-D (A-E on a five-option question); null only for a held or bonus question (D-018)"
    )
    explanation: ReportedField | None
    held: bool
    bonus: bool = Field(description="Full mark to everyone: a bonus reason and not held (held wins, never scored)")
    bonus_reason: str | None = Field(description="As imported; kept on a held question too, where held wins")


class AnswerCounts(BaseModel):
    """How the stored attempts of that release answered the question (every mode)."""

    attempts: int = Field(description="Attempts of this release that hold the question")
    picked: dict[str, int] = Field(
        description="How many picked each option, A-D (and E on a five-option question; 0 when none)"
    )
    blank: int
    right: int
    wrong: int


class AdminReportDetail(BaseModel):
    report: AdminReport
    current_release: str | None = Field(
        description="The set's release students get now; differs from `report.release` after a correction"
    )
    question: ReportedQuestion
    answers: AnswerCounts
