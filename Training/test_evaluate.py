import tempfile
import unittest
from pathlib import Path

from evaluate import replay


class ReplayTests(unittest.TestCase):
    def test_only_word_end_decisions_consume_manual_hint(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "example.log"
            path.write_text("""layout changed: manual #1 from=ko to=en
context: earlierWords=0
word: mode=en keys=abc afterEnglish=false
decision: action=switch reason=sample
word: mode=en keys=skip afterEnglish=false
decision: action=keep reason=sample
reset by enter
context: earlierWords=1
word: mode=en keys=abc afterEnglish=true
decision: action=keep reason=sample
""")
            first, second = replay(path)
            self.assertEqual((first.manual, first.expected, first.line), (True, "switch", 3))
            self.assertTrue(second.context)
            self.assertFalse(second.manual)

    def test_short_word_consumes_manual_hint(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "example.log"
            path.write_text("""layout changed: manual #1 from=ko to=en
context: earlierWords=0
  -> no change
context: earlierWords=1
word: mode=en keys=abc afterEnglish=true
decision: action=keep reason=sample
""")
            first, = replay(path)
            self.assertFalse(first.manual)

    def test_logged_hint_overrides_inferred_shortcut(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "example.log"
            path.write_text("""layout changed: manual #1 from=ko to=en
context: earlierWords=0 manual=false
word: mode=en keys=abc afterEnglish=false
decision: action=keep reason=sample
""")
            first, = replay(path)
            self.assertFalse(first.manual)

    def test_korean_context_uses_explicit_hint_when_available(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "example.log"
            path.write_text("""context: earlierWords=2
word: mode=ko keys=abc afterEnglish=false
decision: action=keep reason=sample
context: earlierWords=1
word: mode=ko keys=abc afterEnglish=false afterKorean=false
decision: action=keep reason=sample
""")
            older, explicit = replay(path)
            self.assertTrue(older.after_korean)
            self.assertFalse(explicit.after_korean)
