"""Which questions go well and badly (F135). Console admins only."""

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

from app.modules.reports.schemas import ReportedField, ReportedOption

Source = Literal["papers", "bank"]


class AskedQuestion(BaseModel):
    """A question as imported, with its key. Read-only (Rule A1)."""

    source: Source
    id: str
    note_code: str | None = Field(description="Its paper; null for the question bank")
    num: int | None
    subject: str
    chapter: str | None
    passage: ReportedField | None = Field(description="The text it asks about, when it has one")
    stem: ReportedField
    svg: str | None = Field(description="A diagram of the whole question, when the source has one")
    options: list[ReportedOption]
    right: list[str] = Field(description="Every right option")
    verified: bool = Field(description="Whether the key is Campus365's own; a paper's always is")


class QuestionInsight(BaseModel):
    question: AskedQuestion
    students: int = Field(description="Students who answered it; each counts once, with their first answer")
    correct: int
    accuracy: str = Field(description="correct / students x 100, 1 decimal")
    picked: dict[str, int] = Field(description="Option -> students who chose it first")
    top_wrong: str | None = Field(description="The wrong option chosen most; null when nobody was wrong")


class QuestionInsights(BaseModel):
    items: list[QuestionInsight]
    page: int
    per_page: int
    total: int
    subjects: list[str] = Field(description="Subjects with such a question, whatever subject was asked for")
    universities: list[str] = Field(description="Codes the filter takes")


class StudentQuestion(BaseModel):
    question: AskedQuestion
    wrong: int = Field(description="Times this student answered it wrong")
    correct: int
    mastered: bool = Field(description="Their latest answer is right")
    last_at: datetime


class StudentQuestions(BaseModel):
    items: list[StudentQuestion] = Field(description="Still wrong first, then the most often wrong")
    page: int
    per_page: int
    total: int
