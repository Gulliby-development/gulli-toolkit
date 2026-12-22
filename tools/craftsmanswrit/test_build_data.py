#!/usr/bin/env python3
"""Tests of build_data.py: AllTheThings may change the spaces inside its tables."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_data  # noqa: E402

WRIT = """
prof(ALCHEMY, {
	q(94260, {	-- Craftsman's Writ: Catseye Draught [Expert]
		qs = 264060,	-- Craftsman's Writ: Catseye Draught (QS!)
		cr = 262143,	-- Scout Raroul
		%s,
		groups = {
			objective(2, {	-- 0/1 Catseye Draught
				%s,	-- Catseye Draught
			}),
		},
	}),
"""


class Spacing(unittest.TestCase):
    def test_spaces_inside_tables_do_not_matter(self):
        for coord, cost in (
            ("coord = { 72.4, 52.4, MAP.FERALAS }", 'cost = { { "i", 10592, 3 } }'),
            ("coord = {72.4, 52.4, MAP.FERALAS}", 'cost = {{ "i", 10592, 3 }}'),
            ("coord={ 72.4,52.4,MAP.FERALAS }", 'cost={{"i",10592,3}}'),
        ):
            with self.subTest(cost=cost):
                (w,), npcs, _ = build_data.parse(WRIT % (coord, cost))
                self.assertEqual((w["item"], w["count"]), (10592, 3))
                self.assertEqual((w["map"], w["x"], w["y"]), (1444, 72.4, 52.4))
                self.assertEqual(npcs, {262143: "Scout Raroul"})

    def test_a_writ_without_its_item_stops_the_run(self):
        with self.assertRaises(SystemExit):
            build_data.parse(WRIT % ("coord = { 72.4, 52.4, MAP.FERALAS }", "cost = 5"))


if __name__ == "__main__":
    unittest.main()
