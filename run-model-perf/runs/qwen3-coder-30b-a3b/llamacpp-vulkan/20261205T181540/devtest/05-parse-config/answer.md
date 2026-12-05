```python
import re

def parse_config(text: str) -> dict:
    sections = {}
    current_section = ""
    sections[""] = {}
    
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith(('#', ';')):
            continue
            
        if line.startswith('[') and line.endswith(']'):
            current_section = line[1:-1]
            if current_section not in sections:
                sections[current_section] = {}
            continue
            
        if '=' not in line:
            raise ValueError("Malformed line")
            
        key, value = line.split('=', 1)
        key = key.strip()
        if not key:
            raise ValueError("Malformed line")
            
        value = value.strip()
        if value.startswith('"') and value.endswith('"'):
            # Process quoted string
            value = value[1:-1]
            value = value.replace('\\\\', '\x00').replace('\\n', '\n').replace('\\"', '"').replace('\x00', '\\')
        else:
            # Process unquoted value
            if ' #' in value:
                value = value.split(' #', 1)[0]
            value = value.strip()
            if value.lower() == 'true':
                value = True
            elif value.lower() == 'false':
                value = False
            elif value.isdigit() or (value.startswith('-') and value[1:].isdigit()):
                value = int(value)
        
        if key in sections[current_section]:
            raise ValueError("Duplicate key")
        sections[current_section][key] = value
    
    return sections
```