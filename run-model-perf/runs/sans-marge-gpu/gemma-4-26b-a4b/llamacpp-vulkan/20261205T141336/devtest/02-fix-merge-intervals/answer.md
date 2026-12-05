```python
def merge_intervals(intervals):
    """intervals: list of (start, end) tuples with start <= end. Touching intervals like (1, 2) and (3, 4)
    are NOT merged; (1, 3) and (3, 5) ARE merged. Returns a new sorted list of tuples."""
    if not intervals:
        return []

    # Sort intervals by their start time
    sorted_intervals = sorted(intervals)
    
    result = []
    for start, end in sorted_intervals:
        # If the result list is empty or the current interval does not overlap/touch the last one
        if not result or start > result[-1][1]:
            result.append((start, end))
        else:
            # The current interval overlaps or touches the last one in result
            # Merge them by updating the end of the last interval to the maximum end seen so far
            last_start, last_end = result[-1]
            result[-1] = (last_start, max(last_end, end))
            
    return result
```