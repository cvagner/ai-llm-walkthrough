import random, unittest
from solution import compute_total

def ref(lines, coupon=None):
    t = 0
    for l in lines:
        if l["qty"] <= 0:
            raise ValueError("bad qty")
        if l["cat"] == "book":
            p = l["price"] * l["qty"]; p = p + p * 0.055
        elif l["cat"] == "food":
            p = l["price"] * l["qty"]; p = p + p * 0.055
            if l["qty"] >= 10:
                p = p - p * 0.1
        else:
            p = l["price"] * l["qty"]; p = p + p * 0.2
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

class T(unittest.TestCase):
    def test_random_equivalence(self):
        rnd = random.Random(42)
        for _ in range(3000):
            lines = [{"cat": rnd.choice(["book", "food", "tool", "toy"]), "qty": rnd.randint(1, 15),
                      "price": round(rnd.uniform(0.5, 40), 2)} for _ in range(rnd.randint(0, 6))]
            coupon = rnd.choice([None, "WELCOME10", "HALF"])
            self.assertEqual(compute_total(lines, coupon), ref(lines, coupon), (lines, coupon))
    def test_errors(self):
        with self.assertRaises(ValueError):
            compute_total([{"cat": "book", "qty": 0, "price": 1}])
        with self.assertRaises(ValueError):
            compute_total([], "NOPE")
    def test_default_arg(self):
        self.assertEqual(compute_total([]), 0)

if __name__ == "__main__":
    unittest.main()
