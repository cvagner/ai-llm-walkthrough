```python
import re
import unicodedata

def slugify(text: str, max_len: int = 50) -> str:
    """
    Convert *text* to a URL‑friendly slug.

    Parameters
    ----------
    text : str
        The input string to be converted.
    max_len : int, default 50
        The maximum allowed length of the resulting slug.

    Returns
    -------
    str
        The slugified string.
    """
    # 1. Normalize Unicode characters to their ASCII base representation
    normalized = unicodedata.normalize("NFKD", text)
    ascii_bytes = normalized.encode("ascii", "ignore")
    ascii_str = ascii_bytes.decode("ascii")

    # 2. Convert to lowercase
    lower = ascii_str.lower()

    # 3. Replace any non‑alphanumeric character with a hyphen
    slug = re.sub(r"[^a-z0-9]+", "-", lower)

    # 4. Remove leading/trailing hyphens
    slug = slug.strip("-")

    if not slug:
        return ""

    # 5. Truncate to max_len, preferring a hyphen boundary
    if len(slug) > max_len:
        cut = slug[:max_len]
        hyphen_index = cut.rfind("-")
        if hyphen_index > 0:
            slug = cut[:hyphen_index]
        else:
            slug = cut
        # Ensure no trailing hyphen after truncation
        slug = slug.rstrip("-")

    return slug
```