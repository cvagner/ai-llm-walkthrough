```python
def parse_config(text: str) -> dict:
    config = {}
    current_section = ""

    for line in text.splitlines():
        stripped_line = line.lstrip()
        if not stripped_line or stripped_line[0] in ('#', ';'):
            continue

        # Section header
        if stripped_line.startswith('[') and stripped_line.endswith(']'):
            current_section = stripped_line[1:-1]
            if current_section not in config:
                config[current_section] = {}
            continue

        # Key-value pair
        if '=' not in stripped_line:
            raise ValueError("Malformed line: missing '='")

        key_part, value_part = stripped_line.split('=', 1)
        key = key_part.strip()
        if not key:
            raise ValueError("Malformed line: empty key")

        if current_section not in config:
            config[current_section] = {}
        if key in config[current_section]:
            raise ValueError(f"Duplicate key: {key}")

        v_str = value_part.strip()
        if not v_str:
            config[current_section][key] = ""
            continue

        if v_str.startswith('"'):
            # Quoted value
            res = []
            i = 1
            found_end = False
            while i < len(v_str):
                if v_str[i] == '\\':
                    if i + 1 < len(v_str):
                        esc = v_str[i+1]
                        if esc == '"':
                            res.append('"')
                            i += 2
                        elif esc == '\\':
                            res.append('\\')
                            i += 2
                        elif esc == 'n':
                            res.append('\n')
                            i += 2
                        else:
                            res.append('\\')
                            i += 1
                    else:
                        res.append('\\')
                        i += 1
                elif v_str[i] == '"':
                    found_end = True
                    i += 1
                    break
                else:
                    res.append(v_str[i])
                    i += 1
            if not found_end:
                raise ValueError("Malformed value: unclosed quote")
            config[current_section][key] = "".join(res)
        else:
            # Unquoted value
            v_unquoted = v_str.split(' #', 1)[0].strip()
            if v_unquoted.lower() == 'true':
                val = True
            elif v_unquoted.lower() == 'false':
                val = False
            else:
                try:
                    val = int(v_unquoted)
                except ValueError:
                    val = v_unquoted
            config[current_section][key] = val

    return config
```