```python
import re
import unicodedata

def slugify(text: str, max_len: int = 50) -> str:
    # Normalize unicode characters and remove accents
    normalized = unicodedata.normalize('NFKD', text)
    ascii_text = ''.join(c for c in normalized if ord(c) < 128)
    
    # Replace accented characters with their base letters
    # Handle special cases that need manual mapping
    replacements = {
        'ß': 'ss',
        'æ': 'ae',
        'œ': 'oe',
        'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'æ': 'ae',
        'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
        'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
        'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o',
        'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
        'ý': 'y', 'ÿ': 'y',
        'ç': 'c',
        'ñ': 'n'
    }
    
    result = ''.join(replacements.get(c, c) for c in ascii_text)
    
    # Convert to lowercase
    result = result.lower()
    
    # Replace runs of non-alphanumeric characters with single hyphens
    result = re.sub(r'[^a-z0-9]+', '-', result)
    
    # Remove leading and trailing hyphens
    result = result.strip('-')
    
    # If result is empty, return empty string
    if not result:
        return ""
    
    # Truncate if necessary
    if len(result) > max_len:
        # Try to find last hyphen within max_len
        cutoff = max_len
        while cutoff > 0 and result[cutoff] != '-':
            cutoff -= 1
        if cutoff > 0:
            result = result[:cutoff]
        else:
            result = result[:max_len]
        
        # Ensure it doesn't end with a hyphen
        result = result.rstrip('-')
    
    return result
```