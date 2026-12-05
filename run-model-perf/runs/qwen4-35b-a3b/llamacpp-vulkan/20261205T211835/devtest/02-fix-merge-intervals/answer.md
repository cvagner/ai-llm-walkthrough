```python
def merge_intervals(intervals):
    """intervals: list of (start, end) tuples with start <= end. Touching intervals like (1, 2) and (3, 4)
    are NOT merged; (1, 3) and (3, 5) ARE merged. Returns a new sorted list of tuples."""
    if not intervals:
        return []

    # Work on a copy of tuples so the caller's data is never mutated.
    normalized = []
    for interval in intervals:
        start, end = interval
        normalized.append((start, end))

    # Sort by start, then by end, so merging can proceed left to right.
    normalized.sort(key=lambda iv: (iv[0], iv[1]))

    result = []
    for start, end in normalized:
        if result:
            last_start, last_end = result[-1]
            if start <= last_end:
                # Overlapping or touching -> extend the current interval.
                result[-1] = (last_start, max(last_end, end))
                continue
        result.append((start, end))

    return result
```