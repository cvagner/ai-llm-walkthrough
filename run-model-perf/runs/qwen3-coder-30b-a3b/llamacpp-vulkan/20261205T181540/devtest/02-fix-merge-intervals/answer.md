```python
def merge_intervals(intervals):
    """intervals: list of (start, end) tuples with start <= end. Touching intervals like (1, 2) and (3, 4)
    are NOT merged; (1, 3) and (3, 5) ARE merged. Returns a new sorted list of tuples."""
    if not intervals:
        return []
    
    # Sort intervals by start time
    sorted_intervals = sorted(intervals)
    result = [sorted_intervals[0]]
    
    for start, end in sorted_intervals[1:]:
        if result and start <= result[-1][1]:  # Merge if overlapping or touching
            result[-1] = (result[-1][0], max(result[-1][1], end))
        else:
            result.append((start, end))
    
    return result
```