```python
import unittest
from durations import parse_duration

class TestParseDuration(unittest.TestCase):
    def test_valid_single_units(self):
        self.assertEqual(parse_duration("1d"), 86400)
        self.assertEqual(parse_duration("1h"), 3600)
        self.assertEqual(parse_duration("1m"), 60)
        self.assertEqual(parse_duration("1s"), 1)

    def test_valid_multiple_units(self):
        self.assertEqual(parse_duration("1d2h3m4s"), 93784)
        self.assertEqual(parse_duration("1h30m"), 5400)
        self.assertEqual(parse_duration("2d"), 172800)
        self.assertEqual(parse_duration("0s"), 0)

    def test_invalid_empty(self):
        with self.assertRaises(ValueError):
            parse_duration("")

    def test_invalid_whitespace(self):
        with self.assertRaises(ValueError):
            parse_duration("1d 2h")
        with self.assertRaises(ValueError):
            parse_duration(" 1d")
        with self.assertRaises(ValueError):
            parse_duration("1d ")

    def test_invalid_order(self):
        with self.assertRaises(ValueError):
            parse_duration("1s1m")
        with self.assertRaises(ValueError):
            parse_duration("1m1h")
        with self.assertRaises(ValueError):
            parse_duration("1h1d")

    def test_invalid_repeated_units(self):
        with self.assertRaises(ValueError):
            parse_duration("1d2d")
        with self.assertRaises(ValueError):
            parse_duration("1h1h")

    def test_invalid_characters_and_format(self):
        with self.assertRaises(ValueError):
            parse_duration("1x")
        with self.assertRaises(ValueError):
            parse_duration("1d2")
        with self.assertRaises(ValueError):
            parse_duration("a1d")
        with self.assertRaises(ValueError):
            parse_duration("1d2h3m4s5")
        with self.assertRaises(ValueError):
            parse_duration("1d2h3m4s6h")
        with self.assertRaises(ValueError):
            parse_duration("d")
        with self.assertRaises(ValueError):
            parse_duration("1")

if __name__ == "__main__":
    unittest.main()
```