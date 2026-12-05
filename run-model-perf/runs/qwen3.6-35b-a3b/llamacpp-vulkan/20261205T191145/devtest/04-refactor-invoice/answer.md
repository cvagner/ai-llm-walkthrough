```python
def compute_total(lines, coupon=None):
    total = 0
    for line in lines:
        if line["qty"] <= 0:
            raise ValueError("bad qty")
        total += _calculate_line_price(line)

    if coupon is not None:
        total = _apply_coupon(total, coupon)

    return round(total, 2)


def _calculate_line_price(line):
    base = line["price"] * line["qty"]
    cat = line["cat"]
    if cat == "book":
        return base + base * 0.055
    if cat == "food":
        with_tax = base + base * 0.055
        return with_tax - with_tax * 0.1 if line["qty"] >= 10 else with_tax
    return base + base * 0.2


def _apply_coupon(total, coupon):
    if coupon == "WELCOME10":
        if total >= 50:
            total -= 10
    elif coupon == "HALF":
        total /= 2
    else:
        raise ValueError("unknown coupon")
    return total
```