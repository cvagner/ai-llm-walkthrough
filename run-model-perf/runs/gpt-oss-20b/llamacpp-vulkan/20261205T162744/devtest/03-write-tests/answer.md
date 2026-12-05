```python
import unittest
from durations import parse_duration

class TestParseDuration(unittest.TestCase):
    # Valid cases: mapping of input string to expected number of seconds
    VALID_CASES = {
        "1d": 86400,
        "2d": 172800,
        "1h": 3600,
        "2h": 7200,
        "1m": 60,
        "2m": 120,
        "1s": 1,
        "2s": 2,
        "1d2h": 86400 + 7200,
        "1h2m": 3600 + 120,
        "1m2s": 60 + 2,
        "1h2s": 3600 + 2,
        "1d2h3m": 86400 + 7200 + 180,
        "1d2h3m4s": 86400 + 7200 + 180 + 4,
        "1h30m60s": 3600 + 1800 + 60,
        "10m30s": 600 + 30,
        "0d": 0,
        "0h": 0,
        "0m": 0,
        "0s": 0,
        "0d0h0m0s": 0,
        "00s": 0,
        "01h": 3600,
        "0001d": 86400,
        "1h30m": 3600 + 1800,
        "1h30m0s": 3600 + 1800,
        "1h30m60s0d": 3600 + 1800 + 60,  # 0d at end is still 0
    }

    def test_valid_durations(self):
        for text, expected in self.VALID_CASES.items():
            with self.subTest(text=text):
                self.assertEqual(parse_duration(text), expected)

    # Invalid cases: list of input strings that should raise ValueError
    INVALID_CASES = [
        "",                     # empty string
        " ",                    # whitespace only
        "5x",                   # unknown unit
        "1h2h",                 # repeated unit
        "1h2m3s4d",             # out of order (d after s)
        "1m2h",                 # out of order (h after m)
        "1d2h3m4s5",            # trailing number without unit
        "1d2h3m4",              # trailing number without unit
        "1d2h3m4s0",            # trailing number without unit
        "1h30m60s5d",           # out of order (d after s)
        "1h30m60s5",            # trailing number
        "1h30m60",              # trailing number
        "1h30m 60s",            # whitespace inside
        "1h30m60s ",            # trailing space
        " 1h30m60s",            # leading space
        "\n1h30m60s",           # newline
        "\t1h30m60s",           # tab
        "-1h",                  # negative number
        "1h-30m",               # negative number inside
        "1h30m-5s",             # negative number at end
        "1h30m5s6",             # trailing number
        "1h30m5s6d",            # out of order
        "1d2h3m4s5d",           # out of order
        "1D",                   # uppercase unit (invalid)
        "1h2M",                 # uppercase unit (invalid)
        "1h2m3S",               # uppercase unit (invalid)
        "1h2m3s4",              # trailing number
        "1h2m3s4x",             # unknown unit at end
        "1h2m3s4d5",            # trailing number after all units
    ]

    def test_invalid_durations(self):
        for text in self.INVALID_CASES:
            with self.subTest(text=text):
                with self.assertRaises(ValueError):
                    parse_duration(text)

    def test_non_integer_units(self):
        # These strings contain non-integer digits, e.g., decimal points or letters
        invalids = ["1.5h", "h1", "1h2.5m", "1h2m3.0s", "1h2m3s4.5d"]
        for text in invalids:
            with self.subTest(text=text):
                with self.assertRaises(ValueError):
                    parse_duration(text)

    def test_order_enforcement(self):
        # Explicitly test ordering errors
        order_errors = ["1d2h3m4s5d", "1h2m3s4d", "1m2h3s", "1s2m3h"]
        for text in order_errors:
            with self.subTest(text=text):
                with self.assertRaises(ValueError):
                    parse_duration(text)

    def test_leading_zeros_and_large_numbers(self):
        # Leading zeros should be accepted
        self.assertEqual(parse_duration("001h"), 3600)
        self.assertEqual(parse_duration("0001d"), 86400)
        # Very large number
        large = "123456789d"
        expected = 123456789 * 86400
        self.assertEqual(parse_duration(large), expected)

if __name__ == "__main__":
    unittest.main()
```