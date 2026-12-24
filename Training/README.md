# Detector evaluation

Use Python 3.9 or later and a release build from the repository root.

```sh
swift build -c release
python3 -m unittest discover -s Training
python3 Training/evaluate.py --log debug.log --review
```

The evaluator reads word decisions locally and sends them through stdin to a separate process. It uses the current macOS dictionary with an empty personal vocabulary. It never enables the keyboard monitor. Review output contains line numbers and decisions only.

Compare historical decisions for agreement. A difference can come from vocabulary, dictionary or code changes. Inspect context locally to judge intent. The replay skips Enter-only checks. It cannot measure UI timing, recover missing events or reproduce every previous session state.

## Public comparison

```sh
python3 Training/prepare.py
python3 Training/evaluate.py --split dev
python3 Training/evaluate.py --split test
```

Preparation downloads pinned [English EWT](https://github.com/UniversalDependencies/UD_English-EWT/tree/491be069d36e378f67c29f183699eea88308ea42) and [Korean GSD](https://github.com/UniversalDependencies/UD_Korean-GSD/tree/e2f8773ea4c778157621e977155c8cf9c2298fc5) treebanks from Universal Dependencies. See each source for contributors, licenses and terms covering the underlying text. Only isolated words are extracted. Korean syllables are converted to 2-Set keys. Keep extracted corpora out of Git.

The default sample is 1,000 tokens per language with seed 42, tested in both layouts. An unwanted switch is a keep case predicted as switch. A missed switch is a switch case predicted as keep. Latency covers the decision only. Use the development split to tune and reserve the test split for final comparison.
