```python
import unittest
from durations import parse_duration

class TestParseDuration(unittest.TestCase):
    def test_single_units(self):
        self.assertEqual(parse_duration("1d"), 86400)
        self.assertEqual(parse_duration("1h"), 3600)
        self.assertEqual(parse_duration("1m"), 60)
        self.assertEqual(parse_duration("1s"), 1)

    def test_combined_units(self):
        self.assertEqual(parse_duration("1h30m"), 5400)
        self.assertEqual(parse_duration("2d"), 172800)
        self.assertEqual(parse_duration("1d2h3m4s"), 93784)

    def test_ordering(self):
        self.assertEqual(parse_duration("1d2h3m4s"), 93784)
        self.assertEqual(parse_duration("2h30m"), 9000)
        self.assertEqual(parse_duration("45s"), 45)

    def test_empty_input(self):
        with self.assertRaises(ValueError) as cm:
            parse_duration("")
        self.assertEqual(str(cm.exception), "empty duration")

    def test_invalid_input(self):
        with self.assertRaises(ValueError) as cm:
            parse_duration("1x")
        self.assertEqual(str(cm.exception), "invalid duration: '1x'")

    def test_whitespace_not_allowed(self):
        with self.assertRaises(ValueError) as cm:
            parse_duration("1h 30m")
        self.assertEqual(str(cm.exception), "invalid duration: '1h 30m'")

    def test_units_out_of_order(self):
        with self.assertRaises(ValueError) as cm:
            parse_duration("1m2h")
        self.assertEqual(str(cm.exception), "unit out of order: '1m2h'")

    def test_invalid_units(self):
        with self.assertRaises(ValueError) as cm:
            parse_duration("1x")
        self.assertEqual(str(cm.exception), "invalid duration: '1x'")

    def test_partial_match(self):
        with self.assertRaises(ValueError) as cm:
            parse_duration("1h30")
        self.assertEqual(str(cm.exception), "invalid duration: '1h30'")

    def test_multiple_digits(self):
        self.assertEqual(parse_duration("123d45h67m89s"), 123*86400 + 45*3600 + 67*60 + 89)

    def test_zero_values(self):
        self.assertEqual(parse_duration("0d1h0m0s"), 3600)

    def test_single_digit(self):
        self.assertEqual(parse_duration("5s"), 5)
        self.assertEqual(parse_duration("5m"), 300)
        self.assertEqual(parse_duration("5h"), 18000)
        self.assertEqual(parse_duration("5d"), 432000)
```