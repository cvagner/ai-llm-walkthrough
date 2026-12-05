```python
def parse_config(text: str) -> dict:
    result: dict[str, dict[str, object]] = {}
    current_section = ""
    result[current_section] = {}

    def add_key(sec: str, key: str, value: object):
        if key in result[sec]:
            raise ValueError(f"Duplicate key '{key}' in section '{sec}'")
        result[sec][key] = value

    lines = text.splitlines()
    for raw_line in lines:
        line = raw_line.lstrip()
        if not line or line[0] in ("#", ";"):
            continue

        if line.startswith("["):
            # section line
            if not line.endswith("]"):
                raise ValueError(f"Malformed section header: {raw_line}")
            section_name = line[1:-1]
            current_section = section_name
            if current_section not in result:
                result[current_section] = {}
            continue

        # key = value line
        if "=" not in line:
            raise ValueError(f"Malformed line (no '='): {raw_line}")
        key_part, value_part = line.split("=", 1)
        key = key_part.strip()
        if not key:
            raise ValueError(f"Empty key in line: {raw_line}")

        value_part = value_part.lstrip()
        if not value_part:
            parsed_value: object = ""
        elif value_part[0] == '"':
            # quoted string
            i = 1
            sb = []
            while i < len(value_part):
                ch = value_part[i]
                if ch == '"':
                    i += 1
                    break
                if ch == '\\':
                    i += 1
                    if i >= len(value_part):
                        raise ValueError(f"Trailing backslash in quoted value: {raw_line}")
                    esc = value_part[i]
                    if esc == 'n':
                        sb.append("\n")
                    elif esc == '"':
                        sb.append('"')
                    elif esc == '\\':
                        sb.append('\\')
                    else:
                        sb.append(esc)
                else:
                    sb.append(ch)
                i += 1
            else:
                raise ValueError(f"Missing closing quote in value: {raw_line}")
            parsed_value = "".join(sb)
        else:
            # unquoted value: end at " #"
            comment_index = value_part.find(" #")
            if comment_index != -1:
                raw_value = value_part[:comment_index]
            else:
                raw_value = value_part
            raw_value = raw_value.strip()
            # interpret type
            lc = raw_value.lower()
            if lc == "true":
                parsed_value = True
            elif lc == "false":
                parsed_value = False
            else:
                try:
                    parsed_value = int(raw_value)
                except ValueError:
                    parsed_value = raw_value

        add_key(current_section, key, parsed_value)

    return result
```
