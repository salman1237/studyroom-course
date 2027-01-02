"""F129: what work earns how much XP (app/domain/xp.py)."""

from datetime import UTC, datetime
from decimal import Decimal

import pytest

from app.domain.xp import first_mock, mock_counts, period_start, practice, shown_name


@pytest.mark.parametrize(
    ("percent", "points"), [("0", 20), ("61.7", 51), ("61.0", 51), ("60.9", 50), ("100", 70), ("-12.5", 20)]
)
def test_a_papers_first_mock_is_20_and_half_the_percentage(percent: str, points: int) -> None:
    assert first_mock(Decimal(percent)) == points


@pytest.mark.parametrize(("answered", "questions", "counts"), [(0, 60, False), (14, 60, False), (15, 60, True)])
def test_a_mock_handed_in_nearly_empty_earns_nothing(answered: int, questions: int, counts: bool) -> None:
    assert mock_counts(answered, questions) is counts


def test_a_question_earns_once_and_more_when_it_was_a_mistake() -> None:
    found = practice(["new", "old", "mistake", "new"], {"old"}, {"old", "mistake"}, 300)
    assert found == [("new", "right", 2), ("mistake", "fixed", 3)]


@pytest.mark.parametrize(("left", "found"), [(5, 2), (4, 2), (3, 1), (1, 0), (0, 0), (-1, 0)])
def test_the_daily_limit_is_never_passed(left: int, found: int) -> None:
    assert len(practice(["a", "b", "c"], set(), set(), left)) == found


def test_a_week_starts_on_sunday_and_a_month_on_the_first_in_bangladesh() -> None:
    # Saturday 2 January 2027, 23:59 in Dhaka, then two minutes later
    saturday, sunday = datetime(2027, 1, 2, 17, 59, tzinfo=UTC), datetime(2027, 1, 2, 18, 1, tzinfo=UTC)
    assert period_start("weekly", saturday) == datetime(2026, 12, 26, 18, tzinfo=UTC)
    assert period_start("weekly", sunday) == datetime(2027, 1, 2, 18, tzinfo=UTC)
    assert period_start("monthly", sunday) == datetime(2026, 12, 31, 18, tzinfo=UTC)
    assert period_start("all", sunday) is None


@pytest.mark.parametrize(
    ("username", "shown"),
    [("test_student", "test_student"), ("test.student@example.com", "te…"), ("a@example.com", "a…"),
     ("01700000123", "…123"), ("+880 1700-000123", "…123"), ("student2027", "student2027"), ("2027", "2027")],
)  # fmt: skip
def test_an_email_or_a_phone_number_is_never_shown_whole(username: str, shown: str) -> None:
    assert shown_name(username) == shown
