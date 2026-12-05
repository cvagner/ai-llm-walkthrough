import unittest
from solution import parse_config

SAMPLE = '''
# top comment
name = demo
[server]
host=0.0.0.0
port = 8080
debug = TRUE
motd = "Hello \\"world\\" # not a comment\\nbye"
path = C:\\tmp  # inline comment
  ; indented comment
[client]
retries = -3
label = "  spaced  "
'''

class T(unittest.TestCase):
    def setUp(self):
        self.c = parse_config(SAMPLE)
    def test_root(self):
        self.assertEqual(self.c[""], {"name": "demo"})
    def test_types(self):
        s = self.c["server"]
        self.assertEqual(s["host"], "0.0.0.0")
        self.assertIs(s["debug"], True)
        self.assertEqual(s["port"], 8080)
        self.assertEqual(self.c["client"]["retries"], -3)
    def test_quoted(self):
        self.assertEqual(self.c["server"]["motd"], 'Hello "world" # not a comment\nbye')
        self.assertEqual(self.c["client"]["label"], "  spaced  ")
    def test_inline_comment(self):
        self.assertEqual(self.c["server"]["path"], "C:\\tmp")
    def test_duplicate(self):
        with self.assertRaises(ValueError):
            parse_config("[a]\nx=1\nx=2\n")
    def test_malformed(self):
        with self.assertRaises(ValueError):
            parse_config("[a]\njust some words\n")
    def test_same_key_other_section(self):
        self.assertEqual(parse_config("x=1\n[a]\nx=2"), {"": {"x": 1}, "a": {"x": 2}})

if __name__ == "__main__":
    unittest.main()
