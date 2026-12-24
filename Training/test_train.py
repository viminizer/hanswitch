import unittest

from prepare import keyboard
from train import features, grams, ratios


class TrainingTests(unittest.TestCase):
    def test_keyboard(self):
        self.assertEqual(keyboard("안녕하세요"), "dkssudgktpdy")
        self.assertEqual(keyboard("값괜찮아"), "rkqtrhoscksgdk")
        self.assertEqual(keyboard("있다"), "dlTek")

    def test_word_boundaries_and_unseen_features(self):
        self.assertEqual(grams("Ab", 2), ["^a", "ab", "b$"])
        self.assertEqual(features("ab", {}), [1.0, 0.0, 0.0, 2/12])

    def test_ratio_sign(self):
        table = ratios(["hello"] * 5, ["dkssud"] * 5, 3)
        self.assertLess(table["hel"], 0)
        self.assertGreater(table["dks"], 0)
