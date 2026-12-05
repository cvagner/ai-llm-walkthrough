```python
"""A thread-unaware, O(1)-average LRU cache with per-entry time-to-live."""

import operator
import time
from collections import OrderedDict
from typing import Any, Callable, Hashable, Optional


class TTLCache:
    """Least-recently-used cache where every entry carries an expiry time.

    Parameters
    ----------
    capacity:
        Maximum number of entries kept. Must be >= 1.
    ttl:
        Time-to-live, in the units returned by ``clock``.
    clock:
        Zero-argument callable returning the current time (default:
        ``time.monotonic``).

    Semantics
    ---------
    * An entry written at time ``t`` is expired once ``clock() >= t + ttl``.
    * ``get`` refreshes recency; ``__contains__`` does not.
    * Inserting into a full cache first drops expired entries, then evicts the
      least recently used entry if the cache is still full.

    ``get``, ``set`` and ``__contains__`` are O(1) on average; ``__len__`` is
    O(n) because it must account for expired-but-not-yet-collected entries.
    """

    __slots__ = ("_capacity", "_ttl", "_clock", "_data")

    def __init__(
        self,
        capacity: int,
        ttl: float,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        try:
            cap = operator.index(capacity)
        except TypeError:
            raise ValueError("capacity must be an integer >= 1") from None
        if cap < 1:
            raise ValueError("capacity must be >= 1")

        self._capacity: int = cap
        self._ttl: float = float(ttl)
        self._clock: Callable[[], float] = clock
        # OrderedDict mapping key -> (value, expires_at); ordered MRU -> LRU.
        self._data: "OrderedDict[Hashable, tuple[Any, float]]" = OrderedDict()

    # ------------------------------------------------------------------ #
    # internals
    # ------------------------------------------------------------------ #
    def _expired(self, expires_at: float) -> bool:
        """True when ``clock() >= expires_at`` (single clock read)."""
        return self._clock() >= expires_at

    def _purge_expired(self) -> int:
        """Drop every expired entry. Returns how many were removed."""
        now = self._clock()
        stale = [k for k, (_, exp) in self._data.items() if now >= exp]
        for k in stale:
            del self._data[k]
        return len(stale)

    # ------------------------------------------------------------------ #
    # public API
    # ------------------------------------------------------------------ #
    @property
    def capacity(self) -> int:
        return self._capacity

    @property
    def ttl(self) -> float:
        return self._ttl

    def get(self, key: Hashable, default: Any = None) -> Any:
        """Return the live value for ``key``, marking it most recently used.

        An expired entry is discarded and ``default`` is returned.
        """
        entry = self._data.get(key)
        if entry is None:
            return default
        value, expires_at = entry
        if self._expired(expires_at):
            del self._data[key]
            return default
        self._data.move_to_end(key)  # mark as most recently used
        return value

    def set(self, key: Hashable, value: Any) -> None:
        """Insert or replace ``key``.

        Replacing refreshes both the expiry time and the recency. A new key in a
        full cache first triggers removal of expired entries, then evicts the
        least recently used entry if there is still no room.
        """
        expires_at = self._clock() + self._ttl

        if key in self._data:
            self._data[key] = (value, expires_at)  # keeps position ...
            self._data.move_to_end(key)            # ... so move it to MRU
            return

        if len(self._data) >= self._capacity:
            self._purge_expired()                  # free room if possible
            if len(self._data) >= self._capacity:
                self._data.popitem(last=False)     # evict least recently used

        self._data[key] = (value, expires_at)

    # convenience sugar (not required, but handy and O(1))
    __setitem__ = set

    def clear(self) -> None:
        self._data.clear()

    # ------------------------------------------------------------------ #
    # container protocol
    # ------------------------------------------------------------------ #
    def __len__(self) -> int:
        """Number of non-expired entries (also sweeps out expired ones)."""
        self._purge_expired()
        return len(self._data)

    def __contains__(self, key: Hashable) -> bool:
        """Whether a non-expired entry exists; does not change recency."""
        entry = self._data.get(key)
        if entry is None:
            return False
        if self._expired(entry[1]):
            del self._data[key]
            return False
        return True

    def __iter__(self):
        self._purge_expired()
        return iter(list(self._data))  # MRU -> LRU

    def __repr__(self) -> str:
        self._purge_expired()
        return (
            f"{type(self).__name__}(capacity={self._capacity}, ttl={self._ttl}, "
            f"size={len(self._data)})"
        )


if __name__ == "__main__":  # tiny smoke test
    t = [0.0]
    c = TTLCache(2, 10.0, clock=lambda: t[0])
    c.set("a", 1)
    c.set("b", 2)
    t[0] = 5.0
    c.set("a", 11)                 # replaces "a": refreshes expiry + recency
    c.set("c", 3)                  # full -> evicts LRU ("b")
    assert "b" not in c and "a" in c and "c" in c
    t[0] = 11.0                    # "a" written at 5.0 -> expires at 15.0
    assert c.get("a") == 11 and "c" not in c
    t[0] = 15.0
    assert c.get("a", "gone") == "gone" and len(c) == 0
    print("ok")
```