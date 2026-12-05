```python
import unittest

from durations import parse_duration


class TestParseDurationValid(unittest.TestCase):
    def test_single_units(self):
        self.assertEqual(parse_duration("1d"), 86400)
        self.assertEqual(parse_duration("1h"), 3600)
        self.assertEqual(parse_duration("1m"), 60)
        self.assertEqual(parse_duration("1s"), 1)

    def test_multi_digit_values(self):
        self.assertEqual(parse_duration("10m"), 600)
        self.assertEqual(parse_duration("12h"), 43200)
        self.assertEqual(parse_duration("365d"), 31536000)
        self.assertEqual(parse_duration("100000s"), 100000)

    def test_leading_zeros_allowed(self):
        self.assertEqual(parse_duration("007s"), 7)
        self.assertEqual(parse_duration("00h"), 0)

    def test_zero_components(self):
        self.assertEqual(parse_duration("0s"), 0)
        self.assertEqual(parse_duration("0d"), 0)
        self.assertEqual(parse_duration("0d0h0m0s"), 0)
        self.assertEqual(parse_duration("0d1s"), 1)
        self.assertEqual(parse_duration("1h0s"), 3600)

    def test_documented_examples(self):
        self.assertEqual(parse_duration("1h30m"), 5400)
        self.assertEqual(parse_duration("2d"), 172800)
        self.assertEqual(parse_duration("45s"), 45)
        self.assertEqual(parse_duration("1d2h3m4s"), 93784)

    def test_full_order_sums_components(self):
        self.assertEqual(parse_duration("3d"), 3 * 86400)
        self.assertEqual(parse_duration("3d4h"), 3 * 86400 + 4 * 3600)
        self.assertEqual(parse_duration("3d4h5m"), 3 * 86400 + 4 * 3600 + 5 * 60)
        self.assertEqual(
            parse_duration("3d4h5m6s"),
            3 * 86400 + 4 * 3600 + 5 * 60 + 6,
        )

    def test_missing_intermediate_units_is_fine(self):
        self.assertEqual(parse_duration("2d4s"), 2 * 86400 + 4)
        self.assertEqual(parse_duration("1h1s"), 3601)

    def test_large_values(self):
        self.assertEqual(parse_duration("999999d99h99m99s"),
                         999999 * 86400 + 99 * 3600 + 99 * 60 + 99)

    def test_returns_int(self):
        self.assertIsInstance(parse_duration("1h30m"), int)
        self.assertIsInstance(parse_duration("0s"), int)

    def test_no_whitespace_accepted(self):
        # exactly the documented valid forms contain no whitespace
        self.assertEqual(parse_duration("1d2h3m4s".replace(" ", "")), 93784)


class TestParseDurationInvalid(unittest.TestCase):
    def test_empty_string(self):
        with self.assertRaisesRegex(ValueError, "empty duration"):
            parse_duration("")

    def test_whitespace_only(self):
        with self.assertRaises(ValueError):
            parse_duration(" ")

    def test_no_units(self):
        with self.assertRaises(ValueError):
            parse_duration("abc")

    def test_digits_only(self):
        with self.assertRaises(ValueError):
            parse_duration("10")

    def test_unit_without_digits(self):
        with self.assertRaises(ValueError):
            parse_duration("h")
        with self.assertRaises(ValueError):
            parse_duration("d1")
        with self.assertRaises(ValueError):
            parse_duration("h2")

    def test_trailing_digits_without_unit(self):
        with self.assertRaises(ValueError):
            parse_duration("1d1")
        with self.assertRaises(ValueError):
            parse_duration("1h30")

    def test_trailing_junk(self):
        with self.assertRaises(ValueError):
            parse_duration("1d1x")
        with self.assertRaises(ValueError):
            parse_duration("1dh")
        with self.assertRaises(ValueError):
            parse_duration("1s!")

    def test_leading_junk(self):
        with self.assertRaises(ValueError):
            parse_duration("x1s")
        with self.assertRaises(ValueError):
            parse_duration("-1h")
        with self.assertRaises(ValueError):
            parse_duration("+1h")

    def test_whitespace_not_allowed(self):
        with self.assertRaises(ValueError):
            parse_duration("1h 30m")
        with self.assertRaises(ValueError):
            parse_duration("1 d")
        with self.assertRaises(ValueError):
            parse_duration(" 1h")
        with self.assertRaises(ValueError):
            parse_duration("1h ")

    def test_uppercase_units_rejected(self):
        with self.assertRaises(ValueError):
            parse_duration("1H")
        with self.assertRaises(ValueError):
            parse_duration("1H30M")

    def test_unknown_unit_letter(self):
        with self.assertRaises(ValueError):
            parse_duration("1w")
        with self.assertRaises(ValueError):
            parse_duration("1h1x")

    def test_out_of_order_units(self):
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1s1h")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1m1h")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("2m1d")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1h1m1s1d")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("30m1h")

    def test_repeated_units(self):
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1h1h")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("2h1h")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1d1d")
        with self.assertRaisesRegex(ValueError, "unit out of order"):
            parse_duration("1s0s")

    def test_error_for_mixed_case_and_order(self):
        with self.assertRaises(ValueError):
            parse_duration("1d2m1h3s")


if __name__ == "__main__":
    unittest.main()
```