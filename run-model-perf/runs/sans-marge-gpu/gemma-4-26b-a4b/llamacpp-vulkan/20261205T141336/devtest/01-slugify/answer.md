```python
import unicodedata
import re

def slugify(text: str, max_len: int = 50) -> str:
    """
    Converts a string into a URL-friendly slug.
    """
    # 1. Handle specific character replacements (ß -> ss)
    text = text.replace('ß', 'ss')
    
    # 2. Normalize Unicode to NFKD to decompose accented characters
    # and filter out the non-spacing combining marks.
    text = unicodedata.normalize('NFKD', text)
    text = "".join(c for c in text if not unicodedata.combining(c))
    
    # 3. Convert to lowercase and replace non-alphanumeric sequences with a hyphen
    text = text.lower()
    text = re.sub(r'[^a-z0-9]+', '-', text)
    
    # 4. Clean up leading/trailing hyphens
    text = text.strip('-')
    
    # 5. Handle truncation based on max_len
    if len(text) > max_len:
        # If the character at max_len is a hyphen, we can cut exactly at max_len
        # effectively using the hyphen as the boundary.
        if text[max_len] == '-':
            text = text[:max_len]
        else:
            # Otherwise, look for the last hyphen within the allowed length
            truncated = text[:max_len]
            last_hyphen_idx = truncated.rfind('-')
            if last_hyphen_idx != -1:
                text = truncated[:last_hyphen_idx]
            else:
                text = truncated
        
        # Ensure we never end with a hyphen after truncation
        text = text.rstrip('-')
            
    return text

```