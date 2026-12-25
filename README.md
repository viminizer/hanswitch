# Hanswitch

Hanswitch switches between ABC and 2-Set Korean on macOS. Type `dkssud` and press Space to get `안녕`. Press Backspace immediately after a switch to undo it.

## Build and test

Use Swift 5.9 or later on macOS 13 or later. Enable both input sources.

```sh
swift build
swift test
swift run hanswitch --test
swift run hanswitch
```

The terminal needs Accessibility and Input Monitoring permissions. Run one instance at a time. Press Control+C to stop. The script `./run.sh` builds and checks the release binary before replacing the running instance.

## When correction is available

Only ABC and 2-Set Korean are supported. Switching layouts in the middle of a word pauses detection until the next separator. Backspace into a word written in another layout also pauses detection. Tab and Escape discard pending vocabulary.

Before editing or undoing a switch, Hanswitch checks the original field, caret position and exact text to replace using macOS Accessibility. It skips the edit if any check fails. The text check and key delivery are separate macOS operations, so an app moving its own caret during delivery can still interrupt an edit.

### Kitty

Kitty can report an empty terminal view with a fixed caret and no readable text range. Only in that view, Hanswitch uses the tracked keystrokes for correction and immediate undo. It checks that the same kitty process, window and field still have focus and that the layout is supported. It cannot detect a program rewriting the line or moving the cursor independently. It does not read terminal output or require remote control.

When a Korean word starts during a correction in kitty, Hanswitch can compose the queued letters directly and send the completed word with its separator. This can briefly delay the next word on screen. If typing pauses for 180 ms or the edit reaches 650 ms without a separator, Hanswitch falls back to ordinary key replay. It also uses ordinary replay for edits, shortcuts and incomplete Hangul.

## Privacy

The app monitors keyboard input across applications. Learned vocabulary stays in `~/Library/Application Support/hanswitch/vocab.json`. Recent undos remain in memory for ten minutes.

Debug output includes typed words. `swift run hanswitch --debug` prints them to the terminal. `./run.sh --debug` also overwrites `debug.log`. Keep these files private.

## Code

- `Sources/HanswitchCore` handles composition, detection, word tracking and learning. Tests can supply dictionary results and inspect proposed edits without sending keystrokes.
- `Sources/Hanswitch` connects the core to the spell checker, input sources, keyboard events and storage.
- `Tests` covers core behavior and the macOS integration. The executable and XCTest share regression checks.

## Detection modes

The default detector combines the existing rules with a small offline model. The model compares English and Korean keyboard patterns. It can leave an uncertain word alone, especially on the first word after a confirmed Control+Space or Control+Option+Space switch. Other source changes are logged as external. It can also restore a known English typo typed in Korean mode without changing the spelling. It skips that recovery after a Korean word or a manual switch to Korean.

- `--rules-only` runs the original rules.
- `--shadow` compares both decisions while the original rules control edits. With `--debug`, disagreements appear as `model:` entries.
- `--assisted` explicitly selects the default.

Use the same flags with `./run.sh` or `swift run hanswitch`. See [Training](Training/README.md) for reproduction and evaluation. Model training uses public data. The app runs offline without Python.

On a held-out sample of 5,000 English and 5,000 Korean tokens, each tried in both layouts, the rules made 14 unwanted switches and missed 441. Model assistance made 5 unwanted switches and missed 441. These are isolated word decisions on one Mac. Actual typing includes interruptions, personal vocabulary, edits and ambiguous words.

## Local releases

Enable the repository hooks once with `git config --local core.hooksPath .githooks`. Run `bash Scripts/test-releases.sh` to test them in a temporary repository.

Increment the patch in `Sources/Hanswitch/main.swift` on every commit, including documentation changes. After patch 99, increment the minor and reset the patch to zero. A major release needs explicit approval.

Merge with `git merge --ff-only` on main. The post-merge hook tags each new minor or major release locally. Its annotation lists commit subjects since the previous tag. Run `python3 Scripts/releases.py release` to retry an interrupted tagging step. Read the latest notes with `git tag -l --format='%(contents)' "$(git describe --tags --abbrev=0)"`.
