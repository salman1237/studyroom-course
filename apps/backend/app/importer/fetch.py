"""Polite HTTP for the question bank (docs/Content_Pipeline.md §4, network etiquette).

One request at a time, a delay between requests, `User-Agent: studyroom-course-importer`, and retries with backoff on
5xx only. A 4xx or a network error fails at once: retrying would not help and would only load the site.
"""

import time
from collections.abc import Callable
from types import TracebackType
from typing import Self

import httpx

USER_AGENT = "studyroom-course-importer"


class FetchError(RuntimeError):
    pass


def _fetch_error(url: str, problem: str) -> FetchError:
    return FetchError(
        f"ERROR  GET {url} failed: {problem}\n"
        "WHY    The importer needs the question bank site (PUBLICATIONS_BASE) to read the catalogue and set pages.\n"
        "FIX    Check the internet connection and PUBLICATIONS_BASE, open the URL in a browser, and retry later if "
        "the site is down. Offline, pass --file with a saved catalogue."
    )


class Fetcher:
    def __init__(
        self,
        base_url: str,
        *,
        delay_seconds: float = 1.0,
        retries: int = 3,
        timeout_seconds: float = 30.0,
        sleep: Callable[[float], None] = time.sleep,
    ) -> None:
        self._client = httpx.Client(
            base_url=base_url.rstrip("/"),
            headers={"User-Agent": USER_AGENT},
            timeout=timeout_seconds,
            follow_redirects=True,
        )
        self._delay = delay_seconds
        self._retries = retries
        self._sleep = sleep
        self._requested = False

    def __enter__(self) -> Self:
        return self

    def __exit__(
        self, exc_type: type[BaseException] | None, exc: BaseException | None, tb: TracebackType | None
    ) -> None:
        self.close()

    def close(self) -> None:
        self._client.close()

    def get(self, path: str) -> httpx.Response:
        """GET `path` (relative to the base URL). Returns a 2xx response or raises FetchError."""
        if self._requested:
            self._sleep(self._delay)
        self._requested = True
        url = str(self._client.build_request("GET", path).url)
        for attempt in range(self._retries + 1):
            try:
                response = self._client.get(path)
            except httpx.HTTPError as exc:
                raise _fetch_error(url, type(exc).__name__) from None
            if response.status_code < 500 or attempt == self._retries:
                break
            self._sleep(self._delay * 2**attempt)
        if not response.is_success:
            raise _fetch_error(url, f"HTTP {response.status_code}")
        return response

    def get_text(self, path: str) -> str:
        return self.get(path).text
