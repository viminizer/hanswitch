import AppKit
import Carbon
import HanswitchCore

/// Shared by the command-line self-check and the macOS integration tests.
struct SelfChecks {
    let failure: (String, StaticString, UInt) -> Void

    func check(_ passed: Bool, _ message: String = "Check failed", file: StaticString = #filePath, line: UInt = #line) {
        if !passed { failure(message, file, line) }
    }

    func prepare() {
        trace = SourceTrace(source: englishID)
        context = TypingContext(isWord: isWord, suggestions: spellingSuggestions, logger: debug ? { print($0) } : nil)
        context.onEdit = { edit in
            if let change = edit.undoing { context.rejected.remember(change) }
        }
    }

    func typed(_ keys: String, english: Bool = false) -> Word {
        var w = Word(english: english)
        keys.forEach { w.type($0) }
        return w
    }

    func key(_ code: Int) -> CGEvent {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)!
        event.flags = []
        return event
    }

    var click: CGEvent {
        CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: .zero, mouseButton: .left)!
    }

    func composition() {
        for (keys, text, valid) in [
            ("dkssud", "안녕", true), ("gksrmf", "한글", true), ("rkqt", "값", true), ("dhk", "와", true),
            ("rkfrk", "갈가", true), ("dlTek", "있다", true), ("dkssudgktpdy", "안녕하세요", true),
            ("hello", "ㅗ디ㅣㅐ", false), ("zzz", "ㅋㅋㅋ", false), ("hk", "ㅘ", false),
        ] {
            let r = compose(keys)
            check(r.text == text && r.valid == valid, "compose(\(keys)) = \(r)")
        }
    }

    func basicDetection() {
        check(context.replacement(keys: "dkssud", koreanMode: false) == "안녕")
        check(context.replacement(keys: "hello", koreanMode: false) == nil)
        check(context.replacement(keys: "hello", koreanMode: true) == "hello")
        check(context.replacement(keys: "Hello", koreanMode: true) == "Hello")
        check(context.replacement(keys: "dkssud", koreanMode: true) == nil)
        check(context.replacement(keys: "zzz", koreanMode: false) == nil)
        check(context.replacement(keys: "ghdrlfehd", koreanMode: false) == "홍길동")
        check(context.replacement(keys: "check", koreanMode: false) == nil)
        check(compose("dkssud").sizes == [3, 3])
        for keys in ["hello", "nvim", "github"] { check(context.replacement(keys: keys, koreanMode: true) == keys, keys) }
        for keys in ["zzz", "bbb", "dz", "gotdjy", "dksg"] { check(context.replacement(keys: keys, koreanMode: true) == nil, keys) } // ㅋㅋㅋ ㅠㅠㅠ ㅇㅋ 했어ㅛ 안ㅎ
    }

    func wordEditing() {
        var w = typed("hello", english: true); w.backspace()
        check(w.keys == "hell")
        w = typed("dkssud"); w.backspace()
        check(w.hangul == "안녀") // one jamo from the syllable being typed
        w.type("d"); check(w.hangul == "안녕")
        w = typed("rkfrk"); w.backspace()
        check(w.hangul == "갈ㄱ") // 갈 is committed, so ㄱ can't fall back into it (not 갉)
        w = typed("local247")
        check(w.hangul == "ㅣㅐㅊ미247")
        for _ in 0..<4 { w.backspace() }
        check(w.hangul == "ㅣㅐㅊ") // the digits commit 미, so it goes whole
        w.type("a"); check(w.hangul == "ㅣㅐㅊㅁ")
        while !w.isEmpty { w.backspace() }
        check(w == Word()) // deleted all the way: a fresh word
    }

    func apostrophes() {
        let backspace = key(kVK_Delete)
        let quote = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_Quote), keyDown: true)!
        quote.flags = []
        for (prefix, suffix) in [("so", "rov"), ("ko", "zlaydigan"), ("don", "t")] {
            context.word = typed(prefix, english: true)
            handle(.keyDown, quote)
            check(context.word.keys == prefix + "'", "apostrophe dropped the prefix")
            suffix.forEach { context.word.type($0) }
            context.onWordEnd(" ")
            check(context.lastSwitch == nil && context.earlier.last?.shown == prefix + "'" + suffix)
            check(context.pendingWords.isEmpty)
            handle(.keyDown, backspace)
            for _ in 0...suffix.count { handle(.keyDown, backspace) }
            check(context.word.keys == prefix && context.word.english)
            context.reset("test")
        }
        context.word = typed("so'rov", english: true)
        context.onEnter()
        check(context.vocab.counts.isEmpty)
        for initial in [Word(), typed("dkssud"), typed("3", english: true)] {
            context.word = initial
            handle(.keyDown, quote)
            check(context.word.isEmpty)
        }
        context.word = typed("hello", english: true)
        quote.flags = .maskShift
        handle(.keyDown, quote)
        check(context.word.isEmpty)
    }

    func undo() {
        let backspace = key(kVK_Delete)
        context.rejected = Rejections()
        context.word = typed("tha", english: true); context.earlier = []
        context.onWordEnd(" ")
        handle(.keyDown, backspace)
        check(context.word == Word(typing: "tha", english: true, keep: true) && context.earlier.isEmpty,
                     "Backspace must undo a switch even when the Korean is a dictionary word")
        context.word.type("t")
        context.onWordEnd(" ")
        check(context.earlier.last == Word(typing: "that", english: true, keep: true) && context.lastSwitch == nil)
        handle(.keyDown, backspace)
        handle(.keyDown, backspace)
        check(context.word.keys == "tha" && context.word.english) // subsequent Backspace deletes normally

        context.rejected = Rejections()
        context.word = typed("tha", english: true); context.earlier = []
        context.onWordEnd(".")
        handle(.keyDown, backspace)
        check(context.word == Word(typing: "tha", english: true, keep: true) && context.earlier.isEmpty)

    }

    func undoCancellation() {
        let backspace = key(kVK_Delete)
        context.rejected = Rejections()
        context.word = typed("tha", english: true); context.earlier = []
        context.onWordEnd(" ")
        let nextKey = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)!
        nextKey.flags = []
        handle(.keyDown, nextKey)
        check(context.lastSwitch == nil && context.word.keys == "a")
        handle(.keyDown, backspace)
        handle(.keyDown, backspace)
        check(context.word == Word(done: ["tha"])) // another typed key ends the undo opportunity

        context.rejected = Rejections()
        context.word = typed("tha", english: true); context.earlier = []
        context.onWordEnd(" ")
        handle(.leftMouseDown, click)
        check(context.lastSwitch == nil && context.earlier.isEmpty && context.lastReset == "focus changed")
        handle(.keyDown, backspace) // must not undo at the new cursor position
        check(context.word.isEmpty)

        context.rejected = Rejections()
        context.word = typed("tha", english: true); context.earlier = []
        context.onWordEnd(" ")
        let enter = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Return), keyDown: true)!
        enter.flags = []
        handle(.keyDown, enter)
        check(context.lastSwitch == nil && context.earlier.isEmpty && context.lastReset == "enter")
    }

    func backspace() {
        let backspace = key(kVK_Delete)
        context.word = Word(); context.earlier = [Word(done: ["fiels"])]
        context.lastSwitch = (keys: "fiels", typed: "fiels", replaced: "랴딘", wasKorean: false, includesDo: false)
        handle(.keyDown, backspace)
        check(context.word == Word(typing: "fiels", english: true, keep: true) && context.earlier.isEmpty) // undone, still tracked
        context.word = Word(); context.earlier = [typed("local247")]
        handle(.keyDown, backspace)
        check(context.word == typed("local247")) // backspace over the space picks the word back up
        context.word = typed("keyboard"); context.earlier = []
        context.onWordEnd(" ")
        handle(.keyDown, backspace)
        check(context.word == Word(done: ["keyboard"], keep: true) && context.earlier.isEmpty) // Korean → English also undoes
        context.word = Word(); context.earlier = [typed("using", english: true)]
        handle(.keyDown, backspace)
        check(context.word.shown == "using" && context.word.english) // English on screen, even if now in Korean mode (not ㅕ냐ㅜㅎ → uusing)
        context.word = Word(); context.earlier = []
        handle(.keyDown, backspace)
        check(context.word == Word()) // into text from before we started watching: start fresh
    }

    func languageRules() {
        check(context.replacement(keys: "ths", koreanMode: false, afterEnglish: true) == nil) // typo in an English line
        check(context.replacement(keys: "spq", koreanMode: false) == "넵") // one syllable on its own still switches
        check(context.replacement(keys: "ghdrlfehd", koreanMode: false, afterEnglish: true) == "홍길동")
        check(context.replacement(keys: "3tl", koreanMode: false) == "3시") // digits stay in the word
        check(context.replacement(keys: "whenthe", koreanMode: false) == nil) // missed space between English words
        check(context.replacement(keys: "247", koreanMode: false) == nil)
        for ordinal in ["1st", "2nd", "3rd", "5th", "10th", "11th", "12th", "13th", "21st", "102nd"] {
            check(context.isEnglish(ordinal), ordinal)
            check(context.replacement(keys: ordinal, koreanMode: false) == nil, ordinal)
            check(context.replacement(keys: ordinal, koreanMode: true) == ordinal, ordinal)
        }
        check(context.isEnglish("december"))
        check(context.replacement(keys: "december", koreanMode: true) == "december")
        for joined in ["andit", "soso", "whenthe", "theblue", "thebluebird"] {
            check(context.replacement(keys: joined, koreanMode: false) == nil, joined)
        }
        for joined in ["andit", "whenthe", "theblue", "thebluebird"] {
            check(context.replacement(keys: joined, koreanMode: true) == joined, joined)
        }
        check(context.replacement(keys: "soso", koreanMode: true) == nil) // 내내 is real Korean
        for typo in ["witht", "ahow", "ais", "thatn", "cn", "gmai", "righ", "whe", "chagne", "whay", "todya", "giv", "cna", "checka", "thsi"] {
            check(context.replacement(keys: typo, koreanMode: false, afterEnglish: true) == nil, typo)
        }
        for korean in ["dkssud", "gksrmf", "whghl", "wldnffo", "ghdrlfehd", "rkatkgkqslek"] {
            check(context.replacement(keys: korean, koreanMode: false, afterEnglish: true) == compose(korean).text, korean)
        }
        check(context.replacement(keys: "rmsep", koreanMode: false) == "근데")
        for typo in ["cna", "Cna", "thsid", "teh"] {
            check(context.replacement(keys: typo, koreanMode: false) == nil, typo)
            check(context.replacement(keys: typo, koreanMode: false, afterEnglish: true) == nil, typo)
        }
        check(context.replacement(keys: "cna", koreanMode: true) == nil) // 춤
        check(context.replacement(keys: "do", koreanMode: true) == nil) // 애
    }

    func openingPhrase() {
        let backspace = key(kVK_Delete)
        context.word = typed("do"); context.earlier = []
        context.onWordEnd(" ")
        context.word = typed("we")
        context.onWordEnd(" ")
        check(context.lastSwitch?.typed == "애 ㅈㄷ" && context.lastSwitch?.replaced == "do we")
        check(context.earlier.map(\.shown) == ["do", "we"])
        handle(.keyDown, backspace)
        check(context.earlier.map(\.shown) == ["애"] && context.word.shown == "ㅈㄷ" && context.word.keep)
        check(!context.rejected.contains("we", korean: true) && context.rejected.contains("do we", korean: true))
        context.rejected = Rejections()
        context.word = typed("do"); context.earlier = []
        context.onWordEnd(" ")
        context.reset("mouse click")
        context.word = typed("we")
        context.onWordEnd(" ")
        check(context.lastSwitch?.typed == "ㅈㄷ" && context.earlier.map(\.shown) == ["we"])
        context.word = typed("do"); context.earlier = []
        context.onWordEnd(" ")
        context.word = typed("wex")
        context.onBackspace(nil)
        context.onWordEnd("?")
        check(context.lastSwitch?.replaced == "do we", "edit within we")
        context.word = typed("do"); context.earlier = []
        context.onWordEnd(" ")
        context.onWordEnd(" ")
        context.word = typed("we")
        context.onWordEnd(" ")
        check(context.earlier.map(\.shown) == ["애", "", "we"])
        for separator in [",", ".", "?"] {
            context.word = typed("do"); context.earlier = []
            context.onWordEnd(separator)
            context.word = typed("we")
            context.onWordEnd(" ")
            check(context.earlier.map(\.shown) == ["애", "we"])
        }
        context.reset("test")
    }

    func ambiguousWords() {
        check(context.replacement(keys: "ans", koreanMode: false) == "문") // capitalized acronyms aren't words
        check(context.replacement(keys: "als", koreanMode: false) == "민")
        check(context.replacement(keys: "3tl", koreanMode: false) == "3시")
    }

    func vocabulary() {
        context.vocab = Vocab(); context.pendingWords = []
        for _ in 1...learnAfter {
            for typo in ["teh", "Teh", "waht", "cna", "thsid"] { context.notePending(typo) }
            context.countPendingWords()
        }
        check(context.vocab.learned.isEmpty && context.vocab.counts.isEmpty, "learned a typo")
        var saved = Vocab(learned: ["teh", "waht", "zunex"], counts: ["teh": 4, "zup2": 2])
        check(removeKnownTypos(from: &saved))
        check(saved.learned == ["zunex"] && saved.counts == ["zup2": 2])
        check(!removeKnownTypos(from: &saved))
        context.spellingCache["adn"] = ["and"]
        check(context.isEnglishTransposition("adn"))
        context.spellingCache["adn"] = nil
        context.notePending("waht")
        check(context.pendingWords.isEmpty) // a repeated transposition must not be learned
        for keys in ["jkj", "gq", "ss", "jj", "wq", "gd", "ssnotes", "ffmain", "qqclear", "qclear", "kkkkwhat", "lllcheck", "gljkjkqthere", "ejjk", "vjj", "glqclear"] { context.notePending(keys) }
        check(context.pendingWords.isEmpty, "\(context.pendingWords)") // vim, tmux and TUI keys aren't words, even glued to one
        for keys in ["zup", "lumzo", "qa", "nuvexo", "togglepanelview"] { context.notePending(keys) }
        check(context.pendingWords == ["zup", "lumzo", "qa", "nuvexo", "togglepanelview"], "\(context.pendingWords)")
        context.pendingWords = []
        context.notePending("fiels"); context.dropPendingWords("test"); context.countPendingWords()
        check(context.vocab.counts.isEmpty) // a typo fixed before Enter isn't counted
        check(context.isEnglish("local247") && !context.isEnglish("zup2"))
        check(context.replacement(keys: "local247", koreanMode: true) == "local247")
        check(context.replacement(keys: "zup2", koreanMode: true) == nil)
        for i in 1...learnAfter {
            check(!context.vocab.learned.contains("zup2"), "learned after \(i - 1)")
            context.notePending("zup2"); context.countPendingWords()
        }
        check(context.vocab.learned.contains("zup2") && context.vocab.counts.isEmpty)
        check(context.replacement(keys: "zup2", koreanMode: true) == "zup2") // learned word switches out of Korean
    }

    func rejectedCorrections() {
        let backspace = key(kVK_Delete)
        context.reset("test")
        context.word = typed("tha", english: true)
        context.onWordEnd(" ")
        handle(.keyDown, backspace)
        context.word.type("t")
        context.onWordEnd(" ")
        context.reset("test")
        context.word = typed("tha", english: true)
        context.onWordEnd(" ")
        check(context.lastSwitch == nil && context.earlier.last?.shown == "tha", "repeated a rejected correction")
        var history = Rejections()
        history.remember(("tha", "tha", "솜", false, false), now: 1)
        check(history.contains("tha", korean: false, now: 600))
        check(!history.contains("tha", korean: true, now: 600))
        check(!history.contains("tha", korean: false, now: 601))
    }

    func layoutConfirmation() {
        // A brief match followed by a reversion must not release the next word.
        var layout = LayoutCheck()
        check(layout.next(matchesTarget: false) == .select)
        check(layout.next(matchesTarget: true) == .wait)
        check(layout.next(matchesTarget: false) == .wait)
        check(layout.next(matchesTarget: false) == .wait)
        check(layout.next(matchesTarget: false) == .select)
        check(layout.next(matchesTarget: true) == .wait)
        check(layout.next(matchesTarget: true) == .wait)
        check(layout.next(matchesTarget: true) == .ready)
        var unavailable = LayoutCheck()
        for _ in 0..<3 {
            check(unavailable.next(matchesTarget: false) == .select)
            for _ in 0..<3 { check(unavailable.next(matchesTarget: false) == .wait) }
        }
        check(unavailable.next(matchesTarget: false) == .failed)
    }

    func staleTimeout() {
        let backspace = key(kVK_Delete)
        // A stale timeout must never cancel the next edit or release its buffered keys.
        let field = Focus(pid: 1, window: nil, field: "field" as CFString)
        let old = Retype(field), current = Retype(field)
        active = current
        current.held.append(backspace)
        old.finish(failed: true)
        check(active === current && current.held.count == 1)
        handle(.leftMouseDown, click)
        check(active == nil && context.lastSwitch == nil && context.earlier.isEmpty)
    }

    func manualSwitches() {
        check(switchShortcut(Int64(kVK_Space), .maskControl) == "ctrl+space")
        check(switchShortcut(Int64(kVK_Space), [.maskControl, .maskAlternate]) == "ctrl+option+space")
        check(switchShortcut(Int64(kVK_Space), [.maskCommand, .maskControl]) == nil)
        check(switchShortcut(Int64(kVK_ANSI_F), .maskControl) == nil)
        var sample = SourceTrace(source: englishID)
        sample.attempt = 1
        check(sample.changed(to: englishID, now: 0) == nil && sample.attempt == 1)
        check(sample.changed(to: koreanID, now: 0)?.contains("manual #1") == true)
        check(sample.attempt == nil && sample.changed(to: koreanID, now: 0) == nil)
        sample.automatic = (englishID, 1)
        check(sample.changed(to: englishID, now: 0)?.contains("hanswitch") == true)
        sample.automatic = (koreanID, 1)
        check(sample.changed(to: koreanID, now: 2)?.contains("external") == true)
    }
}

func test(policy: DetectionPolicy) {
    let checks = SelfChecks { message, file, line in preconditionFailure(message, file: file, line: line) }
    checks.prepare()
    context.policy = policy
    checks.composition()
    checks.basicDetection()
    checks.wordEditing()
    checks.apostrophes()
    checks.undo()
    checks.undoCancellation()
    checks.backspace()
    checks.languageRules()
    checks.openingPhrase()
    checks.ambiguousWords()
    checks.vocabulary()
    checks.rejectedCorrections()
    checks.layoutConfirmation()
    checks.staleTimeout()
    checks.manualSwitches()
    print("all tests passed")
}
