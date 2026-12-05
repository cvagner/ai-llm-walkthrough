```python
import time
from collections import OrderedDict, deque

class TTLCache:
    def __init__(self, capacity: int, ttl: float, clock=time.monotonic):
        if capacity < 1:
            raise ValueError("capacity must be >= 1")
        self.capacity = capacity
        self.ttl = ttl
        self.clock = clock
        self._lru = OrderedDict()
        self._expiry_queue = deque()

    def get(self, key, default=None):
        now = self.clock()
        if key in self._lru:
            value, expiry = self._lru[key]
            if expiry <= now:
                del self._lru[key]
                return default
            self._lru.move_to_end(key)
            return value
        return default

    def set(self, key, value):
        now = self.clock()
        expiry = now + self.ttl
        if key in self._lru:
            self._lru[key] = (value, expiry)
            self._lru.move_to_end(key)
            self._expiry_queue.append((expiry, key))
        else:
            if len(self._lru) >= self.capacity:
                while self._expiry_queue and self._expiry_queue[0][0] <= now:
                    exp_t, k = self._expiry_queue.popleft()
                    if k in self._lru and self._lru[k][1] == exp_t:
                        del self._lru[k]
                if len(self._lru) >= self.capacity:
                    self._lru.popitem(last=False)
            self._lru[key] = (value, expiry)
            self._expiry_queue.append((expiry, key))

    def __len__(self):
        now = self.clock()
        return sum(1 for _, exp in self._lru.values() if exp > now)

    def __contains__(self, key):
        if key not in self._lru:
            return False
        return self._lru[key][1] > self.clock()

```