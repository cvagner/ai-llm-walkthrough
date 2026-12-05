```python
def _calculate_item_price(item):
    qty = item["qty"]
    if qty <= 0:
        raise ValueError("bad qty")

    base_total = item["price"] * qty
    category = item["cat"]

    if category == "book":
        return base_total * 1.055

    if category == "food":
        taxed_total = base_total * 1.055
        return taxed_total * 0.9 if qty >= 10 else taxed_total

    return base_total * 1.2


def _apply_coupon(total, coupon):
    if coupon is None:
        return total

    if coupon == "WELCOME10":
        return total - 10 if total >= 50 else total
    if coupon == "HALF":
        return total / 2

    raise ValueError("unknown coupon")


def compute_total(lines, coupon=None):
    total = sum(_calculate_item_price(line) for line in lines)
    total = _apply_coupon(total, coupon)
    return round(total, 2)
```