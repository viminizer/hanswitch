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

## Privacy

The app monitors keyboard input across applications. Learned vocabulary stays in `~/Library/Application Support/hanswitch/vocab.json`. Recent undos remain in memory for ten minutes.

Debug output includes typed words. `swift run hanswitch --debug` prints them to the terminal. `./run.sh --debug` also overwrites `debug.log`. Keep these files private.

## Code

- `Sources/HanswitchCore` handles composition, detection, word tracking and learning. Tests can supply dictionary results and inspect proposed edits without sending keystrokes.
- `Sources/Hanswitch` connects the core to the spell checker, input sources, keyboard events and storage.
- `Tests` covers core behavior and the macOS integration. The executable and XCTest share regression checks.
