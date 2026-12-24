import XCTest
@testable import HanswitchCore

final class TypingContextTests: XCTestCase {
    private func makeContext() -> TypingContext {
        TypingContext(isWord: { word, language in
            language == "en" ? ["hello", "that", "we"].contains(word) : ["안녕", "솜", "애"].contains(word)
        }, suggestions: { $0 == "tha" ? ["that"] : [] })
    }

    func testKoreanEditAndUndoUseDisplayedCharacterCounts() throws {
        let context = makeContext()
        var edits: [Edit] = []
        context.onEdit = { edits.append($0) }
        context.word = Word(typing: "dkssud", english: true)
        context.onWordEnd("!")
        let change = try XCTUnwrap(context.lastSwitch)
        XCTAssertEqual(edits.count, 1)
        XCTAssertEqual(edits.first?.eraseCount, 7)
        XCTAssertEqual(edits.first?.original, "dkssud!")
        XCTAssertEqual(edits.first?.text, "안녕")
        XCTAssertEqual(edits.first?.end, "!")
        XCTAssertEqual(edits.first?.toKorean, true)
        context.onBackspace(change)
        XCTAssertEqual(edits.count, 2)
        XCTAssertEqual(edits.last?.eraseCount, 2)
        XCTAssertEqual(edits.last?.original, "안녕")
        XCTAssertEqual(edits.last?.text, "dkssud")
        XCTAssertEqual(edits.last?.end, "")
        XCTAssertEqual(edits.last?.toKorean, false)
        XCTAssertEqual(edits.last?.undoing?.typed, change.typed)
    }

    func testEnglishEditErasesComposedTextAndSeparator() {
        let context = makeContext()
        var result: Edit?
        context.onEdit = { result = $0 }
        context.word = Word(typing: "hello")
        context.onWordEnd(" ")
        XCTAssertEqual(result?.eraseCount, "ㅗ디ㅣㅐ ".count)
        XCTAssertEqual(result?.toKorean, false)
        XCTAssertEqual(result?.text, "hello")
    }

    func testEnglishContextOnlyAppliesOnCurrentLine() {
        let context = makeContext()
        context.word = Word(typing: "hello", english: true)
        context.onWordEnd(" ")
        context.word = Word(typing: "tha", english: true)
        context.onWordEnd(" ")
        XCTAssertNil(context.lastSwitch)
        context.onEnter()
        context.word = Word(typing: "tha", english: true)
        context.onWordEnd(" ")
        XCTAssertEqual(context.lastSwitch?.replaced, "솜")
    }

    func testEnterDoesNotRetypeOrSaveAnUnsentWord() {
        let context = makeContext()
        context.onEdit = { _ in XCTFail("Retyped on Enter") }
        context.saveVocabulary = { _ in XCTFail("Unexpected vocabulary write") }
        context.notePending("lumzo")
        context.dropPendingWords("cursor moved")
        context.word = Word(typing: "dkssud", english: true)
        context.onEnter()
        XCTAssertTrue(context.word.isEmpty)
        XCTAssertTrue(context.vocab.counts.isEmpty)
    }

    func testRepeatedWordDoesNotRestartCounterAfterLearning() {
        let context = makeContext()
        context.pendingWords = Array(repeating: "lumzo", count: learnAfter + 1)
        context.countPendingWords()
        XCTAssertTrue(context.vocab.learned.contains("lumzo"))
        XCTAssertNil(context.vocab.counts["lumzo"])
    }

    func testReopenedKoreanWordDeletesCommittedSyllables() {
        let context = makeContext()
        context.word = Word(typing: "dkssud")
        context.onWordEnd(" ")
        context.onBackspace(nil)
        context.onBackspace(nil)
        XCTAssertEqual(context.word.shown, "안")
    }

    func testVocabularyIsIsolatedAndSavedOnlyOnEnter() throws {
        let context = makeContext()
        var saved: [Vocab] = []
        context.saveVocabulary = { saved.append($0) }
        for _ in 0..<learnAfter { context.notePending("lumzo") }
        XCTAssertTrue(saved.isEmpty)
        context.onEnter()
        XCTAssertEqual(saved.count, 1)
        let data = try JSONEncoder().encode(XCTUnwrap(saved.first))
        let restored = try JSONDecoder().decode(Vocab.self, from: data)
        XCTAssertTrue(restored.learned.contains("lumzo"))
        XCTAssertNil(restored.counts["lumzo"])
        XCTAssertFalse(makeContext().isEnglish("lumzo"))
    }
}
