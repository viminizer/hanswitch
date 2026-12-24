import Carbon
import Foundation

let debug = CommandLine.arguments.contains("--debug")
func log(_ s: @autoclosure () -> String) { if debug { print(s()) } }

// macOS reports the selected source, but doesn't say who selected it.
struct SourceTrace {
    var source: String
    var automatic: (id: String, until: TimeInterval)?
    var attempt: Int?
    var sequence = 0

    mutating func changed(to id: String, now: TimeInterval) -> String? {
        guard id != source else { return nil }
        let origin: String
        if let automatic, automatic.id == id, now <= automatic.until {
            origin = "hanswitch"
        } else if let attempt {
            origin = "manual #\(attempt)"
            self.attempt = nil
        } else {
            origin = "external"
        }
        automatic = nil
        defer { source = id }
        return "layout changed: \(origin) from=\(source) to=\(id)"
    }
}

var trace = SourceTrace(source: currentSourceID())

func observeSource(_ id: String = currentSourceID()) {
    let attempt = trace.attempt
    if let message = trace.changed(to: id, now: ProcessInfo.processInfo.systemUptime) {
        if attempt != nil && trace.attempt == nil {
            context.manualLayout = id == koreanID
        }
        log(message)
    }
}

func manualSwitch(_ shortcut: String) {
    observeSource()
    if let previous = trace.attempt { log("manual switch #\(previous): superseded") }
    trace.sequence += 1
    let number = trace.sequence
    trace.attempt = number
    log("manual switch #\(number): shortcut=\(shortcut) from=\(trace.source)")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
        guard trace.attempt == number else { return }
        observeSource()
        if trace.attempt == number {
            trace.attempt = nil
            log("manual switch #\(number): no change observed within 500 ms")
        }
    }
}

func switchShortcut(_ code: Int64, _ flags: CGEventFlags) -> String? {
    guard code == Int64(kVK_Space) else { return nil }
    switch flags.intersection([.maskControl, .maskAlternate, .maskCommand, .maskShift]) {
    case .maskControl: return "ctrl+space"
    case [.maskControl, .maskAlternate]: return "ctrl+option+space"
    default: return nil
    }
}
