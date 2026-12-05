This function should merge overlapping or touching integer intervals and return them sorted.
Users report wrong results. Fix it and return the complete corrected function (same name and signature).

```python
def merge_intervals(intervals):
    """intervals: list of (start, end) tuples with start <= end. Touching intervals like (1, 2) and (3, 4)
    are NOT merged; (1, 3) and (3, 5) ARE merged. Returns a new sorted list of tuples."""
    result = []
    for start, end in intervals:
        if result and start < result[-1][1]:
            result[-1] = (result[-1][0], end)
        else:
            result.append((start, end))
    return result
```
