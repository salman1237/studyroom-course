"""What course-service keeps from Campus365 responses: only what it needs (Rule B2: no email, names, phone)."""

from dataclasses import dataclass, field

from pydantic import SecretStr


@dataclass(frozen=True)
class AccessToken:
    value: SecretStr  # repr/str print '**********', so a token never reaches a log by accident

    @classmethod
    def of(cls, raw: str) -> "AccessToken":
        return cls(SecretStr(raw))

    def bearer(self) -> str:
        return f"Bearer {self.value.get_secret_value()}"


@dataclass(frozen=True)
class Campus365User:
    uid: str  # canonical lower-case UUID
    username: str


@dataclass(frozen=True)
class LeaderboardEntry:
    rank: int
    display_name: str
    points: int
    is_current_user: bool = False


@dataclass(frozen=True)
class Leaderboard:
    timeframe: str
    entries: list[LeaderboardEntry] = field(default_factory=list)
    current_user: LeaderboardEntry | None = None
    total_participants: int | None = None
