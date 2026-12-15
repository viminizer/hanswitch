// hanswitch: after each word (on space), retype it in the other language
// when it's a real word there and gibberish in the current one.
import AppKit
import Carbon

// MARK: - Hangul (2-Set layout)

let jamoForKey: [Character: Character] = [
    "q": "ㅂ", "w": "ㅈ", "e": "ㄷ", "r": "ㄱ", "t": "ㅅ", "y": "ㅛ", "u": "ㅕ", "i": "ㅑ", "o": "ㅐ", "p": "ㅔ",
    "a": "ㅁ", "s": "ㄴ", "d": "ㅇ", "f": "ㄹ", "g": "ㅎ", "h": "ㅗ", "j": "ㅓ", "k": "ㅏ", "l": "ㅣ",
    "z": "ㅋ", "x": "ㅌ", "c": "ㅊ", "v": "ㅍ", "b": "ㅠ", "n": "ㅜ", "m": "ㅡ",
    "Q": "ㅃ", "W": "ㅉ", "E": "ㄸ", "R": "ㄲ", "T": "ㅆ", "O": "ㅒ", "P": "ㅖ",
]
let cho = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
let jung = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
let jong = Array(" ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")
let vowelPairs: [String: Character] = ["ㅗㅏ": "ㅘ", "ㅗㅐ": "ㅙ", "ㅗㅣ": "ㅚ", "ㅜㅓ": "ㅝ", "ㅜㅔ": "ㅞ", "ㅜㅣ": "ㅟ", "ㅡㅣ": "ㅢ"]
let finalPairs: [String: Character] = [
    "ㄱㅅ": "ㄳ", "ㄴㅈ": "ㄵ", "ㄴㅎ": "ㄶ", "ㄹㄱ": "ㄺ", "ㄹㅁ": "ㄻ", "ㄹㅂ": "ㄼ",
    "ㄹㅅ": "ㄽ", "ㄹㅌ": "ㄾ", "ㄹㅍ": "ㄿ", "ㄹㅎ": "ㅀ", "ㅂㅅ": "ㅄ",
]

func jamo(_ key: Character) -> Character? { jamoForKey[key] ?? jamoForKey[Character(key.lowercased())] }

typealias Hangul = (text: String, valid: Bool, sizes: [Int])

/// Composes QWERTY keys into Hangul. `valid` is false if any jamo is left on its own.
/// `sizes` is how many keys made each output character.
func compose(_ keys: String) -> Hangul {
    let j = keys.map { jamo($0) ?? $0 }
    let isVowel = { (i: Int) in i < j.count && jung.contains(j[i]) }
    var out = "", valid = true, i = 0, sizes: [Int] = []
    while i < j.count {
        let start = i
        defer { sizes.append(i - start) }
        if cho.contains(j[i]) && isVowel(i + 1) {
            let c = j[i]
            var v = j[i + 1]
            i += 2
            if isVowel(i), let p = vowelPairs["\(v)\(j[i])"] { v = p; i += 1 }
            var f: Character = " "
            if i < j.count, jong.contains(j[i]), !isVowel(i + 1) {
                f = j[i]; i += 1
                if i < j.count, let p = finalPairs["\(f)\(j[i])"], !isVowel(i + 1) { f = p; i += 1 }
            }
            let code = 0xAC00 + (cho.firstIndex(of: c)! * 21 + jung.firstIndex(of: v)!) * 28 + jong.firstIndex(of: f)!
            out.append(Character(UnicodeScalar(code)!))
        } else {
            // lone consonant pairs (ㄱㅅ → ㄳ) aren't merged like the IME does, so the
            // backspace count can be off by one for those. Only matters for gibberish in Korean mode.
            if !j[i].isNumber { valid = false } // digits sit next to Hangul fine (3시)
            if isVowel(i), isVowel(i + 1), let p = vowelPairs["\(j[i])\(j[i + 1])"] { out.append(p); i += 2 } else { out.append(j[i]); i += 1 }
        }
    }
    return (out, valid, sizes)
}

