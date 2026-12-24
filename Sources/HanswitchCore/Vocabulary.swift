import Foundation

package struct Vocab: Codable {
    package var learned: Set<String>
    package var counts: [String: Int]

    package init(learned: Set<String> = [], counts: [String: Int] = [:]) {
        self.learned = learned
        self.counts = counts
    }
}

package let learnAfter = 5
// Confirmed English typos. Spell checker suggestions vary between macOS versions.
let englishTypos: Set<String> = ["waht", "teh", "cna", "thsid"]

package func removeKnownTypos(from vocabulary: inout Vocab) -> Bool {
    let before = vocabulary.learned.count + vocabulary.counts.count
    vocabulary.learned.subtract(englishTypos)
    for typo in englishTypos { vocabulary.counts[typo] = nil }
    return before != vocabulary.learned.count + vocabulary.counts.count
}


extension TypingContext {
    /// Notes a word that stayed English, if the dictionary doesn't know it.
    package func notePending(_ keys: String) {
        guard !keys.contains("'") else { return } // Apostrophes already prevent Hangul conversion.
        let lower = keys.lowercased()
        // Vim, tmux and TUI keys, alone or glued to the word typed after them, aren't words:
        // only vim keys (jkj, wq), a doubled first key (ss, ssnotes, qqclear), 3 of a vim motion key in a row
        // (lllcheck), two of j or k (vjj, gljkjkqthere), or q not followed by u (qclear, glqclear).
        let commandKeys = lower.wholeMatch(of: #/[hjklgqwd]+/#) != nil || lower.contains(#/^(.)\1|([hlw])\2\2|[jk][jk]|q[^u]./#)
        guard keys.count >= 2, keys.contains(where: \.isLetter), !commandKeys, !isEnglish(keys),
              !englishTypos.contains(lower), !isEnglishTransposition(lower) else { return }
        pendingWords.append(lower)
    }

    /// Enter: the text went out as typed, so count its unknown words.
    package func countPendingWords() {
        guard !pendingWords.isEmpty else { return }
        for w in pendingWords where !vocab.learned.contains(w) {
            vocab.counts[w, default: 0] += 1
            log("vocab: \(w) \(vocab.counts[w]!)/\(learnAfter)")
            if vocab.counts[w]! >= learnAfter { vocab.learned.insert(w); vocab.counts[w] = nil; log("vocab: learned \(w)") }
        }
        pendingWords = []
        saveVocabulary?(vocab)
    }

    /// You went back to edit (arrows, click, backspace into an earlier word, shortcuts), so any
    /// pending word may be a typo he's fixing. Drop them all.
    package func dropPendingWords(_ why: String) {
        if !pendingWords.isEmpty { log("vocab: dropped \(pendingWords) (\(why))") }
        pendingWords = []
    }
}
