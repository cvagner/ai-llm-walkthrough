```python
def merge_intervals(intervals):
    """intervals: list of (start, end) tuples with start <= end.
    Touching intervals like (1, 2) and (3, 4) are NOT merged;
    (1, 3) and (3, 5) ARE merged. Returns a new sorted list of tuples."""
    if not intervals:
        return []
    # Sort intervals by start (and end for stability)
    sorted_intervals = sorted(intervals, key=lambda x: (x[0], x[1]))
    merged = [sorted_intervals[0]]
    for cur_start, cur_end in sorted_intervals[1:]:
        last_start, last_end = merged[-1]
        if cur_start <= last_end:  # Overlap or touch
            merged[-1] = (last_start, max(last_end, cur_end))
        else:
            merged.append((cur_start, cur_end))
    return merged
```