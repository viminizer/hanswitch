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
let editKeys: Set<Int> = [kVK_Tab, kVK_Escape, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete]

func handle(_ type: CGEventType, _ event: CGEvent, id: String = trace.source) {
    guard type == .keyDown else { cancelForFocusChange(); return } // cursor may have moved
    if event.getIntegerValueField(.eventSourceUserData) == marker { return }
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    let flags = event.flags
    if let shortcut = switchShortcut(code, flags),
       event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
        let interrupted = !context.word.isEmpty || context.skipUntilBoundary
        context.dropPendingWords("shortcut")
        context.reset("shortcut")
        context.skipUntilBoundary = interrupted
        return manualSwitch(shortcut, id: id)
    }
    observeSource(id)
    guard id == englishID || id == koreanID else {
        context.dropPendingWords("unsupported layout")
        context.reset("unsupported layout")
        context.skipUntilBoundary = wordEnd(code, shift: flags.contains(.maskShift)) == nil
            && !editKeys.contains(Int(code)) && code != Int64(kVK_Return) && code != Int64(kVK_ANSI_KeypadEnter)
        return
    }
    let pending = context.lastSwitch
    context.lastSwitch = nil // any key other than an immediate backspace keeps the switch
    if code == Int64(kVK_Return) || code == Int64(kVK_ANSI_KeypadEnter) { return context.onEnter() } // also Cmd/Shift+Enter
    if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
        context.dropPendingWords("shortcut") // Cmd+Z, Option+Backspace... may be fixing a typo
        if code == Int64(kVK_Delete) { log("word delete: \(flags.contains(.maskControl) ? "ctrl" : flags.contains(.maskAlternate) ? "option" : "cmd")+backspace") }
        // tmux prefix: the keys after it are tmux commands (Ctrl+F s s), which only work in English.
        // We stay in English after; typing Korean switches back on its own.
        if code == Int64(kVK_ANSI_F) && flags.contains(.maskControl) && id == koreanID { selectSource(englishID); log("tmux prefix: switched to English") }
        return context.reset("shortcut")
    }
    if editKeys.contains(Int(code)) { context.dropPendingWords("cursor moved"); return context.reset("key code \(code)") }
    let shift = flags.contains(.maskShift)
    if context.skipUntilBoundary {
        if wordEnd(code, shift: shift) != nil { context.skipUntilBoundary = false }
        return
    }
    if let end = wordEnd(code, shift: shift) { return context.onWordEnd(end) }
    if code == Int64(kVK_Delete) { return context.onBackspace(pending) }
    // Keep the suffix attached so it cannot switch languages on its own.
    if code == Int64(kVK_ANSI_Quote), !shift, context.word.english, context.word.keys.last?.isLetter == true {
        context.word.type("'")
        return
    }
    if context.word.isEmpty { context.word.english = id == englishID }
    if !shift, let digit = digitForKeyCode[code] { context.word.type(digit); return } // local247, 3시
    // "/" at the start of a line is a slash command (/clear), which is English. Switch now: Enter sends it before a word end.
    if code == Int64(kVK_ANSI_Slash) && !shift && context.word.isEmpty && context.earlier.isEmpty && id == koreanID { selectSource(englishID); log("slash command: switched to English") }
    guard let letter = letterForKeyCode[code] else { return context.reset("key code \(code)") } // Esc, Tab, symbols...
    context.word.type(shift ? Character(letter.uppercased()) : letter)
}


func trackKey(_ event: CGEvent, id: String) {
    let starting = context.word.isEmpty
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    let deleting = code == Int64(kVK_Delete)
    // A terminal program can bind modified separators and Backspace to other actions.
    if wordAnchor?.kittyPlaceholder == true && event.flags.contains(.maskShift)
        && (deleting || code == Int64(kVK_Space)) {
        return skipKittyWord()
    }
    let undoing = deleting && context.lastSwitch != nil
    let restoredAnchor = undoAnchor
    handle(.keyDown, event, id: id)
    // An undo restores the word before the asynchronous layout change finishes.
    if undoing && context.word.keep {
        wordAnchor = restoredAnchor
        return
    }
    // The tap has not yet forwarded the first key to the focused application.
    if starting && !context.word.isEmpty {
        previousAnchor = wordAnchor
        wordAnchor = deleting ? nil : TextAnchor.current()
    }
    if !context.word.isEmpty && wordAnchor?.kittyPlaceholder == true && event.flags.contains(.maskAlphaShift) {
        return skipKittyWord()
    }
    // Backspace can reopen a word written in the other layout. Never extend it
    // with keys from the current layout or convert a suffix of the mixed word.
    if !context.word.isEmpty && context.word.english != (id == englishID) {
        context.dropPendingWords("layout mismatch")
        context.reset("layout mismatch")
        context.skipUntilBoundary = true
    }
}

private func skipKittyWord() {
    context.dropPendingWords("modified terminal input")
    context.reset("modified terminal input")
    context.skipUntilBoundary = true
}

func interceptKey(_ event: CGEvent) -> Bool {
    let key = event.getIntegerValueField(.keyboardEventKeycode)
    if canceledKeys.contains(key) {
        if event.type == .keyUp {
            canceledKeys.remove(key)
            return true
        }
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return true }
        canceledKeys.remove(key)
    }
    return active?.hold(event) == true
}

func startMonitoring() {
    DistributedNotificationCenter.default().addObserver(
        forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
        object: nil, queue: .main
    ) { _ in observeSource() }
    log("layout at startup: \(trace.source)")

    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
        object: nil, queue: .main) { _ in cancelForFocusChange() }

    let mask = [CGEventType.keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                            eventsOfInterest: CGEventMask(mask), callback: { proxy, type, event, _ in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            cancelForFocusChange()
            log("tap was disabled, re-enabling")
            CGEvent.tapEnable(tap: tap!, enable: true)
        } else if type == .keyDown || type == .keyUp {
            if event.getIntegerValueField(.eventSourceUserData) != marker {
                if interceptKey(event) { return nil }
                if type == .keyDown { trackKey(event, id: currentSourceID()) }
            }
        } else {
            // These events enter the stream before the click moves the caret.
            if let edit = active, !edit.held.isEmpty {
                edit.drain(to: Focus.current(), beforeClick: true) { $0.tapPostEvent(proxy) }
            }
            cancelForFocusChange()
        }
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)

    guard let tap = tap else {
        print("Can't watch keys. Allow this terminal app in System Settings > Privacy & Security > Accessibility and Input Monitoring, then run again.")
        exit(1)
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
}
