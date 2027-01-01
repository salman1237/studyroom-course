from typing import Literal

from pydantic import BaseModel, Field

from app.modules.courses.schemas import Label

Letter = Literal["A", "B", "C", "D", "E"]


class BankUniversity(BaseModel):
    code: str = Field(examples=["DU"])
    name: Label
    questions: int = Field(description="Ready questions asked there at least once")
    verified: int = Field(description="Of those, the ones whose answer is Campus365's own")


class BankUniversities(BaseModel):
    items: list[BankUniversity] = Field(description="Most questions first")
    questions: int = Field(description="Ready questions in the whole bank; one asked at two universities counts once")


class BankChapter(BaseModel):
    name: str = Field(description="As the bank names it; send it back unchanged")
    questions: int


class BankSubject(BaseModel):
    id: str = Field(examples=["physics"])
    questions: int
    verified: int
    chapters: list[BankChapter] = Field(description="Most questions first; a question not sorted into one is in none")


class BankSubjects(BaseModel):
    items: list[BankSubject]


class Rich(BaseModel):
    """A text as the bundle's rich fields: clean HTML with `<tex>` maths."""

    html: str
    latex_ok: bool


class Asked(BaseModel):
    university: str
    unit: str
    session: str


class BankQuestionOut(BaseModel):
    id: str
    subject: str
    chapter: str | None
    language: Literal["bn", "en"]
    stem: Rich
    passage: Rich | None
    options: dict[Letter, Rich] = Field(description="A-D, or A-E")
    answer: Letter
    accepted: list[Letter] | None = Field(description="Every right option when the paper accepts several, else null")
    explanation: Rich | None
    verified: bool = Field(description="False: say that the answer is not verified yet")
    asked: list[Asked] = Field(description="The different tests it came in, newest first")
    times_asked: int = Field(
        description="How many they are: 2 or more is a repeated question; 0 when none is known for sure"
    )


class BankQuestions(BaseModel):
    items: list[BankQuestionOut]
    page: int
    per_page: int
    total: int
