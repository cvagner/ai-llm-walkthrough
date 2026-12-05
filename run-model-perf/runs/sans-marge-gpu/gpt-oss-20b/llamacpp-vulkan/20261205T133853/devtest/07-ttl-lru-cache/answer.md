```python
import time
import heapq
from collections import OrderedDict

class TTLCache:
    """Least‑Recently‑Used cache with per‑item time‑to‑live."""
    def __init__(self, capacity: int, ttl: float, clock=time.monotonic):
        if capacity < 1:
            raise ValueError("capacity must be >= 1")
        self._capacity = capacity
        self._ttl = ttl
        self._clock = clock
        self._data = {}               # key -> (value, expiry)
        self._recency = OrderedDict() # key -> None (value unused)
        self._heap = []               # (expiry, key)

    # ---------- internal helpers ----------
    def _purge_expired(self):
        now = self._clock()
        heap = self._heap
        while heap and heap[0][0] <= now:
            expiry, key = heapq.heappop(heap)
            entry = self._data.get(key)
            if entry and entry[1] == expiry:
                del self._data[key]
                self._recency.pop(key, None)

    # ---------- public API ----------
    def get(self, key, default=None):
        """Return value for *key* if present and not expired; otherwise *default*."""
        now = self._clock()
        entry = self._data.get(key)
        if entry is None:
            return default
        value, expiry = entry
        if expiry <= now:
            # expired
            del self._data[key]
            self._recency.pop(key, None)
            return default
        # mark as recently used
        self._recency.move_to_end(key)
        return value

    def set(self, key, value):
        """Insert or update *key* with *value*."""
        now = self._clock()
        expiry = now + self._ttl
        self._purge_expired()

        if key in self._data:
            # Update existing entry
            self._data[key] = (value, expiry)
            heapq.heappush(self._heap, (expiry, key))
            self._recency.move_to_end(key)
            return

        # Insert new entry
        if len(self._data) >= self._capacity:
            # Evict least recently used if still full
            lru_key, _ = self._recency.popitem(last=False)
            del self._data[lru_key]

        self._data[key] = (value, expiry)
        self._recency[key] = None
        heapq.heappush(self._heap, (expiry, key))

    def __len__(self):
        """Number of non‑expired items in the cache."""
        self._purge_expired()
        return len(self._data)

    def __contains__(self, key):
        """True if *key* is present and not expired; does not affect recency."""
        now = self._clock()
        entry = self._data.get(key)
        if entry is None:
            return False
        if entry[1] <= now:
            # expired
            del self._data[key]
            self._recency.pop(key, None)
            return False
        return True
```