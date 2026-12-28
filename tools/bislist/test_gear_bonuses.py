#!/usr/bin/env python3
"""python3 tools/bislist/test_gear_bonuses.py"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_data  # noqa: E402
import gear_bonuses as gb  # noqa: E402


class Texts(unittest.TestCase):
    def test_counted(self):
        for text, stats in (
            ("Increased Defense +7.", {"def": 7}),
            ("Increases Defense by 7.", {"def": 7}),
            ("Improves your chance to hit by 1.0%.", {"hit": 1}),
            ("Improves your chance to get a critical strike by 1.5%.", {"crit": 1.5}),
            ("Improves your chance to get a critical strike with melee attacks by 1.0%.", {"pcrit": 1}),
            ("Improves your chance to get a critical strike with spells by 2.0%.", {"scrit": 2}),
            ("Reduces the chance for your melee attacks to be Dodged or Parried by 1.2%.", {"exp": 1.2}),
            ("+24 Attack Power.", {"ap": 24}),
            ("Increases damage and healing done by magical spells and effects by up to 18.", {"sp": 18}),
            ("Increases healing done by up to 26 and damage done by up to 9 for all magical spells and effects.",
             {"heal": 26, "sd": 9}),
            ("Increases damage done by Holy spells and effects by up to 29.", {"school2": 29}),
        ):
            self.assertEqual(gb.stats_of(text), stats, text)

    def test_not_counted(self):
        for text in ("+15 Attack Power against Humanoids.", "Increases Attack Power against Demons by 36.",
                     "Improves your chance to get a critical strike with all Shock spells by 2%.",
                     "Increases damage done by your spells and effects by up to 21 when fighting Demons.",
                     "Your attacks have a chance to increase your Attack Power by 40.",
                     "Improves your chance to hit with Taunt and Challenging Shout by 5%.", "+20 Stamina."):
            self.assertIsNone(gb.stats_of(text), text)

    def test_a_text_with_a_computed_number_is_left_out(self):
        self.assertIsNone(gb.read_text(["heals for ", {"n": 1}]))


class Collect(unittest.TestCase):
    def test_sets(self):
        data = {"spells": {"1": {"d": ["Increases Defense by 7."]}, "2": {"d": ["+20 Stamina."]},
                           "3": {"d": ["Improves your chance to juggle by 3%."]}},
                "sets": {"5": {"n": "A", "b": [[2, 1], [3, 2]]}, "6": {"n": "B", "b": [[2, 2], [4, 3]]}}}
        sets, unread = gb.collect(data)
        self.assertEqual(sets, {"5": {"name": "A", "bonuses": [[2, {"def": 7}]]}})
        self.assertEqual(unread, ["Improves your chance to juggle by 3%."])

    def test_enchants(self):
        zero = [0] * 40
        kit = zero[:]
        kit[2], kit[22] = 10, 4
        out = gb.collect_enchants([
            {"effectId": 8719, "spellId": 1306907, "name": "Kit", "unitStats": {"stats": kit}},
            {"effectId": 7664, "spellId": 1, "name": "Shield", "unitStats": {"stats": zero}},
            {"effectId": 41, "spellId": 2, "name": "Chest", "unitStats": {"stats": zero}},
            {"effectId": 41, "spellId": 3, "name": "Bracer", "unitStats": {"stats": zero}}])
        self.assertEqual(out["8719"]["stats"], {"def": 4})
        self.assertEqual(out["7664"]["stats"], {"crit": 1})
        self.assertEqual(out["41"], {"names": ["Chest", "Bracer"], "spells": [2, 3], "stats": {}})

    def test_a_rating_stops_the_run(self):
        stats = [0] * 40
        stats[17] = 10
        with self.assertRaises(SystemExit):
            gb.collect_enchants([{"effectId": 1, "name": "x", "unitStats": {"stats": stats}}])


class Lines(unittest.TestCase):
    BONUSES = {"sets": {"5": {"name": "A", "bonuses": [[2, {"def": 7}], [4, {"heal": 26, "sd": 9}]]}},
               "enchants": {"904": {"names": ["Bracer - Agility"], "spells": [10], "stats": {"agi": 5}},
                            "7656": {"names": ["Bracer - Agility", "Other"], "spells": [11], "stats": {"agi": 9}},
                            "1506": {"names": ["Lesser"], "spells": [12], "stats": {"str": 8}}}}

    def test_lines(self):
        text = "\n".join(build_data.bonus_lines(self.BONUSES, {11: "Bracer - Agility", 99: "Other", 15397: "x"}))
        self.assertIn('D.setBonus = "5:2 def=7;4 heal=26,sd=9"', text)
        self.assertIn('D.enchGives = "904:agi=5|1506:str=8|7656:agi=9"', text)
        self.assertIn("D.enchEffect = {[11]=7656,[99]=7656,[15397]=1506}", text)

    def test_two_enchants_of_one_name_are_not_guessed(self):
        self.assertIn("D.enchEffect = {}", "\n".join(build_data.bonus_lines(self.BONUSES, {98: "Bracer - Agility"})))


if __name__ == "__main__":
    unittest.main()
