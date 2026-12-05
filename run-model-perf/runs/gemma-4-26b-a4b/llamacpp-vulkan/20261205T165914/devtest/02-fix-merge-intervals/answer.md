```python
def merge_intervals(intervals):
    """intervals: list of (start, end) tuples with start <= end. Touching intervals like (1, 2) and (3, 4)
    are NOT merged; (1, 3) and (3, 5) ARE merged. Returns a new sorted list of tuples."""
    if not intervals:
        return []

    # Sort intervals based on the start time
    sorted_intervals = sorted(intervals, key=lambda x: x[0])
    
    merged = []
    for current in sorted_intervals:
        # If the list is empty or the current interval does not overlap/touch the last merged one
        if not merged or current[0] > merged[-1][1]:
            merged.append(current)
        else:
            # If they overlap or touch, merge by updating the end of the last interval
            last_start, last_end = merged[-1]
            merged[-1] = (last_start, max(last_end, current[1]))
            
    return merged
```