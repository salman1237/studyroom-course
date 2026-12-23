"""Readiness estimate 0-100 (docs/Exam_Engine_Spec.md §6). Pure; numbers from rules.json `readiness` (Rule A5).

readiness = round_half_up(w_a·A + w_c·C + w_s·S), where A = mean percent of the last `last_mocks` mocks, C = coverage
percent, S = min(100, minutes in the last 7 days / `minutes_for_full_consistency` x 100). None until the first mock
(shown as "—", never 0). Exact arithmetic (Fraction), so Python and Dart agree on every half.
"""

import math
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from decimal import Decimal
from fractions import Fraction
from typing import Any

from app.domain.grading import GradingError, parse_decimal

WEIGHTS = ("accuracy", "coverage", "consistency")
KEYS = frozenset({"weights", "last_mocks", "minutes_for_full_consistency", "rounding", "null_until_first_mock"})


def _positive_int(value: Any, what: str) -> int:
    if not isinstance(value, int) or isinstance(value, bool) or value < 1:
        raise GradingError(f"readiness {what} must be a positive integer, got {value!r}")
    return value


def _percent(value: Decimal, what: str) -> Fraction:
    if not value.is_finite() or not 0 <= value <= 100:
        raise GradingError(f"{what} must be 0-100, got {value}")
    return Fraction(value)


@dataclass(frozen=True)
class ReadinessRules:
    accuracy: Fraction
    coverage: Fraction
    consistency: Fraction
    last_mocks: int
    minutes_for_full_consistency: int
    null_until_first_mock: bool

    @classmethod
    def from_mapping(cls, rules: Mapping[str, Any]) -> "ReadinessRules":
        data = rules.get("readiness")
        if not isinstance(data, dict):
            raise GradingError("rules has no 'readiness' object")
        unknown = sorted(set(data) - KEYS)
        if unknown:
            raise GradingError(f"readiness has keys this engine does not implement: {unknown}")
        if data.get("rounding") != "half_up":
            raise GradingError(f"readiness rounding must be 'half_up', got {data.get('rounding')!r}")
        weights = data.get("weights")
        if not isinstance(weights, dict) or set(weights) != set(WEIGHTS):
            raise GradingError(f"readiness weights must be exactly {list(WEIGHTS)}, got {weights!r}")
        w = {k: Fraction(parse_decimal(weights[k], f"readiness weight {k}")) for k in WEIGHTS}
        if any(v < 0 for v in w.values()) or sum(w.values()) != 1:
            raise GradingError(f"readiness weights must be >= 0 and sum to 1, got {weights!r}")
        null_until = data.get("null_until_first_mock")
        if not isinstance(null_until, bool):
            raise GradingError(f"readiness null_until_first_mock must be true or false, got {null_until!r}")
        return cls(
            accuracy=w["accuracy"],
            coverage=w["coverage"],
            consistency=w["consistency"],
            last_mocks=_positive_int(data.get("last_mocks"), "last_mocks"),
            minutes_for_full_consistency=_positive_int(
                data.get("minutes_for_full_consistency"), "minutes_for_full_consistency"
            ),
            null_until_first_mock=null_until,
        )


def readiness(
    mock_percents_oldest_first: Sequence[Decimal],
    coverage_percent: Decimal,
    minutes_last_7_days: int,
    rules: ReadinessRules,
) -> int | None:
    if isinstance(minutes_last_7_days, bool) or minutes_last_7_days < 0:
        raise GradingError(f"minutes_last_7_days must be >= 0, got {minutes_last_7_days!r}")
    mocks = [_percent(p, "a mock percent") for p in mock_percents_oldest_first]
    coverage = _percent(coverage_percent, "coverage_percent")
    if not mocks and rules.null_until_first_mock:
        return None
    last = mocks[-rules.last_mocks :]
    accuracy = sum(last, Fraction(0)) / len(last) if last else Fraction(0)
    consistency = min(Fraction(100), Fraction(minutes_last_7_days * 100, rules.minutes_for_full_consistency))
    value = rules.accuracy * accuracy + rules.coverage * coverage + rules.consistency * consistency
    return math.floor(value + Fraction(1, 2))  # half-up; value is never negative
