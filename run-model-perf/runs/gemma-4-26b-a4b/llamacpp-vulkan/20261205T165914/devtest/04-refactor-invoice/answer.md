```python
def compute_total(lines, coupon=None):
    """
    Computes the total price for a list of items with category-specific logic
    and optional coupon discounts.
    """

    def _calculate_item_price(item):
        qty = item["qty"]
        price = item["price"]
        category = item["cat"]

        if qty <= 0:
            raise ValueError("bad qty")

        base_amount = price * qty

        if category == "book":
            return base_amount * 1.055

        if category == "food":
            # Base food price includes a 5.5% markup
            subtotal = base_amount * 1.055
            # 10% discount if quantity is 10 or more
            if qty >= 10:
                subtotal *= 0.9
            return subtotal

        # Other categories have a 20% markup
        return base_amount * 1.2

    def _apply_coupon(total, coupon_code):
        if coupon_code is None:
            return total

        if coupon_code == "WELCOME10":
            return total - 10 if total >= 50 else total
        
        if coupon_code == "HALF":
            return total / 2

        raise ValueError("unknown coupon")

    total_sum = sum(_calculate_item_price(line) for line in lines)
    final_total = _apply_coupon(total_sum, coupon)

    return round(final_total, 2)
```