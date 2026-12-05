```python
import unittest
from durations import parse_duration

class TestParseDuration(unittest.TestCase):
    def test_valid_durations(self):
        """Test that valid duration strings are parsed correctly into seconds."""
        self.assertEqual(parse_duration("1d"), 86400)
        self.assertEqual(parse_duration("1h"), 3600)
        self.assertEqual(parse_duration("1m"), 60)
        self.assertEqual(parse_duration("1s"), 1)
        self.assertEqual(parse_duration("1d1h"), 90000)
        self.assertEqual(parse_duration("1d1h1m1s"), 90061)
        self.assertEqual(parse_duration("1d2h3m4s"), 93784)
        self.assertEqual(parse_duration("1h30m"), 5400)
        self.assertEqual(parse_duration("2d2h2m2s"), 180122)
        self.assertEqual(parse_duration("0d0h0m0s"), 0)

    def test_empty_input(self):
        """Test that an empty string raises a ValueError."""
        with self.assertRaisesRegex(ValueError, "empty duration"):
            parse_duration("")

    def test_out_of_order_and_duplicate_units(self):
        """Test that units appearing out of order or being duplicated raises a ValueError."""
        # Out of order: d, h, m, s
        out_of_order_cases = [
            "1h1d",
            "1m1h",
            "1s1m",
            "1d1s1m",
            "1s1h1m1d",
        ]
        for case in out_of_order_cases:
            with self.subTest(case=case):
                with self.assertRaisesRegex(ValueError, "unit out of order"):
                    parse_duration(case)
        
        # Duplicate units
        duplicate_cases = [
            "1d1d",
            "1h1h",
            "1m1m",
            "1s1s",
        ]
        for case in duplicate_cases:
            with self.subTest(case=case):
                with self.assertRaisesRegex(ValueError, "unit out of order"):
                    parse_duration(case)

    def test_invalid_format_and_extra_characters(self):
        """Test that invalid characters, whitespace, or malformed structures raise a ValueError."""
        # These should trigger the "invalid duration" error due to pos != len(text)
        # or because the regex fails to match the entire string.
        invalid_syntax_cases = [
            "1 d",          # Whitespace
            "1h 30m",       # Whitespace
            " 1h",          # Leading whitespace
            "1h ",          # Trailing whitespace
            "1d!h",         # Special characters
            "1d2x",         # Invalid unit
            "X1d",          # Leading invalid characters
            "1d1h-1m",      # Signs
            "1d1h2x",       # Invalid unit at end
            "h1s",          # Missing digit
            "1d1h30",       # Missing unit for the last number
        ]
        for case in invalid_syntax_cases:
            with self.subTest(case=case):
                with self.assertRaisesRegex(ValueError, "invalid duration"):
                    parse_duration(case)

if __name__ == "__main__":
    unittest.main()
```