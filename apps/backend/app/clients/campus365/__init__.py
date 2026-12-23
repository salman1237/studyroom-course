"""The one place course-service calls the Campus365 API (Rules I1-I3; docs/Campus365_Integration.md)."""

from app.clients.campus365.client import Campus365Client
from app.clients.campus365.errors import (
    Campus365Error,
    Campus365InvalidCredentials,
    Campus365RequestError,
    Campus365ShapeError,
    Campus365Unauthorized,
    Campus365Unavailable,
)
from app.clients.campus365.models import AccessToken, Campus365User, Leaderboard, LeaderboardEntry

__all__ = [
    "AccessToken",
    "Campus365Client",
    "Campus365Error",
    "Campus365InvalidCredentials",
    "Campus365RequestError",
    "Campus365ShapeError",
    "Campus365Unauthorized",
    "Campus365Unavailable",
    "Campus365User",
    "Leaderboard",
    "LeaderboardEntry",
]
