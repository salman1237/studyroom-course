"""In-process cache of verified identities (Campus365_Integration §3 step 2).

Keyed by `sha256(token)`: the raw token is never stored. Entries expire after `C365_ME_CACHE_SECONDS` (0 disables the
cache). Only successes are cached, so a revoked or wrong token is re-checked on every request. Bounded: when full,
expired entries go first, then the oldest.
"""

import hashlib
import time
from collections.abc import Callable
from dataclasses import dataclass

MAX_ENTRIES = 10_000


@dataclass(frozen=True)
class Identity:
    uid: str
    username: str | None


def token_key(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


class IdentityCache:
    def __init__(
        self,
        ttl_seconds: float,
        *,
        max_entries: int = MAX_ENTRIES,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        self._ttl = ttl_seconds
        self._max = max_entries
        self._clock = clock
        self._entries: dict[str, tuple[float, Identity]] = {}

    def __len__(self) -> int:
        return len(self._entries)

    def get(self, key: str) -> Identity | None:
        entry = self._entries.get(key)
        if entry is None:
            return None
        expires, identity = entry
        if self._clock() >= expires:
            del self._entries[key]
            return None
        return identity

    def evict(self, key: str) -> None:
        """Forgets a token at sign-out, so it stops working here at once rather than when its entry expires."""
        self._entries.pop(key, None)

    def put(self, key: str, identity: Identity) -> None:
        if self._ttl <= 0:
            return
        now = self._clock()
        self._entries.pop(key, None)
        if len(self._entries) >= self._max:
            for stale in [k for k, (expires, _) in self._entries.items() if expires <= now]:
                del self._entries[stale]
            while len(self._entries) >= self._max:
                del self._entries[next(iter(self._entries))]  # the oldest insertion
        self._entries[key] = (now + self._ttl, identity)
