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

## Training

Each language needs more than 12,000 nonempty tokens. Both partitions must contain at least two distinct tokens. Training stops before writing weights if a partition or the combined n-gram table is unusable.

```sh
python3 Training/train.py
swift test
swift build -c release
python3 Training/evaluate.py --policy rules-only --split dev
python3 Training/evaluate.py --policy assisted --split dev
```

The trainer reads only the two public train splits. It reserves 12,000 words per language to fit logistic regression. The remaining tokens supply smoothed log frequency ratios for character pairs and triples. The classifier uses both means, word length and a bias. The seed is 42. The training code uses only the standard library.

The generated `Models/Weights.swift` is linked into HanswitchCore and compiled into the executable. Retrain before rebuilding. The result contains aggregate ratios and coefficients. Runtime inference uses Swift and needs no network, Python installation or model downloads.

The Korean score describes the key sequence, not the user's intent. The existing detector supplies dictionary checks, spelling, joined words and context. The model can veto a weak switch. When the keys form incomplete Korean and a known English typo, it can restore the typed English keys. It skips this recovery after a Korean word or a manual switch to Korean. Replay infers Korean context in older logs from the previous word count, which may include empty separators. It never corrects their spelling. Learned words and recent undos take priority.

The development policy protects an unrecognized Korean candidate below 0.2, or 0.35 in English context. It protects well-formed Korean above 0.95. For the first word after a confirmed manual switch, it requires a Korean score of at least 0.9 to override English, or at most 0.2 to override Korean for a well-formed word. These are decision thresholds, not calibrated accuracy figures.

Use `--policy shadow` to run both detectors while retaining the rule decision. Only the assisted policy can use the model's recommendation to change a word.

## Local comparison

With the same release build, run both policies on the same sample.

```sh
python3 Training/evaluate.py --split test --size 5000 --policy rules-only
python3 Training/evaluate.py --split test --size 5000 --policy assisted
```

| Starting layout | Policy | Unwanted switches out of 5,000 | Missed switches out of 5,000 |
|---|---|---:|---:|
| ABC | Rules | 9 | 120 |
| ABC | Assisted | 4 | 120 |
| 2-Set Korean | Rules | 5 | 321 |
| 2-Set Korean | Assisted | 1 | 321 |

The 95th percentile decision time for the combined sample was 5.02 ms with rules and 4.91 ms with assistance. Run-to-run timing and macOS spelling results vary. The sample contains repeated words and does not cover the cost of retyping. Test manual switches, immediate undo and edited words separately with `swift test`.
