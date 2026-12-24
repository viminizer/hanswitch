import Foundation

extension TypingContext {
    /// The dictionary requires capitals for names such as December.
    func dictionaryEnglish(_ w: String) -> Bool {
        isWord(w, "en") || (w.count >= 3 && englishGuesses(w).contains(w.capitalized) && isWord(w.capitalized, "en"))
    }

    /// Ordinal suffixes belong to the number, rather than a separate word "th".
    func isOrdinal(_ w: String) -> Bool {
        let digits = w.prefix(while: { $0.isASCII && $0.isNumber })
        guard !digits.isEmpty, let ending = Int(digits.suffix(2)) else { return false }
        let suffix = (11...13).contains(ending) ? "th" : [1: "st", 2: "nd", 3: "rd"][ending % 10] ?? "th"
        return w.dropFirst(digits.count) == suffix
    }

    /// Keep digits attached to English words, including ordinals.
    package func isEnglish(_ w: String) -> Bool {
        let lower = w.lowercased()
        return vocab.learned.contains(lower) || isOrdinal(lower)
            || lower.split(whereSeparator: \.isNumber).allSatisfy { dictionaryEnglish(String($0)) }
    }

    /// Missing spaces, including short function words (and + it) and longer phrases
    /// (the + blue + bird). Don't accept arbitrary short abbreviations: rm + sep is 근데.
    func isTwoEnglishWords(_ w: String) -> Bool {
        let chars = Array(w.lowercased())
        guard chars.count >= 4, chars.count <= 60, chars.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
        let shortWords: Set<String> = ["am", "an", "as", "at", "be", "by", "do", "go", "he", "if", "in", "is", "it", "me", "my", "no", "of", "on", "or", "so", "to", "up", "us", "we"]
        var parts = Array(repeating: 0, count: chars.count + 1)
        parts[0] = 1
        for end in 2...chars.count {
            for start in 0...(end - 2) where parts[start] > 0 {
                let part = String(chars[start..<end])
                if shortWords.contains(part) || (part.count >= 3 && (vocab.learned.contains(part) || isWord(part, "en"))) {
                    parts[end] = max(parts[end], parts[start] + 1)
                }
            }
        }
        return parts[chars.count] >= 3 // initial marker plus at least two words
    }

    func oneEditApart(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        if x.count == y.count {
            let different = x.indices.filter { x[$0] != y[$0] }
            if different.count == 1 { return true }
            return different.count == 2 && different[1] == different[0] + 1
                && x[different[0]] == y[different[1]] && x[different[1]] == y[different[0]]
        }
        guard abs(x.count - y.count) == 1 else { return false }
        let longer = x.count > y.count ? x : y, shorter = x.count > y.count ? y : x
        var i = 0
        while i < shorter.count && longer[i] == shorter[i] { i += 1 }
        return Array(longer.dropFirst(i + 1)) == Array(shorter.dropFirst(i))
    }

    func englishGuesses(_ lower: String) -> [String] {
        if let result = spellingCache[lower] { return result }
        let guesses = suggestions(lower)
        let result = guesses.prefix(6).filter { $0.allSatisfy({ $0.isASCII && $0.isLetter }) }
        if spellingCache.count >= 512 { spellingCache.removeAll() }
        spellingCache[lower] = result
        return result
    }

    /// Suggestions only protect a word; they never rewrite what you typed.
    func likelyEnglishTypo(_ keys: String) -> Bool {
        let lower = keys.lowercased()
        guard (3...40).contains(lower.count), lower.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
        return englishGuesses(lower).contains { oneEditApart(lower, $0.lowercased()) }
    }

    /// Repeated transpositions such as waht shouldn't become learned vocabulary.
    /// Only reject adjacent swaps, so unfamiliar names and project terms can still be learned.
    package func isEnglishTransposition(_ lower: String) -> Bool {
        guard (3...40).contains(lower.count), lower.allSatisfy({ $0.isASCII && $0.isLetter }),
              !dictionaryEnglish(lower) else { return false }
        return englishGuesses(lower).contains { suggestion in
            let guess = suggestion.lowercased()
            return guess.count == lower.count && guess.sorted() == lower.sorted() && oneEditApart(lower, guess)
        }
    }

