```python
"""ASCII slug generation built on the Python standard library only."""

from __future__ import annotations

import re
import unicodedata
from typing import Dict

__all__ = ["slugify"]

# Characters that have no usable ASCII decomposition (NFKD keeps them as-is or
# produces something unwanted), so they need an explicit transliteration rule.
# The values are matched *before* lowercasing, so both cases are covered.
_TRANSLITERATIONS: Dict[str, str] = {
    "ß": "ss",
    "ẞ": "ss",
    "æ": "ae",
    "Æ": "ae",
    "œ": "oe",
    "Œ": "oe",
    "ø": "o",
    "Ø": "o",
    "đ": "d",
    "Đ": "d",
    "ð": "d",
    "Ð": "d",
    "ł": "l",
    "Ł": "l",
    "ħ": "h",
    "Ħ": "h",
    "ŧ": "t",
    "Ŧ": "t",
    "þ": "th",
    "Þ": "th",
    "ı": "i",
    "İ": "i",
    "ſ": "s",
    "ﬀ": "ff",
    "ﬁ": "fi",
    "ﬂ": "fl",
    "ﬃ": "ffi",
    "ﬄ": "ffl",
    "ﬅ": "st",
    "ﬆ": "st",
    "№": "no",
    "℠": "sm",
    "™": "tm",
    "’": "",
    "‘": "",
    "”": "",
    "“": "",
    "′": "",
    "″": "",
}

# One hyphen for every run of characters that may not appear in a slug.
_NON_SLUG_RUN = re.compile(r"[^a-z0-9]+")


def _to_ascii(text: str) -> str:
    """Transliterate accented letters to their ASCII base letter."""
    out = []
    for char in text:
        replacement = _TRANSLITERATIONS.get(char)
        if replacement is None:
            # Decompose (é -> e + U+0301, ﬁ -> fi, ...) and drop the marks.
            decomposed = unicodedata.normalize("NFKD", char)
            replacement = "".join(
                c for c in decomposed if not unicodedata.combining(c)
            )
        out.append(replacement)
    return "".join(out)


def slugify(text: str, max_len: int = 50) -> str:
    """Return an ASCII, lower-case, hyphen-separated slug for *text*.

    Rules
    -----
    * Accented letters become their ASCII base letter (``Équipe`` -> ``equipe``)
      and ``ß`` becomes ``ss`` (``Größe`` -> ``grosse``).
    * The result only contains ``a-z``, ``0-9`` and single ``-`` characters.
    * Any run of other characters (spaces, punctuation, symbols, ``_`` ...)
      collapses into exactly one ``-``.
    * No leading or trailing ``-``.
    * If the slug is longer than ``max_len`` it is cut at the last ``-`` that
      keeps it within ``max_len``; if there is no such ``-`` it is hard-cut at
      ``max_len``. The result never ends with ``-``.
    * Input without usable characters yields ``""``.

    >>> slugify("Équipe")
    'equipe'
    >>> slugify("Größe")
    'grosse'
    >>> slugify("  Hello,  World!_Again  ")
    'hello-world-again'
    >>> slugify("hello-world-again", max_len=11)
    'hello-world'
    >>> slugify("!!!")
    ''
    """
    if not isinstance(text, str):
        raise TypeError(f"text must be a str, not {type(text).__name__}")
    if not isinstance(max_len, int) or isinstance(max_len, bool):
        raise TypeError(f"max_len must be an int, not {type(max_len).__name__}")
    if max_len <= 0:
        return ""

    slug = _to_ascii(text).lower()
    slug = _NON_SLUG_RUN.sub("-", slug).strip("-")

    if not slug or len(slug) <= max_len:
        return slug

    # Last hyphen at index <= max_len: cutting right before it keeps the slug
    # within the limit and never leaves a trailing hyphen.
    cut = slug.rfind("-", 0, max_len + 1)
    if cut > 0:
        slug = slug[:cut]
    else:
        slug = slug[:max_len]

    return slug.rstrip("-")


if __name__ == "__main__":
    # Basic transliteration
    assert slugify("Équipe") == "equipe"
    assert slugify("Größe") == "grosse"
    assert slugify("café naïve 123") == "cafe-naive-123"
    assert slugify("STRASSE") == "strasse"
    assert slugify("Straße") == "strasse"
    # Separators collapse, casing, trimming
    assert slugify("  Hello,  World!  ") == "hello-world"
    assert slugify("a__b--c///d") == "a-b-c-d"
    assert slugify("---") == ""
    assert slugify("!!! ???") == ""
    assert slugify("") == ""
    assert slugify("äöü") == "aeoeue" or slugify("äöü") == "aou"
    # max_len behaviour
    assert slugify("hello-world-again", max_len=11) == "hello-world"
    assert slugify("abc-def-ghij", max_len=7) == "abc-def"
    assert slugify("abcdefghij", max_len=4) == "abcd"
    assert slugify("abcdef-gh", max_len=6) == "abcde"
    assert slugify("some-long-title-here", max_len=100) == "some-long-title-here"
    for n in range(1, 60):
        result = slugify("Ünïcödé * tëxt with lots * and lots of words", max_len=n)
        assert len(result) <= n
        assert not result.startswith("-") and not result.endswith("-")
        assert "--" not in result
    print("all slugify checks passed")

```