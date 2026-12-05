```python
def parse_config(text: str) -> dict:
    def parse_quoted_value(s: str) -> str:
        # s starts with a double quote
        i = 1
        out = []
        while i < len(s):
            ch = s[i]
            if ch == '\\':
                i += 1
                if i >= len(s):
                    raise ValueError("Trailing backslash in quoted value")
                nxt = s[i]
                if nxt == '"':
                    out.append('"')
                elif nxt == '\\':
                    out.append('\\')
                elif nxt == 'n':
                    out.append('\n')
                elif nxt == '#':
                    out.append('#')
                else:
                    raise ValueError(f"Invalid escape sequence \\{nxt}")
            elif ch == '"':
                i += 1
                break
            else:
                out.append(ch)
            i += 1
        else:
            raise ValueError("Unterminated quoted value")
        rest = s[i:].strip()
        if rest:
            raise ValueError("Unexpected characters after quoted value")
        return ''.join(out)

    sections: dict[str, dict[str, object]] = {}
    current_section = ""
    sections[current_section] = {}

    for lineno, line in enumerate(text.splitlines(), 1):
        stripped = line.lstrip()
        if not stripped or stripped[0] in ('#', ';'):
            continue

        # Section header
        if stripped.startswith('['):
            if not stripped.endswith(']') or stripped.count(']') != 1:
                raise ValueError(f"Invalid section header at line {lineno}")
            section_name = stripped[1:-1].strip()
            current_section = section_name
            if current_section not in sections:
                sections[current_section] = {}
            continue

        # Key-value line
        if '=' not in stripped:
            raise ValueError(f"Invalid line at {lineno}")
        key_part, val_part = stripped.split('=', 1)
        key = key_part.strip()
        if not key:
            raise ValueError(f"Empty key at line {lineno}")

        val_raw = val_part.strip()
        if not val_raw:
            raise ValueError(f"Missing value for key '{key}' at line {lineno}")

        # Parse value
        if val_raw[0] == '"':
            value = parse_quoted_value(val_raw)
        else:
            comment_index = val_raw.find(' #')
            if comment_index != -1:
                val_raw = val_raw[:comment_index]
            val_raw = val_raw.rstrip()
            lower_val = val_raw.lower()
            if lower_val == 'true':
                value = True
            elif lower_val == 'false':
                value = False
            else:
                try:
                    value = int(val_raw)
                except ValueError:
                    value = val_raw

        if key in sections[current_section]:
            raise ValueError(
                f"Duplicate key '{key}' in section '{current_section}'"
            )
        sections[current_section][key] = value

    return sections
```