```python
def compute_total(lines, coupon=None):
    total = 0
    for line in lines:
        if line["qty"] <= 0:
            raise ValueError("bad qty")
        price = _calculate_line_price(line)
        total += price
    total = _apply_coupon(total, coupon)
    return round(total, 2)


def _calculate_line_price(line):
    base_price = line["price"] * line["qty"]
    category = line["cat"]
    
    if category in ("book", "food"):
        price_with_tax = base_price * 1.055
        if category == "food" and line["qty"] >= 10:
            return price_with_tax * 0.9
        return price_with_tax
    else:
        return base_price * 1.2


def _apply_coupon(total, coupon):
    if coupon is None:
        return total
    
    if coupon == "WELCOME10":
        if total >= 50:
            return total - 10
    elif coupon == "HALF":
        return total / 2
    else:
        raise ValueError("unknown coupon")
    
    return total
```