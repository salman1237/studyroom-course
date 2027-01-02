"""GET /api/v1/me/performance (F133): one student over everything course-service has stored of them."""

from datetime import date

from pydantic import BaseModel, Field


class SubjectPerformance(BaseModel):
    subject: str
    answered: int
    right: int
    accuracy: str = Field(description="right / answered x 100, 1 decimal")


class DayPerformance(BaseModel):
    day: date = Field(description="In Bangladesh")
    answered: int


class MockPerformance(BaseModel):
    count: int
    average: str | None = Field(description="Mean percent of all mocks, 1 decimal; null before the first")
    best: str | None = Field(description="Best percent, 1 decimal")


class Performance(BaseModel):
    answered: int = Field(description="Right or wrong in mocks, drills and bank practice; blank, held and questions "
                                      "whose answer is not verified are not in it")  # fmt: skip
    right: int
    accuracy: str | None = Field(description="null before any answer")
    unverified: int = Field(description="Bank questions answered whose answer is not verified: never in the accuracy")
    minutes: int = Field(description="Time in attempts and bank practices; an untimed one counts at most 180 minutes")
    mocks: MockPerformance
    drills: int = Field(description="Drill attempts handed in, one per paper a drill drew from")
    bank_practices: int
    active_days: int = Field(description="Days with an answer among the last 30, today included")
    days: list[DayPerformance] = Field(description="Those days, oldest first")
    by_subject: list[SubjectPerformance] = Field(description="Most answered first")
    xp: int
