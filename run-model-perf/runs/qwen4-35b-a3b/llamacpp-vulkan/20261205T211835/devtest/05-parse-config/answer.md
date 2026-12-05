```python
import re

_INT_RE = re.compile(r"^[+-]?\d+$", re.ASCII)

_ESCAPES = {'"': '"', '\\': '\\', 'n': '\n'}


def _read_quoted(text):
    """Parse a double-quoted value. Returns (value, rest_of_line)."""
    out = []
    i = 1
    n = len(text)
    while i < n:
        c = text[i]
        if c == "\\":
            if i + 1 >= n:
                raise ValueError("unterminated escape sequence in value")
            e = text[i + 1]
            if e not in _ESCAPES:
                raise ValueError("invalid escape sequence '\\%s' in value" % e)
            out.append(_ESCAPES[e])
            i += 2
            continue
        if c == '"':
            return "".join(out), text[i + 1:]
        out.append(c)
        i += 1
    raise ValueError("unterminated quoted value")


def _parse_value(raw, context=""):
    """Convert the raw right-hand side of a 'key = value' line."""
    text = raw.strip()

    if text.startswith('"'):
        value, rest = _read_quoted(text)
        rest = rest.strip()
        if rest and not rest.startswith("#"):
            raise ValueError(
                "unexpected trailing content after quoted value: %r" % rest
            )
        return value

    # Full-line comment after the '=' sign.
    if text.startswith("#"):
        return ""

    # Unquoted values end at " #" (inline comment).
    cut = text.find(" #")
    if cut != -1:
        text = text[:cut]
    text = text.strip()

    if text == "":
        return ""
    if text.lower() == "true":
        return True
    if text.lower() == "false":
        return False
    if _INT_RE.match(text):
        return int(text)
    return text


def parse_config(text: str) -> dict:
    """Parse a tiny INI-like configuration format into {section: {key: value}}.

    Keys appearing before any '[section]' header belong to the section "".
    """
    if not isinstance(text, str):
        raise TypeError("text must be a string, got %r" % type(text).__name__)

    config = {}
    section = ""

    for lineno, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()

        # Blank lines and comment lines are ignored.
        if not stripped:
            continue
        if stripped[0] in "#;":
            continue

        # Section header.
        if stripped.startswith("["):
            if not stripped.endswith("]"):
                raise ValueError(
                    "line %d: malformed section header: %r" % (lineno, line)
                )
            name = stripped[1:-1].strip()
            if not name:
                raise ValueError(
                    "line %d: empty section name" % lineno
                )
            section = name
            continue

        # Key/value pair.
        if "=" not in stripped:
            raise ValueError(
                "line %d: malformed line (missing '='): %r" % (lineno, line)
            )
        key, _, raw_value = stripped.partition("=")
        key = key.strip()
        if not key:
            raise ValueError("line %d: missing key name: %r" % (lineno, line))

        value = _parse_value(raw_value, context="line %d" % lineno)

        bucket = config.setdefault(section, {})
        if key in bucket:
            raise ValueError(
                "duplicate key %r in section %r" % (key, section)
            )
        bucket[key] = value

    return config

```