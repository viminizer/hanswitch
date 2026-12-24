import AppKit

func isWord(_ w: String, _ lang: String) -> Bool {
    NSSpellChecker.shared.checkSpelling(of: w, startingAt: 0, language: lang, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
}

func spellingSuggestions(_ lower: String) -> [String] {
    NSSpellChecker.shared.guesses(forWordRange: NSRange(location: 0, length: lower.utf16.count),
        in: lower, language: "en", inSpellDocumentWithTag: 0) ?? []
}
