import Foundation

package struct Edit {
    package let original: String
    package var eraseCount: Int { original.count }
    package let text: String
    package let toKorean: Bool
    package let end: String
    package let undoing: Switch?
}

package final class TypingContext {
    package var policy = DetectionPolicy.rules
    package var skipUntilBoundary = false
    package var manualLayout: Bool? // true for Korean, consumed at the next word boundary
    /// The word being typed.
    package var word = Word()
    /// The words before it on this line, each followed by one end key. Backspace over that key picks the word back up.
    package var earlier: [Word] = []
    var startsWithDo = false
    package var lastReset = "startup"
    package var rejected = Rejections()

    /// The last switch, so a backspace right after it can undo it.
    package var lastSwitch: Switch?
    package var vocab: Vocab
    package var pendingWords: [String] = []
    package var spellingCache: [String: [String]] = [:]
    let isWord: (String, String) -> Bool
    let suggestions: (String) -> [String]
    private let logger: ((String) -> Void)?
    package var saveVocabulary: ((Vocab) -> Void)?
    package var onEdit: ((Edit) -> Void)?
    package var onReset: (() -> Void)?

    package init(vocab: Vocab = Vocab(), isWord: @escaping (String, String) -> Bool,
                 suggestions: @escaping (String) -> [String], logger: ((String) -> Void)? = nil) {
        self.vocab = vocab
        self.isWord = isWord
        self.suggestions = suggestions
        self.logger = logger
    }

    func log(_ message: @autoclosure () -> String) {
        logger?(message())
    }

    package func reset(_ why: String) {
        if !word.isEmpty || !earlier.isEmpty { log("reset by \(why): dropped \(word.keys) earlierWords=\(earlier.count)") }
        word = Word()
        earlier = []
        lastSwitch = nil
        manualLayout = nil
        skipUntilBoundary = false
        onReset?()
        startsWithDo = false
        lastReset = why
    }

    package func onWordEnd(_ end: String) {
        var w = word
        // The separator commits the last IME syllable, even on a kept or rejected word.
        if !w.english && !w.typing.isEmpty {
            w.done.append(w.typing)
            w.typing = ""
        }
        let manual = manualLayout == !w.english
        if !w.isEmpty { manualLayout = nil }
        word = Word()
        // Judge the word by what is on screen, not the current mode: backspace may have picked
        // up an English word while in Korean mode (using 소 → backspace back into using).
        let keys = w.keys, koreanMode = !w.english
        // 애 is valid Korean. Only reconsider it when the next word confirms "do we".
        let includesDo = startsWithDo && koreanMode && keys == "we"
        startsWithDo = false
        if rejected.contains(includesDo ? "do " + keys : keys, korean: koreanMode) {
            earlier.append(w)
            return log("word end: recently undone")
        }
        if w.keep {
            earlier.append(w)
            if !koreanMode { notePending(keys) }
            return log("word end: kept \(keys), it was just undone")
        }
        let previous = earlier.last(where: { !$0.isEmpty })
        let afterEnglish = previous?.english == true
        if !w.isEmpty, logger != nil {
            let hint = policy == .rules ? "" : " manual=\(manual)"
            log("context: earlierWords=\(earlier.count) afterEnglish=\(afterEnglish) lastReset=\(lastReset)\(hint)")
        }
        guard let text = replacement(keys: keys, koreanMode: koreanMode, afterEnglish: afterEnglish,
                                     afterKorean: previous?.english == false, manual: manual) else {
            startsWithDo = earlier.isEmpty && koreanMode && keys == "do" && end == " "
            earlier.append(w)
            if !koreanMode { notePending(keys) }
            return log("  -> no change")
        }
        let typed = includesDo ? "애 " + w.shown : w.shown
        let textToType = includesDo ? "do " + text : text
        if includesDo { earlier[0] = Word(typing: "do", english: true) }
        log("\(typed) → \(textToType)")
        lastSwitch = (keys, typed, textToType, koreanMode, includesDo)
        // The switched word as it will be on screen: English is plain text, typed Hangul is committed.
        earlier.append(koreanMode ? Word(typing: keys, english: true) : Word(done: [keys]))
        onEdit?(Edit(original: typed + end, text: textToType, toKorean: !koreanMode, end: end, undoing: nil))
    }

    /// Backspace right after a switch: the backspace removes the end key, we put the typed word back.
    func undo(_ s: Switch) {
        log("undo: \(s.replaced) → \(s.typed)")
        earlier.removeLast() // the switched word, which the undo replaces
        if s.includesDo { earlier[0] = Word(done: ["do"]) }
        // Restored Hangul is typed as text, so the IME treats it as committed.
        word = s.wasKorean ? Word(done: [s.keys], keep: true) : Word(typing: s.keys, english: true, keep: true)
        onEdit?(Edit(original: s.replaced, text: s.typed, toKorean: s.wasKorean, end: "", undoing: s))
    }

    package func onEnter() {
        // The word typed right before Enter never hit a word end. Count it if it stays English.
        if word.english, !rejected.contains(word.keys, korean: false),
           replacement(keys: word.keys, koreanMode: false) == nil {
            notePending(word.keys)
        }
        countPendingWords()
        reset("enter")
    }

    package func onBackspace(_ pending: Switch?) {
        guard word.isEmpty else { return word.backspace() }
        startsWithDo = false
        // Backspace over the end key, into the word before.
        dropPendingWords("backspace into earlier text")
        if let pending { return undo(pending) }
        // Past the words we saw: what's left is text from before. Start fresh, the next word is judged on its own.
        guard let w = earlier.popLast() else { return log("backspace: into text from before, starting fresh") }
        word = w
    }
}
