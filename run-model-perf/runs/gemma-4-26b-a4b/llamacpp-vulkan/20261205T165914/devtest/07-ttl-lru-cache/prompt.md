Implement `class TTLCache` in Python:

- `TTLCache(capacity: int, ttl: float, clock=time.monotonic)`; `capacity >= 1` else `ValueError`.
- `get(key, default=None)`: returns the value if present and not expired, and marks it as most recently used.
  An expired entry is removed and `default` is returned.
- `set(key, value)`: inserts or replaces (replacing refreshes both its expiry and its recency).
  When inserting a new key into a full cache, first drop expired entries, then if still full evict the least recently used.
- `__len__` returns the number of non-expired entries. `__contains__` tells whether a non-expired entry exists
  and does NOT change recency.
- An entry set at time `t` is expired when `clock() >= t + ttl`.
- All operations except `__len__` should be O(1) on average.
