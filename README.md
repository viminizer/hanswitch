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

Hanswitch monitors keyboard input across apps. It prints converted words to the terminal and stores learned words and counts in `~/Library/Application Support/hanswitch/vocab.json`.

The development script `run.sh` stops existing hanswitch processes and enables debug logging. It writes typed words to `debug.log` in plain text. Keep the log and vocabulary private.

Conversions simulate Backspace and typing. Changing focus during a conversion can edit the wrong field. Enter sends the last word without converting it.
