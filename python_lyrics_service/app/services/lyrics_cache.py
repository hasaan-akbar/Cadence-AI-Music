"""Lightweight in-memory TTL + LRU cache with in-flight request deduplication.

Avoids repeated identical provider calls and prevents concurrent duplicate
lookups for the same track while strictly respecting provider caching policies
(restricted or non-cacheable provider responses are never cached).
"""

from __future__ import annotations

import asyncio
import time
from collections import OrderedDict
from collections.abc import Awaitable, Callable
from dataclasses import dataclass

from app.schemas.lyrics import LyricsResponse, LyricsStatus

_CACHEABLE_STATUSES: frozenset[LyricsStatus] = frozenset(
    {
        LyricsStatus.FOUND,
        LyricsStatus.NOT_FOUND,
        LyricsStatus.AMBIGUOUS_MATCH,
    }
)


@dataclass(slots=True)
class _CacheEntry:
    response: LyricsResponse
    expires_at: float


class LyricsCache:
    """Bounded in-memory TTL cache with per-key in-flight coalescing."""

    def __init__(self, *, ttl_seconds: int = 300, max_entries: int = 512) -> None:
        self._ttl_seconds = ttl_seconds
        self._max_entries = max_entries
        self._entries: OrderedDict[str, _CacheEntry] = OrderedDict()
        self._in_flight: dict[str, asyncio.Future[LyricsResponse]] = {}

    def get(self, key: str) -> LyricsResponse | None:
        if self._ttl_seconds <= 0:
            return None
        entry = self._entries.get(key)
        if entry is None:
            return None
        if time.monotonic() >= entry.expires_at:
            self._entries.pop(key, None)
            return None
        self._entries.move_to_end(key)
        return entry.response.model_copy(update={"cached": True})

    def set(self, key: str, response: LyricsResponse) -> None:
        if self._ttl_seconds <= 0:
            return
        if not self._is_cacheable(response):
            return
        expires_at = time.monotonic() + self._ttl_seconds
        self._entries[key] = _CacheEntry(
            response=response.model_copy(update={"cached": False}),
            expires_at=expires_at,
        )
        self._entries.move_to_end(key)
        while len(self._entries) > self._max_entries:
            self._entries.popitem(last=False)

    async def get_or_compute(
        self,
        key: str,
        compute: Callable[[], Awaitable[LyricsResponse]],
    ) -> LyricsResponse:
        """Return cached response or coalesce concurrent computations for ``key``."""
        cached = self.get(key)
        if cached is not None:
            return cached

        existing_future = self._in_flight.get(key)
        if existing_future is not None:
            shared = await asyncio.shield(existing_future)
            return shared.model_copy(update={"cached": True})

        loop = asyncio.get_running_loop()
        future: asyncio.Future[LyricsResponse] = loop.create_future()
        self._in_flight[key] = future
        try:
            result = await compute()
            self.set(key, result)
            if not future.done():
                future.set_result(result)
            return result
        except BaseException as exc:
            if not future.done():
                future.set_exception(exc)
            raise
        finally:
            self._in_flight.pop(key, None)

    def clear(self) -> None:
        self._entries.clear()

    @staticmethod
    def _is_cacheable(response: LyricsResponse) -> bool:
        if response.status not in _CACHEABLE_STATUSES:
            return False
        if response.status == LyricsStatus.FOUND:
            return bool(response.license and response.license.allows_caching)
        return True
