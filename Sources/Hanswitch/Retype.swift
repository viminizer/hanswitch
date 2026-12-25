import AppKit
import Carbon
import HanswitchCore

// MARK: - Typing

let marker: Int64 = 0x48414E // tags our own events so the tap ignores them
let source = CGEventSource(stateID: .hidSystemState)

func post(to pid: pid_t, key: CGKeyCode = 0, text: String? = nil) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)!
        if let text { e.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16)) }
        e.setIntegerValueField(.eventSourceUserData, value: marker)
        e.postToPid(pid)
    }
}

var active: Retype?
// A canceled press must not send a stray release to another field.
var canceledKeys: Set<Int64> = []
var wordAnchor: TextAnchor?
var previousAnchor: TextAnchor?
var undoAnchor: TextAnchor?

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
    private var pressed: Set<Int64> = []
    var posted = false
    private var confirmation = LayoutCheck()
    private var followUp: TextAnchor?
    private let started = ProcessInfo.processInfo.systemUptime
    private var lastPress = ProcessInfo.processInfo.systemUptime

    init(_ focus: Focus, followUp: TextAnchor? = nil) {
        self.focus = focus
        self.followUp = followUp
    }

    func hold(_ event: CGEvent) -> Bool {
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        if event.type == .keyUp {
            // A release for a key held before this edit belongs to the app.
            guard pressed.remove(key) != nil else { return false }
        } else if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            pressed.insert(key)
        }
        if event.type == .keyDown { lastPress = ProcessInfo.processInfo.systemUptime }
        held.append(event.copy() ?? event)
        return true
    }

    func drain(to destination: Focus?, beforeClick: Bool = false, send: (CGEvent) -> Void) {
        if destination == focus {
            held.forEach(send)
            if beforeClick {
                // Finish open presses before the click redirects subsequent releases.
                for key in pressed {
                    if let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false) {
                        send(up)
                    }
                }
            }
        }
        if destination != focus || beforeClick { canceledKeys.formUnion(pressed) }
        held.removeAll()
        pressed.removeAll()
    }

    func cancelForLayoutChange() {
        guard active === self else { return }
        active = nil
        drain(to: Focus.current()) { $0.post(tap: .cghidEventTap) }
    }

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
                    if !selectSource(originalSource) || currentSourceID() != originalSource {
                        log("layout restore failed, releasing held keys in current layout")
                    }
                }
            }
        }
        // On success, after() just checked focus, then confirm() checked the layout.
        // Avoid another blocking accessibility call between that check and replay.
        let destination = failed && !held.isEmpty ? Focus.current() : focus
        drain(to: destination) { $0.post(tap: .cghidEventTap) }
        if destination != focus { cancelForFocusChange() }
    }

    func after(_ seconds: Double, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            guard active === self else { return }
            guard Focus.current() == self.focus else { return cancelForFocusChange() }
            action()
        }
    }

    // If a letter is still down at the separator, its release may be behind
    // the separator or still on the way. Consume it with the original press.
    func consumeEvents(_ count: Int) {
        var open: Set<Int64> = []
        for event in held.prefix(count) {
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if event.type == .keyDown { open.insert(code) } else { open.remove(code) }
        }
        held.removeFirst(count)
        held.removeAll { event in
            event.type == .keyUp && open.remove(event.getIntegerValueField(.keyboardEventKeycode)) != nil
        }
        pressed.subtract(open)
        canceledKeys.formUnion(open)
    }

    func replayPlan(expired: Bool) -> KittyReplay {
        guard followUp != nil else { return .passThrough }
        return KittyReplay.plan(held, expired: expired)
    }

    @discardableResult
    func commitFollowUp(_ plan: KittyReplay, at current: TextAnchor?, send: (String) -> Void) -> Bool {
        guard let anchor = followUp, current == anchor,
              case let .word(keys, text, count) = plan,
              plan == replayPlan(expired: false) else { return false }
        consumeEvents(count)
        context.lastSwitch = nil
        undoAnchor = nil
        previousAnchor = wordAnchor
        wordAnchor = anchor
        context.earlier.append(Word(done: [keys]))
        send(text)
        log("kitty: composed buffered Korean word")
        return true
    }

    func resumeTyping(_ target: String) {
        guard followUp != nil, !held.isEmpty else { return confirm(target) }
        let now = ProcessInfo.processInfo.systemUptime
        let plan = replayPlan(expired: now - lastPress >= 0.18 || now - started >= 0.65)
        switch plan {
        case .passThrough:
            followUp = nil
            confirm(target)
        case .pending:
            after(0.015) { self.resumeTyping(target) }
        case let .word(keys, _, _):
            guard context.replacement(keys: keys, koreanMode: true, afterKorean: true) == nil else {
                followUp = nil
                return confirm(target)
            }
            use(englishID) {
                guard active === self, currentSourceID() == englishID else { return self.finish(failed: true) }
                let sent = self.commitFollowUp(plan, at: TextAnchor.current()) { text in
                    for ch in text { post(to: self.focus.pid, text: String(ch)) }
                }
                guard sent else { return cancelForFocusChange() }
                self.confirmation = LayoutCheck()
                self.after(0.03) { self.resumeTyping(target) }
            }
        }
    }

    // Only retry the layout. The text is already on screen.
    func confirm(_ target: String) {
        switch confirmation.next(matchesTarget: currentSourceID() == target) {
        case .ready:
            if followUp != nil && !held.isEmpty { return resumeTyping(target) }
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
        guard active === self, selectSource(id) else { return finish(failed: true) }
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
    active?.drain(to: nil) { _ in }
    active = nil
    context.dropPendingWords("focus changed")
    context.reset("focus changed")
}

func retype(_ request: Edit) {
    let phrase = context.lastSwitch?.includesDo == true
    let start = request.undoing != nil ? undoAnchor : (phrase ? previousAnchor : wordAnchor)
    guard let start, start.focus == Focus.current(),
          !phrase || wordAnchor?.focus == start.focus else {
        return cancelForFocusChange()
    }
    let canCompose = start.kittyPlaceholder && request.toKorean && request.undoing == nil
    let edit = Retype(start.focus, followUp: canCompose ? start : nil)
    active = edit
    undoAnchor = request.undoing == nil ? start : nil
    let target = request.toKorean ? koreanID : englishID

    func write() {
        guard active === edit, currentSourceID() == englishID, start.verified(request.original) else {
            return edit.finish(failed: true)
        }
        for _ in 0..<request.eraseCount { post(to: start.focus.pid, key: CGKeyCode(kVK_Delete)) }
        for ch in request.text + request.end { post(to: start.focus.pid, text: String(ch)) }
        edit.posted = true
        if let undoing = request.undoing { context.rejected.remember(undoing) }
        edit.after(0.03) { edit.resumeTyping(target) }
    }

    edit.after(1) { edit.finish(failed: true) }
    // Let the word ending commit the IME composition. Check the destination
    // before erasing anything, then send synthetic Unicode through ABC.
    edit.after(0.03) {
        observeSource()
        guard active === edit, currentSourceID() == edit.originalSource, start.verified(request.original) else {
            return edit.finish(failed: true)
        }
        edit.use(target) { edit.use(englishID, then: write) }
    }
}
