"""XP: what a student earns for work course-service has stored (F129, D-100). Pure functions, no clock, no database.

XP is for practising, never a mark: nothing here changes a grade, readiness or progress. Counted by fixed rules, no AI.
Days, weeks and months are Bangladesh's (UTC+6 all year); a week starts on Sunday, as Campus365's does."""

from dataclasses import dataclass
from datetime import date, datetime, time, timedelta, timezone
from decimal import ROUND_HALF_UP, Decimal
from typing import Literal

DHAKA = timezone(timedelta(hours=6))

Timeframe = Literal["weekly", "monthly", "all"]


@dataclass(frozen=True)
class XpRules:
    right: int = 2  # a practice question answered right for the first time
    fixed: int = 3  # the same, after it was answered wrong before
    mock: int = 20  # a paper's first mock, plus half its percentage
    mock_again: int = 10  # the same paper again, once a day
    both: int = 10  # a mock and a practice on one day
    practice_a_day: int = 300  # the most that practice questions earn on one day
    # A mock handed in (nearly) empty earns nothing: at least one question in this many must be answered. Not more is
    # asked, as leaving a question blank is right where a wrong answer costs marks.
    mock_answered_one_in: int = 4


RULES = XpRules()


def day_of(at: datetime) -> date:
    return at.astimezone(DHAKA).date()


def day_start(day: date) -> datetime:
    return datetime.combine(day, time.min, tzinfo=DHAKA)


def period_start(timeframe: Timeframe, now: datetime) -> datetime | None:
    """Where the board of [now] begins; None: from the beginning."""
    today = day_of(now)
    if timeframe == "weekly":
        return day_start(today - timedelta(days=(today.weekday() + 1) % 7))
    if timeframe == "monthly":
        return day_start(today.replace(day=1))
    return None


def mock_counts(answered: int, questions: int, rules: XpRules = RULES) -> bool:
    return answered > 0 and answered * rules.mock_answered_one_in >= questions


def first_mock(percent: Decimal, rules: XpRules = RULES) -> int:
    """20 and half the percentage, rounded half up; a percentage under zero (negative marking) takes nothing off."""
    half = max(percent, Decimal(0)) / 2
    return rules.mock + int(half.quantize(Decimal(1), rounding=ROUND_HALF_UP))


def practice(
    right_now: list[str], earned: set[str], mistakes: set[str], left_today: int, rules: XpRules = RULES
) -> list[tuple[str, Literal["right", "fixed"], int]]:
    """What each question of [right_now] earns, in order, until [left_today] is used up. One that has [earned] before
    earns nothing; one in [mistakes] was answered wrong before. What the limit leaves out can be earned
    on another day."""
    found: list[tuple[str, Literal["right", "fixed"], int]] = []
    for question in dict.fromkeys(right_now):
        if question in earned:
            continue
        kind: Literal["right", "fixed"] = "fixed" if question in mistakes else "right"
        points = rules.fixed if kind == "fixed" else rules.right
        if points > left_today:
            break
        left_today -= points
        found.append((question, kind, points))
    return found


def shown_name(username: str) -> str:
    """How other students see a username. One that is an email address or a phone number is never shown whole."""
    if "@" in username:
        return username[:2].rstrip("@") + "…"
    digits = [c for c in username if c.isdigit()]
    if len(digits) >= 7 and all(c.isdigit() or c in "+- " for c in username):
        return "…" + "".join(digits[-3:])
    return username
