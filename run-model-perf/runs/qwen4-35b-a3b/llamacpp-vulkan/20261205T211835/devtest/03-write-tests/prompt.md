Write a `unittest` test module for the function below. It is imported with `from durations import parse_duration`.
Your tests must pass on this implementation and should catch any behavioural change.
Return only the test module (it will be run with `python -m unittest`).

```python
import re

_UNITS = {"d": 86400, "h": 3600, "m": 60, "s": 1}
_TOKEN = re.compile(r"(\d+)([dhms])")

def parse_duration(text: str) -> int:
    """Parse durations like "1h30m", "2d", "45s", "1d2h3m4s" into seconds.
    Units must appear at most once and in the order d, h, m, s. Whitespace is not allowed.
    Raises ValueError on empty or invalid input."""
    if not text:
        raise ValueError("empty duration")
    pos, total, last = 0, 0, -1
    order = "dhms"
    for m in _TOKEN.finditer(text):
        if m.start() != pos:
            raise ValueError(f"invalid duration: {text!r}")
        idx = order.index(m.group(2))
        if idx <= last:
            raise ValueError(f"unit out of order: {text!r}")
        last = idx
        total += int(m.group(1)) * _UNITS[m.group(2)]
        pos = m.end()
    if pos != len(text):
        raise ValueError(f"invalid duration: {text!r}")
    return total
```
