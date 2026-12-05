import unittest
from solution import slugify

class T(unittest.TestCase):
    def test_basic(self):
        self.assertEqual(slugify("Hello, World!"), "hello-world")
    def test_accents(self):
        self.assertEqual(slugify("Équipe d'été à Noël"), "equipe-d-ete-a-noel")
    def test_eszett(self):
        self.assertEqual(slugify("Größe"), "grosse")
    def test_runs(self):
        self.assertEqual(slugify("  a__b -- c  "), "a-b-c")
    def test_empty(self):
        self.assertEqual(slugify("!!! ???"), "")
    def test_cut_at_hyphen(self):
        self.assertEqual(slugify("alpha beta gamma delta", max_len=12), "alpha-beta")
    def test_hard_cut(self):
        self.assertEqual(slugify("abcdefghijklmnop", max_len=5), "abcde")
    def test_no_trailing_hyphen(self):
        s = slugify("abc def", max_len=4)
        self.assertEqual(s, "abc")
    def test_digits(self):
        self.assertEqual(slugify("Version 2.0 — RC1"), "version-2-0-rc1")

if __name__ == "__main__":
    unittest.main()
