Refactor this function to make it readable and maintainable (small helpers, clear names, no duplicated logic).
The behaviour, the name and the signature must stay exactly the same, including rounding and errors.
Return the complete refactored module.

```python
def compute_total(lines, coupon=None):
    t = 0
    for l in lines:
        if l["qty"] <= 0:
            raise ValueError("bad qty")
        if l["cat"] == "book":
            p = l["price"] * l["qty"]
            p = p + p * 0.055
        elif l["cat"] == "food":
            p = l["price"] * l["qty"]
            p = p + p * 0.055
            if l["qty"] >= 10:
                p = p - p * 0.1
        else:
            p = l["price"] * l["qty"]
            p = p + p * 0.2
        t = t + p
    if coupon is not None:
        if coupon == "WELCOME10":
            if t >= 50:
                t = t - 10
        elif coupon == "HALF":
            t = t / 2
        else:
            raise ValueError("unknown coupon")
    return round(t, 2)
```
