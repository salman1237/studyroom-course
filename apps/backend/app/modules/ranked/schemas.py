"""/api/v1/ranked shapes (F050, API_Design §2)."""

import uuid
from typing import Any

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field

from app.modules.attempts.schemas import MAX_QUESTIONS, AttemptResult, Choice, QuestionId


class RankedStart(BaseModel):
    attempt_id: uuid.UUID = Field(description="Submit with this id")
    note_code: str
    release: str
    started_at: AwareDatetime = Field(description="The server's clock: the ranked mock's timer runs from here")
    ends_at: AwareDatetime = Field(description="started_at + the paper's duration")
    upload_by: AwareDatetime = Field(description="ends_at + the grace window: a later upload is graded, not ranked")
    server_time: AwareDatetime = Field(description="Now on the server, to set the phone's timer against its clock")
    bundle: dict[str, Any] = Field(description="The paper without answers, explanations or bonus reasons")


class RankedSubmitIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    attempt_id: uuid.UUID
    release: str = Field(min_length=1, max_length=64)
    submitted_at: AwareDatetime = Field(description="When the student handed in, on the server's clock (the app adds "
                                        "the offset it measured at start)")  # fmt: skip
    answers: dict[QuestionId, Choice | None] = Field(
        max_length=MAX_QUESTIONS, description="A missing question is blank"
    )
    flags: list[QuestionId] = Field(default_factory=list, max_length=MAX_QUESTIONS)


class RankedResult(AttemptResult):
    on_time: bool = Field(description="Handed in by ends_at and received by upload_by: it counts as ranked")
    bundle: dict[str, Any] = Field(description="The paper with its answers and explanations, released now")
