```python
import unicodedata
import re

def slugify(text: str, max_len: int = 50) -> str:
    # Normalize unicode characters to decompose accented letters and ligatures (e.g., 'É' -> 'E', 'ß' -> 'ss')
    text = unicodedata.normalize('NFKD', text)
    
    # Build the slug character by character
    slug_chars = []
    for char in text:
        # Keep ASCII alphanumeric characters, convert to lowercase
        if char.isascii() and char.isalnum():
            slug_chars.append(char.lower())
        # Replace any other character (spaces, punctuation, combining marks) with a hyphen
        else:
            slug_chars.append('-')
            
    # Join characters and collapse multiple hyphens into a single hyphen
    slug = re.sub(r'-+', '-', ''.join(slug_chars))
    
    # Remove leading and trailing hyphens
    slug = slug.strip('-')
    
    # Truncate if necessary
    if len(slug) > max_len:
        # Find the last hyphen within the allowed length
        idx = slug.rfind('-', 0, max_len)
        if idx != -1:
            # Cut at the hyphen to avoid splitting a word and ensure no trailing hyphen
            slug = slug[:idx]
        else:
            # Hard cut if no hyphen is found within the limit
            slug = slug[:max_len]
            
    return slug
```