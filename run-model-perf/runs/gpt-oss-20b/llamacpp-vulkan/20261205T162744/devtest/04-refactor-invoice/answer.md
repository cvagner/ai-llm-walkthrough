```python
def _apply_tax(amount: float, rate: float) -> float:
    """Apply tax to a monetary amount."""
    return amount + amount * rate


def _apply_discount(amount: float, rate: float) -> float:
    """Apply discount to a monetary amount."""
    return amount - amount * rate


def _compute_line_total(line: dict) -> float:
    """Calculate the total for a single line item."""
    qty = line["qty"]
    if qty <= 0:
        raise ValueError("bad qty")

    base = line["price"] * qty

    # Tax rates
    if line["cat"] in ("book", "food"):
        base = _apply_tax(base, 0.055)
    else:
        base = _apply_tax(base, 0.20)

    # Food discount for 10 or more items
    if line["cat"] == "food" and qty >= 10:
        base = _apply_discount(base, 0.10)

    return base


def compute_total(lines, coupon=None):
    total = sum(_compute_line_total(l) for l in lines)

    if coupon is not None:
        if coupon == "WELCOME10":
            if total >= 50:
                total -= 10
        elif coupon == "HALF":
            total /= 2
        else:
            raise ValueError("unknown coupon")

    return round(total, 2)
```