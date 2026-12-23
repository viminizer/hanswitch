# hanswitch

A macOS utility that switches between English (ABC) and Korean (2-Set) when you type a word in the wrong layout.

Type `dkssud` and press Space to get `안녕`. Press Backspace immediately after a conversion to undo it.

## Build and run

Enable both input sources in macOS and install the Xcode Command Line Tools. From the project directory, run

```sh
swiftc -O main.swift -o hanswitch
./hanswitch --test
./hanswitch
```

The terminal may need Accessibility and Input Monitoring permissions. Press Ctrl+C to stop.

## Privacy and limitations

Hanswitch monitors keyboard input across apps. It stores learned words and counts in `~/Library/Application Support/hanswitch/vocab.json`. After you undo a conversion, it remembers that choice for 10 minutes in memory.

The development script `./run.sh` rebuilds and tests the app, stops existing hanswitch processes, and starts a new one. Debug logging is off by default. Running `./run.sh --debug` prints typed words and saves them in plain text to `debug.log`. Keep the log and vocabulary private.

Hanswitch checks focus before simulating Backspace and typing. It skips conversions when it cannot identify the focused field. Enter sends the last word without converting it.
