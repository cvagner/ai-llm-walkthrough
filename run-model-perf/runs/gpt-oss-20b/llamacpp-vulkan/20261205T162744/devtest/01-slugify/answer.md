```python
import unicodedata
import re

def slugify(text: str, max_len: int = 50) -> str:
    # Unicode normalisation (compatibility) and ASCII conversion
    norm = unicodedata.normalize('NFKD', text)
    ascii_str = norm.encode('ascii', 'ignore').decode('ascii')
    ascii_str = ascii_str.lower()

    # Replace any sequence of non‑alphanumerics with a single hyphen
    slug = re.sub(r'[^a-z0-9]+', '-', ascii_str).strip('-')

    if not slug:
        return ''

    # Truncate to max_len, preferring the last hyphen before the limit
    if len(slug) > max_len:
        cut = slug.rfind('-', 0, max_len)
        if cut != -1:
            slug = slug[:cut]
        else:
            slug = slug[:max_len]
        slug = slug.rstrip('-')

    return slug
```