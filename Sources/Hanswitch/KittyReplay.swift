import Carbon
import HanswitchCore

/// Kitty can interpret replayed letter events as ABC even after macOS confirms
/// Korean. Compose just the overlapping word, including its delimiter.
enum KittyReplay: Equatable {
    case passThrough
    case pending
    case word(keys: String, text: String, eventCount: Int)

    static func plan(_ events: [CGEvent], expired: Bool) -> Self {
        var keys = ""
        for (index, event) in events.enumerated() where event.type == .keyDown {
            let flags = event.flags
            guard flags.intersection([.maskControl, .maskCommand, .maskAlternate, .maskAlphaShift]).isEmpty,
                  event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return .passThrough }
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            let shift = flags.contains(.maskShift)
            if let letter = letterForKeyCode[code] {
                keys.append(shift ? Character(letter.uppercased()) : letter)
                continue
            }
            guard !keys.isEmpty, let end = wordEnd(code, shift: shift),
                  !(shift && code == kVK_Space) else { return .passThrough }
            let word = compose(keys)
            guard word.valid else { return .passThrough }
            return .word(keys: keys, text: word.text + end, eventCount: index + 1)
        }
        // Even a valid syllable can still acquire a final consonant.
        return expired || keys.isEmpty ? .passThrough : .pending
    }
}