// MARK: - Decision

func isWord(_ w: String, _ lang: String) -> Bool {
    NSSpellChecker.shared.checkSpelling(of: w, startingAt: 0, language: lang, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
}

// MARK: - Learned words

/// English words the dictionary doesn't know (local247), learned after you use them `learnAfter` times.
struct Vocab: Codable { var learned: Set<String> = []; var counts: [String: Int] = [:] }
let learnAfter = 5
// Confirmed English typos. Spell checker suggestions vary between macOS versions.
let englishTypos: Set<String> = ["waht", "teh", "cna", "thsid"]

func removeKnownTypos(from vocabulary: inout Vocab) -> Bool {
    let before = vocabulary.learned.count + vocabulary.counts.count
    vocabulary.learned.subtract(englishTypos)
    for typo in englishTypos { vocabulary.counts[typo] = nil }
    return before != vocabulary.learned.count + vocabulary.counts.count
}

let vocabURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/hanswitch/vocab.json")
let testing = CommandLine.arguments.contains("--test")
var vocab = testing ? Vocab() : (try? JSONDecoder().decode(Vocab.self, from: Data(contentsOf: vocabURL))) ?? Vocab()

/// Unknown English words typed since the last Enter. They count only if the text is sent
/// without going back to edit it, so a typo fixed later is never learned.
var pendingWords: [String] = []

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
func isEnglish(_ w: String) -> Bool {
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

var spellingCache: [String: [String]] = [:]
func englishGuesses(_ lower: String) -> [String] {
    if let result = spellingCache[lower] { return result }
    let guesses = NSSpellChecker.shared.guesses(forWordRange: NSRange(location: 0, length: lower.utf16.count),
        in: lower, language: "en", inSpellDocumentWithTag: 0) ?? []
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
func isEnglishTransposition(_ lower: String) -> Bool {
    guard (3...40).contains(lower.count), lower.allSatisfy({ $0.isASCII && $0.isLetter }),
          !dictionaryEnglish(lower) else { return false }
    return englishGuesses(lower).contains { suggestion in
        let guess = suggestion.lowercased()
        return guess.count == lower.count && guess.sorted() == lower.sorted() && oneEditApart(lower, guess)
    }
}

/// Notes a word that stayed English, if the dictionary doesn't know it.
func notePending(_ keys: String) {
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
func countPendingWords() {
    guard !pendingWords.isEmpty else { return }
    for w in pendingWords {
        vocab.counts[w, default: 0] += 1
        log("vocab: \(w) \(vocab.counts[w]!)/\(learnAfter)")
        if vocab.counts[w]! >= learnAfter { vocab.learned.insert(w); vocab.counts[w] = nil; log("vocab: learned \(w)") }
    }
    pendingWords = []
    // counts for typos that never reach 5 stay in the file forever; prune if it grows.
    if !testing {
        try? FileManager.default.createDirectory(at: vocabURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(vocab).write(to: vocabURL)
    }
}

/// You went back to edit (arrows, click, backspace into an earlier word, shortcuts), so any
/// pending word may be a typo he's fixing. Drop them all.
func dropPendingWords(_ why: String) {
    if !pendingWords.isEmpty { log("vocab: dropped \(pendingWords) (\(why))") }
    pendingWords = []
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
func replacement(keys: String, koreanMode: Bool, afterEnglish: Bool = false) -> String? {
    // One key repeated is ㅋㅋㅋ or ㅎㅎ, not English ("zzz" is in the dictionary).
    guard keys.count >= 2, Set(keys.lowercased()).count > 1, keys.contains(where: \.isLetter) else { return nil }
    let ko = compose(keys)
    let enOK = isEnglish(keys)
    let koOK = ko.valid && isWord(ko.text, "ko")
    log("word: mode=\(koreanMode ? "ko" : "en") keys=\(keys) hangul=\(ko.text) valid=\(ko.valid) enWord=\(enOK) koWord=\(koOK) afterEnglish=\(afterEnglish)")
    let joinedEnglish = !enOK && isTwoEnglishWords(keys)
    func decision(_ text: String?, _ reason: String) -> String? {
        log("decision: action=\(text == nil ? "keep" : "switch") reason=\(reason) joinedEnglish=\(joinedEnglish)")
        return text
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

// MARK: - Input sources

let englishID = "com.apple.keylayout.ABC"
let koreanID = "com.apple.inputmethod.Korean.2SetKorean"

func currentSourceID() -> String {
    let src = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    return Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(src, kTISPropertyInputSourceID)).takeUnretainedValue() as String
}

func selectSource(_ id: String) {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource], let src = list.first else {
        return print("input source not found: \(id)")
    }
    TISSelectInputSource(src)
}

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

/// Keys you type while a retype runs. They are held and sent after it, so they can't mix with it.
var held: [CGEvent]?

func releaseHeld() {
    guard let keys = held else { return }
    held = nil
    keys.forEach { $0.post(tap: .cghidEventTap) } // back through the tap, handled as usual
}

func retype(eraseCount: Int, with text: String, toKorean: Bool, then end: String) {
    held = held ?? []
    // fixed delays (~130ms of held keys); if it ever lags, wait on the source change instead.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { releaseHeld() } // never hold keys for long
    // Let the end key reach the app first, so the IME commits the word.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
        // Type in ABC: the Korean IME would treat synthetic text as key presses.
        selectSource(englishID)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            for _ in 0..<eraseCount { post(key: CGKeyCode(kVK_Delete)) }
            for ch in text + end { post(text: String(ch)) }
            DispatchQueue.main.asyncAfter(deadline: .now() + (toKorean ? 0.05 : 0)) {
                if toKorean { selectSource(koreanID) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { releaseHeld() }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { log("source after switch: \(currentSourceID())") }
        }
    }
}

// MARK: - Key watcher

let letterForKeyCode: [Int64: Character] = [
    0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v", 11: "b",
    12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t", 31: "o", 32: "u", 34: "i", 35: "p",
    37: "l", 38: "j", 40: "k", 45: "n", 46: "m",
]
/// The word being typed, as QWERTY keys, kept the way the Korean IME shows it.
/// The IME composes only the last syllable. Text before it is committed: a digit commits what
/// came before it, and backspace deletes committed text a whole syllable at a time.
struct Word: Equatable {
    var done: [String] = [] // committed parts, each composed on its own
    var typing = ""         // keys since the last commit
    var english = false     // on screen as the keys themselves (English), not as Hangul
    var keep = false        // an undo just put this word back, so don't switch it again
    var keys: String { done.joined() + typing }
    var isEmpty: Bool { keys.isEmpty }
    /// What the Korean IME shows for these keys.
    var hangul: String { (done + [typing]).map { compose($0).text }.joined() }
    /// What is on screen.
    var shown: String { english ? keys : hangul }

    mutating func type(_ key: Character) {
        typing.append(key)
        if key.isNumber { done.append(typing); typing = "" }
    }

    /// One backspace. The word must not be empty.
    mutating func backspace() {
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

/// The word being typed.
var word = Word()
/// The words before it on this line, each followed by one end key. Backspace over that key picks the word back up.
var earlier: [Word] = []
var startsWithDo = false
var lastReset = "startup"

let debug = CommandLine.arguments.contains("--debug")
func log(_ s: String) { if debug { print(s) } }

func reset(_ why: String) {
    if !word.isEmpty || !earlier.isEmpty { log("reset by \(why): dropped \(word.keys) earlierWords=\(earlier.count)") }
    word = Word()
    earlier = []
    lastSwitch = nil
    startsWithDo = false
    lastReset = why
}

func isKoreanMode() -> Bool { currentSourceID().hasPrefix("com.apple.inputmethod.Korean") }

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

typealias Switch = (keys: String, typed: String, replaced: String, wasKorean: Bool, includesDo: Bool)

/// The last switch, so a backspace right after it can undo it.
var lastSwitch: Switch?

func onWordEnd(_ end: String) {
    let w = word
    word = Word()
    // Judge the word by what is on screen, not the current mode: backspace may have picked
    // up an English word while in Korean mode (using 소 → backspace back into using).
    let keys = w.keys, koreanMode = !w.english
    // 애 is valid Korean. Only reconsider it when the next word confirms "do we".
    let includesDo = startsWithDo && koreanMode && keys == "we"
    startsWithDo = false
    if w.keep {
        earlier.append(w)
        if !koreanMode { notePending(keys) }
        return log("word end: kept \(keys), it was just undone")
    }
    let afterEnglish = earlier.last(where: { !$0.isEmpty })?.english == true
    if !w.isEmpty { log("context: earlierWords=\(earlier.count) afterEnglish=\(afterEnglish) lastReset=\(lastReset)") }
    guard let text = replacement(keys: keys, koreanMode: koreanMode, afterEnglish: afterEnglish) else {
        startsWithDo = earlier.isEmpty && koreanMode && keys == "do" && end == " "
        earlier.append(w)
        if !koreanMode { notePending(keys) }
        return log("  -> no change")
    }
    let typed = includesDo ? "애 " + w.shown : w.shown
    let textToType = includesDo ? "do " + text : text
    if includesDo { earlier[0] = Word(typing: "do", english: true) }
    print("\(typed) → \(textToType)")
    lastSwitch = (keys, typed, textToType, koreanMode, includesDo)
    // The switched word as it will be on screen: English is plain text, typed Hangul is committed.
    earlier.append(koreanMode ? Word(typing: keys, english: true) : Word(done: [keys]))
    retype(eraseCount: typed.count + 1, with: textToType, toKorean: !koreanMode, then: end)
}

/// Backspace right after a switch: the backspace removes the end key, we put the typed word back.
func undo(_ s: Switch) {
    print("undo: \(s.replaced) → \(s.typed)")
    earlier.removeLast() // the switched word, which the undo replaces
    if s.includesDo { earlier[0] = Word(done: ["do"]) }
    // Restored Hangul is typed as text, so the IME treats it as committed.
    word = s.wasKorean ? Word(done: [s.keys], keep: true) : Word(typing: s.keys, english: true, keep: true)
    retype(eraseCount: s.replaced.count, with: s.typed, toKorean: s.wasKorean, then: "")
}

let digitForKeyCode: [Int64: Character] = [29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9"]
/// Arrows, Home, End, Page Up/Down, forward delete: the cursor moves back into earlier text.
let editKeys: Set<Int> = [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete]

func onEnter() {
    // The word typed right before Enter never hit a word end. Count it if it stays English.
    if word.english, replacement(keys: word.keys, koreanMode: false) == nil { notePending(word.keys) }
    countPendingWords()
    reset("enter")
}

func onBackspace(_ pending: Switch?) {
    guard word.isEmpty else { return word.backspace() }
    startsWithDo = false
    // Backspace over the end key, into the word before.
    dropPendingWords("backspace into earlier text")
    if let pending { return undo(pending) }
    // Past the words we saw: what's left is text from before. Start fresh, the next word is judged on its own.
    guard let w = earlier.popLast() else { return log("backspace: into text from before, starting fresh") }
    word = w
}

func handle(_ type: CGEventType, _ event: CGEvent) {
    guard type == .keyDown else { dropPendingWords("click"); return reset("mouse click") } // cursor may have moved
    if event.getIntegerValueField(.eventSourceUserData) == marker { return }
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    let pending = lastSwitch
    lastSwitch = nil // any key other than an immediate backspace keeps the switch
    let flags = event.flags
    if code == Int64(kVK_Return) || code == Int64(kVK_ANSI_KeypadEnter) { return onEnter() } // also Cmd/Shift+Enter
    if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
        dropPendingWords("shortcut") // Cmd+Z, Option+Backspace... may be fixing a typo
        if code == Int64(kVK_Delete) { log("word delete: \(flags.contains(.maskControl) ? "ctrl" : flags.contains(.maskAlternate) ? "option" : "cmd")+backspace") }
        // tmux prefix: the keys after it are tmux commands (Ctrl+F s s), which only work in English.
        // We stay in English after; typing Korean switches back on its own.
        if code == Int64(kVK_ANSI_F) && flags.contains(.maskControl) && isKoreanMode() { selectSource(englishID); log("tmux prefix: switched to English") }
        return reset("shortcut")
    }
    if editKeys.contains(Int(code)) { dropPendingWords("cursor moved"); return reset("key code \(code)") }
    let shift = flags.contains(.maskShift)
    if let end = wordEnd(code, shift: shift) { return onWordEnd(end) }
    if code == Int64(kVK_Delete) { return onBackspace(pending) }
    if word.isEmpty { word.english = !isKoreanMode() } // the mode of a word's first key decides how it shows
    if !shift, let digit = digitForKeyCode[code] { word.type(digit); return } // local247, 3시
    // "/" at the start of a line is a slash command (/clear), which is English. Switch now: Enter sends it before a word end.
    if code == Int64(kVK_ANSI_Slash) && !shift && word.isEmpty && earlier.isEmpty && isKoreanMode() { selectSource(englishID); log("slash command: switched to English") }
    guard let letter = letterForKeyCode[code] else { return reset("key code \(code)") } // Esc, Tab, symbols...
    word.type(shift ? Character(letter.uppercased()) : letter)
}

// MARK: - Self-check (`hanswitch --test`)

func test() {
    for (keys, text, valid) in [
        ("dkssud", "안녕", true), ("gksrmf", "한글", true), ("rkqt", "값", true), ("dhk", "와", true),
        ("rkfrk", "갈가", true), ("dlTek", "있다", true), ("dkssudgktpdy", "안녕하세요", true),
        ("hello", "ㅗ디ㅣㅐ", false), ("zzz", "ㅋㅋㅋ", false), ("hk", "ㅘ", false),
    ] {
        let r = compose(keys)
        precondition(r.text == text && r.valid == valid, "compose(\(keys)) = \(r)")
    }
    precondition(replacement(keys: "dkssud", koreanMode: false) == "안녕")
    precondition(replacement(keys: "hello", koreanMode: false) == nil)
    precondition(replacement(keys: "hello", koreanMode: true) == "hello")
    precondition(replacement(keys: "Hello", koreanMode: true) == "Hello")
    precondition(replacement(keys: "dkssud", koreanMode: true) == nil)
    precondition(replacement(keys: "zzz", koreanMode: false) == nil)
    precondition(replacement(keys: "ghdrlfehd", koreanMode: false) == "홍길동")
    precondition(replacement(keys: "check", koreanMode: false) == nil)
    precondition(compose("dkssud").sizes == [3, 3])
    for keys in ["hello", "nvim", "github"] { precondition(replacement(keys: keys, koreanMode: true) == keys, keys) }
    for keys in ["zzz", "bbb", "dz", "gotdjy", "dksg"] { precondition(replacement(keys: keys, koreanMode: true) == nil, keys) } // ㅋㅋㅋ ㅠㅠㅠ ㅇㅋ 했어ㅛ 안ㅎ
    func typed(_ keys: String, english: Bool = false) -> Word { var w = Word(english: english); keys.forEach { w.type($0) }; return w }
    var w = typed("hello", english: true); w.backspace()
    precondition(w.keys == "hell")
    w = typed("dkssud"); w.backspace()
    precondition(w.hangul == "안녀") // one jamo from the syllable being typed
    w.type("d"); precondition(w.hangul == "안녕")
    w = typed("rkfrk"); w.backspace()
    precondition(w.hangul == "갈ㄱ") // 갈 is committed, so ㄱ can't fall back into it (not 갉)
    w = typed("local247")
    precondition(w.hangul == "ㅣㅐㅊ미247")
    for _ in 0..<4 { w.backspace() }
    precondition(w.hangul == "ㅣㅐㅊ") // the digits commit 미, so it goes whole
    w.type("a"); precondition(w.hangul == "ㅣㅐㅊㅁ")
    while !w.isEmpty { w.backspace() }
    precondition(w == Word()) // deleted all the way: a fresh word

    let backspace = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Delete), keyDown: true)!
    backspace.flags = [] // or it picks up keys held on the real keyboard right now
    word = typed("tha", english: true); earlier = []
    onWordEnd(" ")
    handle(.keyDown, backspace)
    precondition(word == Word(typing: "tha", english: true, keep: true) && earlier.isEmpty,
                 "Backspace must undo a switch even when the Korean is a dictionary word")
    word.type("t")
    onWordEnd(" ")
    precondition(earlier.last == Word(typing: "that", english: true, keep: true) && lastSwitch == nil)
    handle(.keyDown, backspace)
    handle(.keyDown, backspace)
    precondition(word.keys == "tha" && word.english) // subsequent Backspace deletes normally

    word = typed("tha", english: true); earlier = []
    onWordEnd(".")
    handle(.keyDown, backspace)
    precondition(word == Word(typing: "tha", english: true, keep: true) && earlier.isEmpty)

    word = typed("tha", english: true); earlier = []
    onWordEnd(" ")
    let nextKey = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)!
    nextKey.flags = []
    handle(.keyDown, nextKey)
    precondition(lastSwitch == nil && word.keys == "a")
    handle(.keyDown, backspace)
    handle(.keyDown, backspace)
    precondition(word == Word(done: ["tha"])) // another typed key ends the undo opportunity

    word = typed("tha", english: true); earlier = []
    onWordEnd(" ")
    let click = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: .zero, mouseButton: .left)!
    handle(.leftMouseDown, click)
    precondition(lastSwitch == nil && earlier.isEmpty && lastReset == "mouse click")
    handle(.keyDown, backspace) // must not undo at the new cursor position
    precondition(word.isEmpty)

    word = typed("tha", english: true); earlier = []
    onWordEnd(" ")
    let enter = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Return), keyDown: true)!
    enter.flags = []
    handle(.keyDown, enter)
    precondition(lastSwitch == nil && earlier.isEmpty && lastReset == "enter")

    word = Word(); earlier = [Word(done: ["fiels"])]
    lastSwitch = (keys: "fiels", typed: "fiels", replaced: "랴딘", wasKorean: false, includesDo: false)
    handle(.keyDown, backspace)
    precondition(word == Word(typing: "fiels", english: true, keep: true) && earlier.isEmpty) // undone, still tracked
    word = Word(); earlier = [typed("local247")]
    handle(.keyDown, backspace)
    precondition(word == typed("local247")) // backspace over the space picks the word back up
    word = typed("keyboard"); earlier = []
    onWordEnd(" ")
    handle(.keyDown, backspace)
    precondition(word == Word(done: ["keyboard"], keep: true) && earlier.isEmpty) // Korean → English also undoes
    word = Word(); earlier = [typed("using", english: true)]
    handle(.keyDown, backspace)
    precondition(word.shown == "using" && word.english) // English on screen, even if now in Korean mode (not ㅕ냐ㅜㅎ → uusing)
    word = Word(); earlier = []
    handle(.keyDown, backspace)
    precondition(word == Word()) // into text from before we started watching: start fresh
    precondition(replacement(keys: "ths", koreanMode: false, afterEnglish: true) == nil) // typo in an English line
    precondition(replacement(keys: "spq", koreanMode: false) == "넵") // one syllable on its own still switches
    precondition(replacement(keys: "ghdrlfehd", koreanMode: false, afterEnglish: true) == "홍길동")
    precondition(replacement(keys: "3tl", koreanMode: false) == "3시") // digits stay in the word
    precondition(replacement(keys: "whenthe", koreanMode: false) == nil) // missed space between English words
    precondition(replacement(keys: "247", koreanMode: false) == nil)
    for ordinal in ["1st", "2nd", "3rd", "5th", "10th", "11th", "12th", "13th", "21st", "102nd"] {
        precondition(isEnglish(ordinal), ordinal)
        precondition(replacement(keys: ordinal, koreanMode: false) == nil, ordinal)
        precondition(replacement(keys: ordinal, koreanMode: true) == ordinal, ordinal)
    }
    precondition(isEnglish("december"))
    precondition(replacement(keys: "december", koreanMode: true) == "december")
    for joined in ["andit", "soso", "whenthe", "theblue", "thebluebird"] {
        precondition(replacement(keys: joined, koreanMode: false) == nil, joined)
    }
    for joined in ["andit", "whenthe", "theblue", "thebluebird"] {
        precondition(replacement(keys: joined, koreanMode: true) == joined, joined)
    }
    precondition(replacement(keys: "soso", koreanMode: true) == nil) // 내내 is real Korean
    for typo in ["witht", "ahow", "ais", "thatn", "cn", "gmai", "righ", "whe", "chagne", "whay", "todya", "giv", "cna", "checka", "thsi"] {
        precondition(replacement(keys: typo, koreanMode: false, afterEnglish: true) == nil, typo)
    }
    for korean in ["dkssud", "gksrmf", "whghl", "wldnffo", "ghdrlfehd", "rkatkgkqslek"] {
        precondition(replacement(keys: korean, koreanMode: false, afterEnglish: true) == compose(korean).text, korean)
    }
    precondition(replacement(keys: "rmsep", koreanMode: false) == "근데")
    for typo in ["cna", "Cna", "thsid", "teh"] {
        precondition(replacement(keys: typo, koreanMode: false) == nil, typo)
        precondition(replacement(keys: typo, koreanMode: false, afterEnglish: true) == nil, typo)
    }
    precondition(replacement(keys: "cna", koreanMode: true) == nil) // 춤
    precondition(replacement(keys: "do", koreanMode: true) == nil) // 애
    word = typed("do"); earlier = []
    onWordEnd(" ")
    word = typed("we")
    onWordEnd(" ")
    precondition(lastSwitch?.typed == "애 ㅈㄷ" && lastSwitch?.replaced == "do we")
    precondition(earlier.map(\.shown) == ["do", "we"])
    handle(.keyDown, backspace)
    precondition(earlier.map(\.shown) == ["애"] && word.shown == "ㅈㄷ" && word.keep)
    word = typed("do"); earlier = []
    onWordEnd(" ")
    reset("mouse click")
    word = typed("we")
    onWordEnd(" ")
    precondition(lastSwitch?.typed == "ㅈㄷ" && earlier.map(\.shown) == ["we"])
    word = typed("do"); earlier = []
    onWordEnd(" ")
    word = typed("wex")
    onBackspace(nil)
    onWordEnd("?")
    precondition(lastSwitch?.replaced == "do we", "edit within we")
    word = typed("do"); earlier = []
    onWordEnd(" ")
    onWordEnd(" ")
    word = typed("we")
    onWordEnd(" ")
    precondition(earlier.map(\.shown) == ["애", "", "we"])
    for separator in [",", ".", "?"] {
        word = typed("do"); earlier = []
        onWordEnd(separator)
        word = typed("we")
        onWordEnd(" ")
        precondition(earlier.map(\.shown) == ["애", "we"])
    }
    reset("test")
    precondition(replacement(keys: "ans", koreanMode: false) == "문") // capitalized acronyms aren't words
    precondition(replacement(keys: "als", koreanMode: false) == "민")
    precondition(replacement(keys: "3tl", koreanMode: false) == "3시")
    vocab = Vocab(); pendingWords = []
    for _ in 1...learnAfter {
        for typo in ["teh", "Teh", "waht", "cna", "thsid"] { notePending(typo) }
        countPendingWords()
    }
    precondition(vocab.learned.isEmpty && vocab.counts.isEmpty, "learned a typo")
    var saved = Vocab(learned: ["teh", "waht", "zunex"], counts: ["teh": 4, "zup2": 2])
    precondition(removeKnownTypos(from: &saved))
    precondition(saved.learned == ["zunex"] && saved.counts == ["zup2": 2])
    precondition(!removeKnownTypos(from: &saved))
    spellingCache["adn"] = ["and"]
    precondition(isEnglishTransposition("adn"))
    spellingCache["adn"] = nil
    notePending("waht")
    precondition(pendingWords.isEmpty) // a repeated transposition must not be learned
    for keys in ["jkj", "gq", "ss", "jj", "wq", "gd", "ssnotes", "ffmain", "qqclear", "qclear", "kkkkwhat", "lllcheck", "gljkjkqthere", "ejjk", "vjj", "glqclear"] { notePending(keys) }
    precondition(pendingWords.isEmpty, "\(pendingWords)") // vim, tmux and TUI keys aren't words, even glued to one
    for keys in ["zup", "lumzo", "qa", "nuvexo", "togglepanelview"] { notePending(keys) }
    precondition(pendingWords == ["zup", "lumzo", "qa", "nuvexo", "togglepanelview"], "\(pendingWords)")
    pendingWords = []
    notePending("fiels"); dropPendingWords("test"); countPendingWords()
    precondition(vocab.counts.isEmpty) // a typo fixed before Enter isn't counted
    precondition(isEnglish("local247") && !isEnglish("zup2"))
    precondition(replacement(keys: "local247", koreanMode: true) == "local247")
    precondition(replacement(keys: "zup2", koreanMode: true) == nil)
    for i in 1...learnAfter {
        precondition(!vocab.learned.contains("zup2"), "learned after \(i - 1)")
        notePending("zup2"); countPendingWords()
    }
    precondition(vocab.learned.contains("zup2") && vocab.counts.isEmpty)
    precondition(replacement(keys: "zup2", koreanMode: true) == "zup2") // learned word switches out of Korean
    print("all tests passed")
}

// MARK: - Main

let version = "0.2.15"
if CommandLine.arguments.contains("--version") { print(version); exit(0) }
if CommandLine.arguments.contains("--test") { test(); exit(0) }
if removeKnownTypos(from: &vocab) {
    try? JSONEncoder().encode(vocab).write(to: vocabURL, options: .atomic)
}
setvbuf(stdout, nil, _IOLBF, 0) // flush each line, so `| tee` shows the log live

let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.leftMouseDown.rawValue)
var tap: CFMachPort?
tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                        eventsOfInterest: CGEventMask(mask), callback: { _, type, event, _ in
    if type == .keyDown, held != nil, event.getIntegerValueField(.eventSourceUserData) != marker, let copy = event.copy() {
        held!.append(copy)
        return nil
    }
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { log("tap was disabled, re-enabling"); CGEvent.tapEnable(tap: tap!, enable: true) }
    else { handle(type, event) }
    return Unmanaged.passUnretained(event)
}, userInfo: nil)

guard let tap = tap else {
    print("Can't watch keys. Allow this terminal app in System Settings > Privacy & Security > Accessibility and Input Monitoring, then run again.")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
print("hanswitch \(version) running. Ctrl+C to stop.")
CFRunLoopRun()
