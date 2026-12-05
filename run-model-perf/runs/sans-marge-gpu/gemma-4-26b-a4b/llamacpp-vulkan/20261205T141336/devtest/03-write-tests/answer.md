```python
import unittest
from durations import parse_duration

class TestParseDuration(unittest.TestCase):
    def test_valid_single_units(self):
        self.assertEqual(parse_duration("1s"), 1)
        self.assertEqual(parse_duration("1m"), 60)
        self.assertEqual(parse_duration("1h"), 3600)
        self.assertEqual(parse_duration("1d"), 86400)
        self.assertEqual(parse_duration("0s"), 0)
        self.assertEqual(parse_duration("0d1h"), 3600)

    def test_valid_combined_units(self):
        self.assertEqual(parse_duration("1d1h1m1s"), 90061)
        self.assertEqual(parse_duration("1d2h3m4s"), 93784)
        self.assertEqual(parse_duration("2d"), 172800)
        self.assertEqual(parse_duration("1h30m"), 5400)
        self.assertEqual(parse_duration("45s"), 45)
        self.assertEqual(parse_duration("1m10s"), 70)

    def test_empty_input(self):
        with self.assertRaisesRegex(ValueError, "empty duration"):
            parse_duration("")

    def test_invalid_order(self):
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1h1d")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1m1h")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1s1m")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1d1s1h")

    def test_duplicate_units(self):
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1h1h")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1s1s")

    def test_invalid_characters_and_whitespace(self):
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("1h 30m")
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("1x")
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("1.5h")
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("h1")
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("1h!")
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration(" 1h")
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("1h ")

    def test_junk_at_start_or_end(self):
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("extra1h")
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("1hextra")
        with self.assertRaisesRegex(ValueError, "invalid duration"):
            parse_duration("1h30m extra")

    def test_multiple_digits(self):
        self.assertEqual(parse_duration("10d20h30m40s"), 937840)
        self.assertEqual(parse_duration("0d0h0m0s"), 0)

if __name__ == "__main__":
    unittest.main()
```