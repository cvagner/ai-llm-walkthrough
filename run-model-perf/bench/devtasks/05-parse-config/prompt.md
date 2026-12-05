Write `parse_config(text: str) -> dict` for this small configuration format:

- `[section]` lines open a section; keys before any section go into the section `""`.
- `key = value` lines (spaces around `=` are optional and ignored). Keys are case-sensitive.
- Lines that are empty or start with `#` or `;` (after optional spaces) are ignored.
- A value may be double-quoted: inside quotes, `\"` is a quote, `\\` is a backslash, `\n` is a newline, and `#` is literal.
- An unquoted value ends at ` #` (space then hash, an inline comment) and is stripped.
- Values `true`/`false` (unquoted, any case) become booleans; unquoted integers (optional sign) become `int`.
- A repeated key in the same section raises `ValueError`. Any other malformed line raises `ValueError`.

Return `{section: {key: value}}`. Standard library only.
