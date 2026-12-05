```python
def compute_total(lines, coupon=None):
    """
    Calculate the total price for a list of order lines with optional coupon discounts.
    """
    total = 0.0
    for line in lines:
        total += _line_total(line)

    if coupon is not None:
        total = _apply_coupon(total, coupon)

    return round(total, 2)


# Helper constants
_TAX_RATE = 0.055
_BOOK_DISCOUNT = 0.0   # books only have tax
_FOOD_DISCOUNT_THRESHOLD = 10
_FOOD_DISCOUNT_RATE = 0.1
_GENERAL_TAX_RATE = 0.20

# Helper functions
def _line_total(line):
    """
    Compute the subtotal for a single line after applying tax and category-specific discounts.
    Raises ValueError for invalid quantity.
    """
    qty = line["qty"]
    if qty <= 0:
        raise ValueError("bad qty")

    base = line["price"] * qty

    if line["cat"] == "book":
        return base * (1 + _TAX_RATE)

    if line["cat"] == "food":
        taxed = base * (1 + _TAX_RATE)
        if qty >= _FOOD_DISCOUNT_THRESHOLD:
            taxed -= taxed * _FOOD_DISCOUNT_RATE
        return taxed

    # other categories
    return base * (1 + _GENERAL_TAX_RATE)


def _apply_coupon(total, coupon):
    """
    Adjust the total based on the provided coupon code.
    Raises ValueError for unknown coupons.
    """
    if coupon == "WELCOME10":
        if total >= 50:
            return total - 10
    elif coupon == "HALF":
        return total / 2
    else:
        raise ValueError("unknown coupon")

    return total
```