import AppKit
import Carbon
import HanswitchCore

// MARK: - Typing

let marker: Int64 = 0x48414E // tags our own events so the tap ignores them
let source = CGEventSource(stateID: .hidSystemState)

func post(key: CGKeyCode = 0, text: String? = nil) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)!
        if let text { e.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16)) }
        e.setIntegerValueField(.eventSourceUserData, value: marker)
        e.post(tap: .cghidEventTap)
    }
}

var active: Retype?
var undoFocus: Focus?

// macOS can report the new layout briefly, then revert. Check every 20 ms
// and give each selection 80 ms to take effect before trying again.
struct LayoutCheck {
    enum Step { case select, wait, ready, failed }
    private var matches = 0
    private var attempts = 0
    private var cooldown = 0

    mutating func next(matchesTarget: Bool) -> Step {
        if cooldown > 0 { cooldown -= 1 }
        if matchesTarget {
            matches += 1
            return matches >= 3 ? .ready : .wait
        }
        matches = 0
        if cooldown > 0 { return .wait }
        guard attempts < 3 else { return .failed }
        attempts += 1
        cooldown = 4
        return .select
    }
}

/// Each callback belongs to one edit. A late callback cannot release another edit's keys.
final class Retype {
    let focus: Focus
    let originalSource = currentSourceID()
    var held: [CGEvent] = []
    var posted = false
    private var confirmation = LayoutCheck()
    init(_ focus: Focus) { self.focus = focus }

    func finish(failed: Bool = false) {
        guard active === self else { return }
        active = nil
        if failed {
            if posted {
                // Keep undo available. If the layout stays unavailable, pass through
                // the queued keys in the current layout instead of discarding them.
                print("Layout switch failed after conversion. Check the keyboard input source.")
            } else {
                context.dropPendingWords("conversion canceled")
                context.reset("conversion canceled")
                // Preflight may have changed the layout. Avoid replaying keys under the wrong one.
                if currentSourceID() != originalSource {
                    guard selectSource(originalSource), currentSourceID() == originalSource else { return }
                }
            }
        }
        // On success, after() just checked focus, then confirm() checked the layout.
        // Avoid another blocking accessibility call between that check and replay.
        if failed && !held.isEmpty && Focus.current() != focus { return cancelForFocusChange() }
        held.forEach { $0.post(tap: .cghidEventTap) }
        held.removeAll()
    }

    func after(_ seconds: Double, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            guard active === self else { return }
            guard Focus.current() == self.focus else { return cancelForFocusChange() }
            action()
        }
    }

    // Only retry the layout. The text is already on screen.
    func confirm(_ target: String) {
        switch confirmation.next(matchesTarget: currentSourceID() == target) {
        case .ready:
            finish()
            return log("source after switch: \(target)")
        case .failed:
            return finish(failed: true)
        case .select:
            selectSource(target)
        case .wait:
            break
        }
        after(0.02) { self.confirm(target) }
    }

    func use(_ id: String, then action: @escaping () -> Void) {
        if currentSourceID() == id { return action() }
        guard selectSource(id) else { return finish(failed: true) }
        func verify(_ remaining: Int) {
            if currentSourceID() == id { return action() }
            guard remaining > 0 else { return self.finish(failed: true) }
            self.after(0.005) { verify(remaining - 1) }
        }
        after(0.005) { verify(12) }
    }
}

func cancelForFocusChange() {
    // Never replay buffered keys into a different field.
    active = nil
    context.dropPendingWords("focus changed")
    context.reset("focus changed")
}

func retype(_ request: Edit) {
    guard let focus = Focus.current(), request.undoing == nil || focus == undoFocus else { return cancelForFocusChange() }
    let edit = Retype(focus)
    active = edit
    undoFocus = focus
    let target = request.toKorean ? koreanID : englishID

    func write() {
        guard Focus.current() == focus else { return cancelForFocusChange() }
        guard currentSourceID() == englishID else { return edit.finish(failed: true) }
        for _ in 0..<request.eraseCount { post(key: CGKeyCode(kVK_Delete)) }
        for ch in request.text + request.end { post(text: String(ch)) }
        edit.posted = true
        if let undoing = request.undoing { context.rejected.remember(undoing) }
        edit.after(0.03) { edit.confirm(target) }
    }

    edit.after(1) { edit.finish(failed: true) }
    // Let the word ending commit the IME composition. Check the destination
    // before erasing anything, then send synthetic Unicode through ABC.
    edit.after(0.03) {
        guard currentSourceID() == edit.originalSource else { return cancelForFocusChange() }
        edit.use(target) { edit.use(englishID, then: write) }
    }
}
