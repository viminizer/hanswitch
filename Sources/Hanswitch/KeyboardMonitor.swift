import AppKit
import Carbon
import HanswitchCore

private var tap: CFMachPort?
var context = TypingContext(isWord: isWord, suggestions: spellingSuggestions, logger: debug ? { print($0) } : nil)

let letterForKeyCode: [Int64: Character] = [
    0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v", 11: "b",
    12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t", 31: "o", 32: "u", 34: "i", 35: "p",
    37: "l", 38: "j", 40: "k", 45: "n", 46: "m",
]

/// The character a word-ending key types, or nil if the key doesn't end a word.
func wordEnd(_ code: Int64, shift: Bool) -> String? {
    switch (Int(code), shift) {
    case (kVK_Space, _): return " "
    case (kVK_ANSI_Period, false): return "."
    case (kVK_ANSI_Comma, false): return ","
    case (kVK_ANSI_Slash, true): return "?"
    case (kVK_ANSI_1, true): return "!"
    default: return nil
    }
}

let digitForKeyCode: [Int64: Character] = [29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9"]
/// Arrows, Home, End, Page Up/Down, forward delete: the cursor moves back into earlier text.
let editKeys: Set<Int> = [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete]

func handle(_ type: CGEventType, _ event: CGEvent) {
    guard type == .keyDown else { cancelForFocusChange(); return } // cursor may have moved
    if event.getIntegerValueField(.eventSourceUserData) == marker { return }
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    let pending = context.lastSwitch
    context.lastSwitch = nil // any key other than an immediate backspace keeps the switch
    let flags = event.flags
    if let shortcut = switchShortcut(code, flags),
       event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
        manualSwitch(shortcut)
    }
    if code == Int64(kVK_Return) || code == Int64(kVK_ANSI_KeypadEnter) { return context.onEnter() } // also Cmd/Shift+Enter
    if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
        context.dropPendingWords("shortcut") // Cmd+Z, Option+Backspace... may be fixing a typo
        if code == Int64(kVK_Delete) { log("word delete: \(flags.contains(.maskControl) ? "ctrl" : flags.contains(.maskAlternate) ? "option" : "cmd")+backspace") }
        // tmux prefix: the keys after it are tmux commands (Ctrl+F s s), which only work in English.
        // We stay in English after; typing Korean switches back on its own.
        if code == Int64(kVK_ANSI_F) && flags.contains(.maskControl) && isKoreanMode() { selectSource(englishID); log("tmux prefix: switched to English") }
        return context.reset("shortcut")
    }
    if editKeys.contains(Int(code)) { context.dropPendingWords("cursor moved"); return context.reset("key code \(code)") }
    let shift = flags.contains(.maskShift)
    if let end = wordEnd(code, shift: shift) { return context.onWordEnd(end) }
    if code == Int64(kVK_Delete) { return context.onBackspace(pending) }
    // Keep the suffix attached so it cannot switch languages on its own.
    if code == Int64(kVK_ANSI_Quote), !shift, context.word.english, context.word.keys.last?.isLetter == true {
        context.word.type("'")
        return
    }
    if context.word.isEmpty {
        // A shortcut can change the layout before its notification reaches us.
        let id = currentSourceID()
        observeSource(id)
        context.word.english = !isKoreanMode(id)
    }
    if !shift, let digit = digitForKeyCode[code] { context.word.type(digit); return } // local247, 3시
    // "/" at the start of a line is a slash command (/clear), which is English. Switch now: Enter sends it before a word end.
    if code == Int64(kVK_ANSI_Slash) && !shift && context.word.isEmpty && context.earlier.isEmpty && isKoreanMode() { selectSource(englishID); log("slash command: switched to English") }
    guard let letter = letterForKeyCode[code] else { return context.reset("key code \(code)") } // Esc, Tab, symbols...
    context.word.type(shift ? Character(letter.uppercased()) : letter)
}


func startMonitoring() {
    DistributedNotificationCenter.default().addObserver(
        forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
        object: nil, queue: .main
    ) { _ in observeSource() }
    log("layout at startup: \(trace.source)")

    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
        object: nil, queue: .main) { _ in cancelForFocusChange() }

    let mask = [CGEventType.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                            eventsOfInterest: CGEventMask(mask), callback: { _, type, event, _ in
        if type == .keyDown, let edit = active, event.getIntegerValueField(.eventSourceUserData) != marker, let copy = event.copy() {
            edit.held.append(copy)
            return nil
        }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            cancelForFocusChange()
            log("tap was disabled, re-enabling")
            CGEvent.tapEnable(tap: tap!, enable: true)
        } else { handle(type, event) }
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)

    guard let tap = tap else {
        print("Can't watch keys. Allow this terminal app in System Settings > Privacy & Security > Accessibility and Input Monitoring, then run again.")
        exit(1)
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
}
