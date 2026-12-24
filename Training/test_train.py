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

    def test_invalid_split_preserves_existing_model(self):
        import tempfile
        from pathlib import Path
        from unittest.mock import patch
        import train

        with tempfile.TemporaryDirectory() as folder:
            data = Path(folder)
            output = data / "weights"
            output.write_text("original")
            with patch.multiple(train, DATA=data, OUTPUT=output, SPLIT=3, create=True):
                for en, ko in [(3, 3), (4, 3), (3, 4), (0, 4), (4, 4)]:
                    (data / "en-train.txt").write_text("abc\n" * en)
                    (data / "ko-train.txt").write_text("xyz\n" * ko)
                    with self.assertRaises(ValueError):
                        train.train()
                    self.assertEqual(output.read_text(), "original")
                (data / "en-train.txt").write_text("aaaaa\n" * 4)
                with self.assertRaises(ValueError):
                    train.train()
                self.assertEqual(output.read_text(), "original")
