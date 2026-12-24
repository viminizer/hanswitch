"""Compare word decisions on public samples or replay local logs without writing words."""
import argparse
import random
import re
import subprocess
from collections import Counter
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[1]


class Case(NamedTuple):
    mode: str
    context: bool
    manual: bool
    keys: str
    expected: str
    line: int = 0
    after_korean: bool = False


def replay(path):
    manual = False
    pending = None
    contextual = -1
    has_previous = False
    with path.open() as stream:
        for number, line in enumerate(stream, 1):
            if line.startswith("context:"):
                contextual = number + 1
                has_previous = bool(re.search(r"earlierWords=[1-9]", line))
                # New logs record the actual hint. Infer it for older sessions.
                if " manual=" in line:
                    manual = " manual=true" in line
            elif line.startswith("layout changed:"):
                manual = line.startswith("layout changed: manual")
            elif line.startswith(("reset by ", "word end:", "  -> no change", "hanswitch ")):
                manual = False
            elif line.startswith("word: "):
                values = dict(re.findall(r"(\w+)=([^ ]+)", line.strip()))
                if values.get("mode") in ("en", "ko") and values.get("keys"):
                    english = values.get("afterEnglish") == "true"
                    # Older logs counted empty separators as earlier words.
                    korean = values.get("afterKorean") == "true" if "afterKorean" in values else has_previous and not english
                    pending = Case(values["mode"], english, manual, values["keys"], "", number, korean)
                manual = False
            elif line.startswith("decision: ") and pending:
                # Enter also consults the detector for learning, but cannot edit sent text.
                if contextual == pending.line:
                    yield pending._replace(expected=line.split()[1].split("=")[1])
                pending = None



def public(split, size):
    rng = random.Random(42)
    for lang in ("en", "ko"):
        words = (ROOT / "Training/data" / f"{lang}-{split}.txt").read_text().splitlines()
        for keys in rng.sample(words, min(len(words), size)):
            for mode in ("en", "ko"):
                yield Case(mode, False, False, keys, "keep" if mode == lang else "switch")


def measure(binary, cases, historical=False, review=False, policy="rules-only"):
    cases = list(cases)
    rows = [f"{c.mode}\t{'ko' if c.after_korean else int(c.context)}\t{int(c.manual)}\t{c.keys}\n" for c in cases]
    output = subprocess.run([binary, "--evaluate", "--" + policy], input="".join(rows), text=True,
                            capture_output=True, check=True).stdout.splitlines()
    if len(output) != len(rows):
        raise ValueError("unexpected number of evaluation results")
    counts = Counter()
    times = []
    for case, result in zip(cases, output):
        if result == "skip":
            counts["skipped"] += 1
            continue
        action, ns = result.split()
        times.append(int(ns))
        counts[f"{case.mode} {case.expected} -> {action}"] += 1
        if review and action != case.expected:
            print("review line", case.line, case.expected, "->", action)
    print(policy, "Historical agreement" if historical else "Expected vs predicted", dict(sorted(counts.items())))
    if times:
        times.sort()
        print("n", len(times), "p50 us", times[len(times)//2]//1000, "p95 us", times[len(times)*95//100]//1000)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, default=ROOT / ".build/release/hanswitch")
    parser.add_argument("--policy", choices=["rules-only", "shadow", "assisted"], default="rules-only")
    parser.add_argument("--log", type=Path, action="append")
    parser.add_argument("--review", action="store_true", help="Show differing line numbers only")
    parser.add_argument("--split", choices=["dev", "test"], default="dev")
    parser.add_argument("--size", type=int, default=1000)
    args = parser.parse_args()
    if args.log:
        for path in args.log:
            print(path.name)
            measure(args.binary, replay(path), True, args.review, args.policy)
    else:
        measure(args.binary, public(args.split, args.size), policy=args.policy)
