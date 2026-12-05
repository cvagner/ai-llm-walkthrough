```python
def _get_line_price(line):
    if line["qty"] <= 0:
        raise ValueError("bad qty")
        
    base_price = line["price"] * line["qty"]
    
    if line["cat"] in ("book", "food"):
        price = base_price + base_price * 0.055
    else:
        price = base_price + base_price * 0.2
        
    if line["cat"] == "food" and line["qty"] >= 10:
        price = price - price * 0.1
        
    return price


def _apply_coupon(total, coupon):
    if coupon is None:
        return total
        
    if coupon == "WELCOME10":
        if total >= 50:
            total = total - 10
    elif coupon == "HALF":
        total = total / 2
    else:
        raise ValueError("unknown coupon")
        
    return total


def compute_total(lines, coupon=None):
    total = sum(_get_line_price(line) for line in lines)
    total = _apply_coupon(total, coupon)
    return round(total, 2)
```