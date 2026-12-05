Write a Python function `slugify(text: str, max_len: int = 50) -> str` with this behaviour:

- Accented letters become their ASCII base letter ("Équipe" -> "equipe", "Größe" -> "groe" is NOT wanted: "ß" must become "ss").
- The result is lowercase and only contains `a-z`, `0-9` and single hyphens `-`.
- Any run of other characters (spaces, punctuation, symbols, underscores) becomes a single hyphen.
- No leading or trailing hyphen.
- If the slug is longer than `max_len`, cut it at the last hyphen that keeps it within `max_len`; if there is no such hyphen, cut hard at `max_len`. Never end with a hyphen.
- An input with no usable character returns an empty string.

Use only the Python standard library.
