```python
import time
import heapq

class TTLCache:
    class _Node:
        __slots__ = ("key", "prev", "next")
        def __init__(self, key):
            self.key = key
            self.prev = None
            self.next = None

    def __init__(self, capacity: int, ttl: float, clock=time.monotonic):
        if capacity < 1:
            raise ValueError("capacity must be >= 1")
        self.capacity = capacity
        self.ttl = ttl
        self.clock = clock
        self._data = {}          # key -> entry dict
        self._head = None        # most recent
        self._tail = None        # least recent
        self._heap = []          # min‑heap of (expiry, counter, key)
        self._seq = 0            # global counter for heap entries

    # ------------------------------------------------------------------ helpers
    def _remove_node(self, node):
        if node.prev:
            node.prev.next = node.next
        else:
            self._head = node.next
        if node.next:
            node.next.prev = node.prev
        else:
            self._tail = node.prev
        node.prev = node.next = None

    def _add_to_head(self, node):
        node.next = self._head
        node.prev = None
        if self._head:
            self._head.prev = node
        self._head = node
        if self._tail is None:
            self._tail = node

    def _move_to_head(self, node):
        if node is self._head:
            return
        self._remove_node(node)
        self._add_to_head(node)

    def _remove_entry(self, key):
        entry = self._data.pop(key, None)
        if entry:
            self._remove_node(entry["node"])

    def _evict_lru(self):
        if self._tail is None:
            return
        self._remove_entry(self._tail.key)

    def _prune_expired(self, now):
        while self._heap:
            expiry, seq, key = self._heap[0]
            if expiry > now:
                break
            heapq.heappop(self._heap)
            entry = self._data.get(key)
            if entry and entry["counter"] == seq and now >= entry["expiry"]:
                self._remove_entry(key)

    # --------------------------------------------------------------------- public
    def get(self, key, default=None):
        entry = self._data.get(key)
        if entry is None:
            return default
        now = self.clock()
        if now >= entry["expiry"]:
            self._remove_entry(key)
            return default
        self._move_to_head(entry["node"])
        return entry["value"]

    def set(self, key, value):
        now = self.clock()
        expiry = now + self.ttl
        if key in self._data:
            entry = self._data[key]
            entry["value"] = value
            entry["expiry"] = expiry
            self._seq += 1
            entry["counter"] = self._seq
            self._move_to_head(entry["node"])
        else:
            if len(self._data) >= self.capacity:
                self._prune_expired(now)
                if len(self._data) >= self.capacity:
                    self._evict_lru()
            node = self._Node(key)
            self._add_to_head(node)
            self._seq += 1
            entry = {
                "value": value,
                "expiry": expiry,
                "node": node,
                "counter": self._seq
            }
            self._data[key] = entry
        heapq.heappush(self._heap, (expiry, self._seq, key))

    def __len__(self):
        now = self.clock()
        self._prune_expired(now)
        return len(self._data)

    def __contains__(self, key):
        entry = self._data.get(key)
        if entry is None:
            return False
        now = self.clock()
        if now >= entry["expiry"]:
            self._remove_entry(key)
            return False
        return True
```