    /// English typed in Korean mode leaves vowels on their own (ㅗ디ㅣㅐ = "hello"), even when the
    /// dictionary doesn't know the word. Korean typos usually leave a loose consonant instead.
    /// Needs a consonant too, so ㅠㅠㅠ stays.
    // mixed emoticons like ㅋㅋㅠㅠ still get switched; add an exception list if that bites.
    func looksEnglish(_ keys: String, _ ko: Hangul) -> Bool {
        ko.text.filter(jung.contains).count >= 2 && keys.compactMap(jamo).contains(where: cho.contains)
    }

    /// The replacement text if the word belongs to the other language, else nil.
    /// afterEnglish: the word before it on this line is English. A typo there (ths → 손) often makes one Korean syllable.
    package func replacement(keys: String, koreanMode: Bool, afterEnglish: Bool = false,
                             afterKorean: Bool = false, manual: Bool = false) -> String? {
        // One key repeated is ㅋㅋㅋ or ㅎㅎ, not English ("zzz" is in the dictionary).
        guard keys.count >= 2, Set(keys.lowercased()).count > 1, keys.contains(where: \.isLetter) else { return nil }
        let ko = compose(keys)
        let enOK = isEnglish(keys)
        let koOK = ko.valid && isWord(ko.text, "ko")
        log("word: mode=\(koreanMode ? "ko" : "en") keys=\(keys) hangul=\(ko.text) valid=\(ko.valid) enWord=\(enOK) koWord=\(koOK) afterEnglish=\(afterEnglish) afterKorean=\(afterKorean)")
        let joinedEnglish = !enOK && isTwoEnglishWords(keys)
        func decision(_ text: String?, _ reason: String) -> String? {
            var result = text
            var changed = false
            if policy != .rules, let score = LayoutModel.bundled?.koreanScore(keys) {
                let candidate = assistedDecision(text, keys: keys, koreanMode: koreanMode, ko: ko,
                    koOK: koOK, afterEnglish: afterEnglish, afterKorean: afterKorean,
                    manual: manual, score: score)
                changed = candidate != text
                if policy == .assisted { result = candidate }
            }
            log("decision: action=\(result == nil ? "keep" : "switch") reason=\(changed && policy == .assisted ? "model" : reason) joinedEnglish=\(joinedEnglish)")
            if changed { log("model: disagreement policy=\(policy) manual=\(manual)") }
            return result
        }
        if koreanMode {
            if isOrdinal(keys.lowercased()) { return decision(keys, "English ordinal") }
            if enOK && !koOK { return decision(keys, "English word") }
            if !koOK && joinedEnglish { return decision(keys, "joined English words") }
            if looksEnglish(keys, ko) { return decision(keys, "loose English vowels") }
            return decision(nil, "keep Korean")
        }
        if englishTypos.contains(keys.lowercased()) { return decision(nil, "known English typo") }
        if !ko.valid { return decision(nil, "incomplete Hangul") }
        if enOK { return decision(nil, "English word") }
        if joinedEnglish { return decision(nil, "joined English words") }
        // English context helps distinguish typos from real Korean words such as 춤 (cna).
        // Without that context only protect longer typos whose Korean is not in the dictionary.
        if (afterEnglish || (!koOK && keys.count >= 4)) && likelyEnglishTypo(keys) { return decision(nil, "likely English typo") }
        // Any well-formed Hangul counts, so names (홍길동) switch too. English rarely forms whole syllables.
        if afterEnglish && ko.text.count == 1 { return decision(nil, "one syllable after English") }
        return decision(ko.text, "complete Hangul")
    }
}

package enum DetectionPolicy {
    case rules, shadow, assisted
}

extension TypingContext {
    /// Respect personal words and the existing typo, emoticon and short-word
    /// protections. A manual layout choice matters most on ambiguous first words.
    func assistedDecision(_ proposed: String?, keys: String, koreanMode: Bool, ko: Hangul,
                          koOK: Bool, afterEnglish: Bool, afterKorean: Bool,
                          manual: Bool, score: Double) -> String? {
        if vocab.learned.contains(keys.lowercased()) { return proposed }
        if koreanMode {
            if koOK { return proposed }
            if ko.valid && (score > 0.95 || (manual && score > 0.2)) { return nil }
            // A missing jamo can leave the same keys as an English typo.
            // Only add a switch when the surrounding text and manual choice allow it.
            if !afterKorean && !manual && !ko.valid && englishTypos.contains(keys.lowercased()) { return keys }
            return proposed
        }
        if !ko.valid || englishTypos.contains(keys.lowercased()) { return proposed }
        if manual && score < 0.9 { return nil }
        if !koOK && score < (afterEnglish ? 0.35 : 0.2) { return nil }
        return proposed
    }
}
