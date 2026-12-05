```python
import time
from collections import OrderedDict
from typing import Any, Callable, Optional

class TTLCache:
    def __init__(self, capacity: int, ttl: float, clock: Callable[[], float] = time.monotonic):
        if capacity < 1:
            raise ValueError("Capacity must be at least 1")
        self.capacity = capacity
        self.ttl = ttl
        self.clock = clock
        self.cache = {}  # key -> (value, expiry_time)
        self.access_order = OrderedDict()  # key -> None (for LRU tracking)
    
    def _cleanup_expired(self):
        now = self.clock()
        # Remove expired entries
        expired_keys = [key for key, (_, expiry) in self.cache.items() if now >= expiry]
        for key in expired_keys:
            del self.cache[key]
            self.access_order.pop(key, None)
    
    def _evict_lru(self):
        # Remove the least recently used entry (the first one in access_order)
        if self.access_order:
            lru_key = next(iter(self.access_order))
            del self.cache[lru_key]
            self.access_order.pop(lru_key)
    
    def get(self, key: Any, default=None) -> Any:
        if key not in self.cache:
            return default
        
        value, expiry = self.cache[key]
        now = self.clock()
        
        if now >= expiry:
            # Entry expired, remove it
            del self.cache[key]
            self.access_order.pop(key, None)
            return default
        
        # Mark as most recently used
        self.access_order.move_to_end(key)
        return value
    
    def set(self, key: Any, value: Any) -> None:
        now = self.clock()
        expiry = now + self.ttl
        
        if key in self.cache:
            # Update existing entry
            self.cache[key] = (value, expiry)
            self.access_order.move_to_end(key)
        else:
            # Check if we need to make space
            if len(self.cache) >= self.capacity:
                self._cleanup_expired()
                if len(self.cache) >= self.capacity:
                    self._evict_lru()
            
            # Add new entry
            self.cache[key] = (value, expiry)
            self.access_order[key] = None
    
    def __len__(self) -> int:
        self._cleanup_expired()
        return len(self.cache)
    
    def __contains__(self, key: Any) -> bool:
        if key not in self.cache:
            return False
        now = self.clock()
        _, expiry = self.cache[key]
        return now < expiry
```