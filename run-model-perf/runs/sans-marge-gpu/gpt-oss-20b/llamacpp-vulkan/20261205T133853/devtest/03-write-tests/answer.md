```python
import unittest
from durations import parse_duration

class TestParseDuration(unittest.TestCase):
    def test_valid_durations(self):
        # Mapping from duration string to expected total seconds
        test_cases = {
            "1d": 86400,
            "2h": 7200,
            "30m": 1800,
            "45s": 45,
            "1h30m": 3600 + 1800,
            "2d3h": 2 * 86400 + 3 * 3600,
            "4h5m6s": 4 * 3600 + 5 * 60 + 6,
            "1d2h3m4s": 1 * 86400 + 2 * 3600 + 3 * 60 + 4,
            "0h": 0,
            "0001h": 3600,
            "999999999d": 999999999 * 86400,
        }
        for dur, expected in test_cases.items():
            with self.subTest(dur=dur):
                self.assertEqual(parse_duration(dur), expected)

    def test_invalid_empty(self):
        with self.assertRaises(ValueError):
            parse_duration("")

    def test_invalid_whitespace(self):
        for dur in ["1h 30m", " 1h30m", "1h30m ", "1h\n30m", "\t1h30m"]:
            with self.subTest(dur=dur):
                with self.assertRaises(ValueError):
                    parse_duration(dur)

    def test_invalid_no_unit(self):
        for dur in ["30", "12345", "0"]:
            with self.subTest(dur=dur):
                with self.assertRaises(ValueError):
                    parse_duration(dur)

    def test_invalid_partial(self):
        for dur in ["1h30m5", "1d2h3m4x"]:
            with self.subTest(dur=dur):
                with self.assertRaises(ValueError):
                    parse_duration(dur)

    def test_invalid_order(self):
        for dur in ["30m1h", "1h30m1d", "2h1d", "3m2h", "1s2m"]:
            with self.subTest(dur=dur):
                with self.assertRaises(ValueError):
                    parse_duration(dur)

    def test_invalid_duplicate(self):
        for dur in ["1h30m30m", "2d2d", "1s1s", "1h1h", "30m30m30m"]:
            with self.subTest(dur=dur):
                with self.assertRaises(ValueError):
                    parse_duration(dur)

    def test_zero_and_leading_zeros(self):
        self.assertEqual(parse_duration("0s"), 0)
        self.assertEqual(parse_duration("0000h"), 0)
        self.assertEqual(parse_duration("0d0h0m0s"), 0)

    def test_large_values(self):
        # Very large but still within int range
        large_dur = "999999999d999999999h999999999m999999999s"
        expected = (
            999999999 * 86400
            + 999999999 * 3600
            + 999999999 * 60
            + 999999999
        )
        self.assertEqual(parse_duration(large_dur), expected)

if __name__ == "__main__":
    unittest.main()
```