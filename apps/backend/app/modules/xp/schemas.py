import uuid
from typing import Annotated, Literal

from pydantic import BaseModel, Field, StringConstraints

Letter = Literal["A", "B", "C", "D", "E"]
QuestionId = Annotated[str, StringConstraints(min_length=1, max_length=80, pattern=r"^[^\x00-\x1f]+$")]


class BankPracticeIn(BaseModel):
    practice_id: uuid.UUID = Field(description="Made by the app; sending it again returns what is stored")
    course_id: str | None = Field(
        default=None, max_length=64, pattern=r"^[A-Za-z0-9_\-]+$", description="The student's target"
    )
    seconds: int = Field(default=0, ge=0, le=86_400, description="How long it took")
    answers: dict[QuestionId, Letter | None] = Field(
        min_length=1, max_length=50, description="Each question shown and done; null: skipped"
    )


class BankPracticeOut(BaseModel):
    practice_id: uuid.UUID
    right: int
    wrong: int
    skipped: int
    xp: int = Field(description="What it earned; questions whose answer is not verified yet earn nothing")


class BoardEntry(BaseModel):
    rank: int = Field(description="Equal points share a rank")
    username: str
    total_points: int
    is_current_user: bool


class BoardOut(BaseModel):
    timeframe: Literal["weekly", "monthly", "all"]
    unit: str | None = Field(description="Whose XP counts, e.g. DU-A; null: everything", examples=["DU-A"])
    entries: list[BoardEntry]
    current_user_entry: BoardEntry | None = Field(description="Mine, on whichever page; null: no XP yet, or hidden")
    total_participants: int
    points_to_next: int | None = Field(description="What I need to reach the next student above; null: none above")
    visible: bool = Field(description="Whether I am shown on the boards")


class XpRulesOut(BaseModel):
    right: int
    fixed: int
    mock: int
    mock_again: int
    both: int
    practice_a_day: int


class MyXp(BaseModel):
    total: int
    week: int
    today: int
    visible: bool
    rules: XpRulesOut


class VisibleIn(BaseModel):
    visible: bool
