```python
import collections

def parse_config(text: str) -> dict:
    config = {"": {}}
    current_section = ""
    
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped or stripped[0] in ('#', ';'):
            continue
        
        if stripped.startswith('[') and stripped.endswith(']'):
            current_section = stripped[1:-1]
            if current_section not in config:
