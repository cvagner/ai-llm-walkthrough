import unittest
from solution import TTLCache

class Clock:
    def __init__(self): self.t = 0.0
    def __call__(self): return self.t

class T(unittest.TestCase):
    def setUp(self):
        self.clk = Clock()
        self.c = TTLCache(2, 10, clock=self.clk)
    def test_bad_capacity(self):
        with self.assertRaises(ValueError):
            TTLCache(0, 1)
    def test_lru_eviction(self):
        self.c.set("a", 1); self.c.set("b", 2)
        self.c.get("a")
        self.c.set("c", 3)
        self.assertIsNone(self.c.get("b"))
        self.assertEqual(self.c.get("a"), 1)
        self.assertEqual(self.c.get("c"), 3)
    def test_expiry_boundary(self):
        self.c.set("a", 1)
        self.clk.t = 9.999
        self.assertEqual(self.c.get("a"), 1)
        self.clk.t = 10
        self.assertEqual(self.c.get("a", "x"), "x")
    def test_expired_dropped_before_lru(self):
        self.c.set("a", 1)
        self.clk.t = 5
        self.c.set("b", 2)
        self.clk.t = 11      # a expiré, b vivant
        self.c.set("c", 3)
        self.assertEqual(self.c.get("b"), 2)
        self.assertEqual(self.c.get("c"), 3)
    def test_contains_no_recency(self):
        self.c.set("a", 1); self.c.set("b", 2)
        self.assertIn("a", self.c)
        self.c.set("c", 3)   # a reste le moins récent : évincé
        self.assertNotIn("a", self.c)
    def test_replace_refreshes(self):
        self.c.set("a", 1)
        self.clk.t = 8
        self.c.set("a", 2)
        self.clk.t = 15
        self.assertEqual(self.c.get("a"), 2)
    def test_len(self):
        self.c.set("a", 1); self.clk.t = 5; self.c.set("b", 2)
        self.assertEqual(len(self.c), 2)
        self.clk.t = 12
        self.assertEqual(len(self.c), 1)

if __name__ == "__main__":
    unittest.main()
