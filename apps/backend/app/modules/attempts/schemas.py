"""POST/GET /api/v1/attempts shapes (API_Design §3, Exam_Engine_Spec §2). Marks are decimal strings, never floats."""

import uuid
from datetime import UTC, datetime, timedelta
from typing import Annotated, Literal

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, StringConstraints, model_validator

Choice = Literal["A", "B", "C", "D", "E"]  # E only on a five-option question (F105; checked per question)
Mode = Literal["mock", "practice", "drill", "ranked"]  # `ranked` only through /api/v1/ranked (F050)
QuestionId = Annotated[str, StringConstraints(min_length=1, max_length=64)]
MarkText = Annotated[str, StringConstraints(pattern=r"^-?\d{1,5}(\.\d{1,2})?$")]
PercentText = Annotated[str, StringConstraints(pattern=r"^\d{1,3}(\.\d)?$")]
MAX_QUESTIONS = 500
# Sanity bounds (a 422 instead of an overflow 500): no attempt starts before the service existed or after 2100, and
# none lasts a week. Absolute, not "now"-relative: a phone with a wrong clock must not lose an attempt for good.
EARLIEST = datetime(2020, 1, 1, tzinfo=UTC)
LATEST = datetime(2100, 1, 1, tzinfo=UTC)
LONGEST = timedelta(days=7)


class ClientResult(BaseModel):
    """What the app's own grading showed (Dart engine); compared, never trusted."""

    model_config = ConfigDict(extra="forbid")
    mark: MarkText = Field(examples=["61.75"])
    percent: PercentText | None = Field(default=None, examples=["68.6"])


class AttemptIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    attempt_id: uuid.UUID = Field(description="Client-generated; the same id with the same payload is a safe retry")
    note_code: Annotated[str, StringConstraints(min_length=1, max_length=64)]
    release: Annotated[str, StringConstraints(min_length=1, max_length=64)]
    mode: Mode
    started_at: AwareDatetime
    submitted_at: AwareDatetime
    answers: dict[QuestionId, Choice | None] = Field(
        max_length=MAX_QUESTIONS,
        description="question id → choice or null (blank). Mock: a missing question is blank. Practice/drill: the "
        "questions shown, null if skipped.",
    )
    flags: list[QuestionId] = Field(default_factory=list, max_length=MAX_QUESTIONS)
    client_result: ClientResult | None = None

    @model_validator(mode="after")
    def _consistent(self) -> "AttemptIn":
        if self.submitted_at < self.started_at:
            raise ValueError("submitted_at is before started_at")
        if self.started_at < EARLIEST or self.submitted_at >= LATEST:
            raise ValueError("started_at and submitted_at must be between 2020 and 2100")
        if self.submitted_at - self.started_at > LONGEST:
            raise ValueError("an attempt cannot last more than 7 days")
        if len(set(self.flags)) != len(self.flags):
            raise ValueError("flags lists a question twice")
        return self


class CountsOut(BaseModel):
    right: int
    wrong: int
    blank: int
    bonus: int
    held: int


class SubjectOut(BaseModel):
    mark: str | None = Field(description="Mocks only")
    percent: str | None = Field(description="Mocks only")
    right: int
    wrong: int
    blank: int


class AttemptResult(BaseModel):
    attempt_id: uuid.UUID
    note_code: str
    release: str
    mode: Mode
    started_at: AwareDatetime
    submitted_at: AwareDatetime
    time_taken_seconds: int
    mark: str | None = Field(description="Decimal string; mocks only (practice and drill are accuracy only)")
    percent: str | None = Field(description="Decimal string; mocks only")
    scored_total: int
    full_marks: str | None = Field(
        description="Mocks of a paper with its own mark per right answer (F115): what the scored questions are worth "
        "together, as a decimal string. null: 1 each, so scored_total"
    )
    counts: CountsOut
    by_subject: dict[str, SubjectOut]
    grade_matches_client: bool | None = Field(description="null when the client sent no result, or not a mock")
    xp: int | None = Field(default=None, description="What it earned (F129); null in a list")
    course_id: str | None = Field(default=None, description="The paper's course (F132), in a list; else null")


class AnswerOut(BaseModel):
    question_id: str
    num: int
    choice: Choice | None
    outcome: Literal["right", "wrong", "blank", "held", "bonus"]
    flagged: bool


class AttemptDetail(AttemptResult):
    answers: list[AnswerOut] = Field(description="Per graded question, in paper order")


class AttemptPage(BaseModel):
    items: list[AttemptResult]
    page: int
    per_page: int
    total: int
