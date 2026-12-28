"""Ranked-only papers (F050, FR-4.8, D-060): read from app/domain/ranked_sets.json, a checked copy of
content/ranked/ranked_sets.json (scripts/sync_assets.py). A malformed file stops start-up: guessing "nothing is ranked"
would serve answers that must stay on the server."""

import json
from dataclasses import dataclass
from datetime import timedelta
from pathlib import Path
from typing import Any


class RankedListError(ValueError):
    pass


@dataclass(frozen=True)
class RankedSets:
    sets: frozenset[str]
    grace: timedelta  # how long after a ranked mock's end an upload still counts as on time (Q-23: 24 h)

    def __contains__(self, note_code: object) -> bool:
        return note_code in self.sets

    @classmethod
    def from_mapping(cls, data: object) -> "RankedSets":
        if not isinstance(data, dict):
            raise RankedListError("ranked_sets.json: an object is expected")
        sets, grace = data.get("sets"), data.get("grace_hours")
        if not isinstance(sets, list) or not all(isinstance(c, str) and c for c in sets) or len(set(sets)) != len(sets):
            raise RankedListError("ranked_sets.json: sets must be a list of distinct note codes")
        if not isinstance(grace, int) or isinstance(grace, bool) or not 0 <= grace <= 168:
            raise RankedListError("ranked_sets.json: grace_hours must be a whole number of hours, 0-168")
        return cls(sets=frozenset(sets), grace=timedelta(hours=grace))


def load_ranked(path: Path) -> RankedSets:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise RankedListError(f"cannot read {path.name}: {type(exc).__name__}") from None
    return RankedSets.from_mapping(data)


def withhold_answers(bundle: dict[str, Any]) -> dict[str, Any]:
    """A ranked-only set's bundle as served before its student submits (F050): every question's `answer`,
    `explanation` and `bonus_reason` are null (a bonus reason can say which option is right); `held` stays, so the
    exam says "under review, not scored". `answers_withheld: true` marks it, so the app never grades or reviews it."""
    out = {k: v for k, v in bundle.items() if k != "questions"}
    out["answers_withheld"] = True
    out["questions"] = [
        {**{k: v for k, v in q.items() if k != "accepted"}, "answer": None, "explanation": None, "bonus_reason": None}
        for q in bundle.get("questions", [])
    ]
    return out
