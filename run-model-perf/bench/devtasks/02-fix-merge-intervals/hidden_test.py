import unittest
from solution import merge_intervals

class T(unittest.TestCase):
    def test_unsorted(self):
        self.assertEqual(merge_intervals([(5, 7), (1, 3), (2, 4)]), [(1, 4), (5, 7)])
    def test_touching_shared_bound(self):
        self.assertEqual(merge_intervals([(1, 3), (3, 5)]), [(1, 5)])
    def test_adjacent_not_merged(self):
        self.assertEqual(merge_intervals([(1, 2), (3, 4)]), [(1, 2), (3, 4)])
    def test_contained(self):
        self.assertEqual(merge_intervals([(1, 10), (2, 3), (4, 5)]), [(1, 10)])
    def test_empty(self):
        self.assertEqual(merge_intervals([]), [])
    def test_input_untouched(self):
        data = [(3, 4), (1, 2)]
        merge_intervals(data)
        self.assertEqual(data, [(3, 4), (1, 2)])

if __name__ == "__main__":
    unittest.main()
