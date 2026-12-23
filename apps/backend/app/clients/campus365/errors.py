"""Typed Campus365 failures. Messages name the endpoint and the HTTP status only: never a token, a request or response
body, or any personal data (Rule B2), so they are safe to log and to show in an error envelope."""


class Campus365Error(Exception):
    def __init__(self, endpoint: str, detail: str) -> None:
        super().__init__(f"campus365 {endpoint}: {detail}")
        self.endpoint = endpoint
        self.detail = detail


class Campus365Unavailable(Campus365Error):  # noqa: N818 - names fixed by the campus365-call skill
    """Timeout, network error, 5xx or 429: Campus365 can't answer now. Never a reason to trust a token (§3)."""


class Campus365Unauthorized(Campus365Error):  # noqa: N818
    """401/403 on a call with a token: the token is invalid or expired."""


class Campus365InvalidCredentials(Campus365Error):  # noqa: N818
    """Login refused (4xx) or rejected before sending (email/password outside the spec's limits). Never retried."""


class Campus365RequestError(Campus365Error):
    """Another 4xx (e.g. 422 for a leaderboard timeframe Campus365 doesn't know, Q-04)."""

    def __init__(self, endpoint: str, status_code: int) -> None:
        super().__init__(endpoint, f"HTTP {status_code}")
        self.status_code = status_code


class Campus365ShapeError(Campus365Error):
    """A 2xx whose body lacks what we need. The payload is never included (it may hold tokens or personal data)."""
