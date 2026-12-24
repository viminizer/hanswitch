import Foundation

/// The word being typed, as QWERTY keys, kept the way the Korean IME shows it.
/// The IME composes only the last syllable. Text before it is committed: a digit commits what
/// came before it, and backspace deletes committed text a whole syllable at a time.
package struct Word: Equatable {
    var done: [String] = [] // committed parts, each composed on its own
    var typing = ""         // keys since the last commit
    package var english = false     // on screen as the keys themselves (English), not as Hangul
    package var keep = false        // an undo just put this word back, so don't switch it again

    package init(done: [String] = [], typing: String = "", english: Bool = false, keep: Bool = false) {
        self.done = done
        self.typing = typing
        self.english = english
        self.keep = keep
    }

    package var keys: String { done.joined() + typing }
    package var isEmpty: Bool { keys.isEmpty }
    /// What the Korean IME shows for these keys.
    package var hangul: String { (done + [typing]).map { compose($0).text }.joined() }
    /// What is on screen.
    package var shown: String { english ? keys : hangul }

    package mutating func type(_ key: Character) {
        typing.append(key)
        if key.isNumber { done.append(typing); typing = "" }
    }

    /// One backspace. The word must not be empty.
    package mutating func backspace() {
        if english { // plain text: one key per character
            if typing.isEmpty { done[done.count - 1].removeLast() } else { typing.removeLast() }
        } else if !typing.isEmpty {
            // One jamo goes from the syllable being typed; the syllables before it are now committed.
            let n = compose(typing).sizes.last!
            let head = String(typing.dropLast(n))
            if !head.isEmpty { done.append(head) }
            typing = String(typing.suffix(n).dropLast())
        } else {
            done[done.count - 1].removeLast(compose(done[done.count - 1]).sizes.last!)
        }
        done.removeAll(where: \.isEmpty)
        if isEmpty { keep = false }
    }
}
