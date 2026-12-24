import Foundation

package typealias Switch = (keys: String, typed: String, replaced: String, wasKorean: Bool, includesDo: Bool)

// Undo is a temporary hint, scoped to the exact keys and original layout.
package struct Rejections {
    package init() {}

    private var entries: [(keys: String, korean: Bool, until: TimeInterval)] = []

    package mutating func remember(_ change: Switch, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if entries.count >= 32 { entries.removeFirst() }
        entries.append((change.includesDo ? "do " + change.keys : change.keys, change.wasKorean, now + 600))
    }

    package mutating func contains(_ keys: String, korean: Bool, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        entries.removeAll { $0.until <= now }
        return entries.contains { $0.keys == keys && $0.korean == korean }
    }
}
