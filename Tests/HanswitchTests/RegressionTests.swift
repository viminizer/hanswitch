import XCTest
@testable import Hanswitch

final class RegressionTests: XCTestCase {
    let checks = SelfChecks { message, file, line in XCTFail(message, file: file, line: line) }

    override func setUp() {
        checks.prepare()
    }

    func testComposition() { checks.composition() }
    func testBasicDetection() { checks.basicDetection() }
    func testWordEditing() { checks.wordEditing() }
    func testApostrophes() { checks.apostrophes() }
    func testUndo() { checks.undo() }
    func testUndoCancellation() { checks.undoCancellation() }
    func testBackspace() { checks.backspace() }
    func testLanguageRules() { checks.languageRules() }
    func testOpeningPhrase() { checks.openingPhrase() }
    func testAmbiguousWords() { checks.ambiguousWords() }
    func testVocabulary() { checks.vocabulary() }
    func testRejectedCorrections() { checks.rejectedCorrections() }
    func testLayoutConfirmation() { checks.layoutConfirmation() }
    func testStaleTimeout() { checks.staleTimeout() }
    func testFirstKeySeesSwitchBeforeDelayedNotification() {
        let original = trace
        defer { trace = original }
        let id = koreanID
        trace = SourceTrace(source: englishID)
        trace.attempt = 1
        handle(.keyDown, checks.key(0), id: id)
        XCTAssertEqual(trace.source, id)
        XCTAssertNil(trace.attempt)
        XCTAssertEqual(context.manualLayout, id == koreanID)
    }

    func testAssistedUndoAndRetype() {
        context.policy = .assisted
        context.word = checks.typed("waht")
        context.onWordEnd(" ")
        XCTAssertEqual(context.lastSwitch?.replaced, "waht")
        handle(.keyDown, checks.key(51))
        XCTAssertEqual(context.word.shown, "ㅈ못")
        context.reset("new word")
        context.word = checks.typed("waht")
        context.onWordEnd(" ")
        XCTAssertNil(context.lastSwitch)
        XCTAssertEqual(context.earlier.last?.shown, "ㅈ못")
    }

    func testManualSwitches() { checks.manualSwitches() }
}

extension RegressionTests {
    func testNavigationDropsUnsubmittedVocabulary() {
        for key in [48, 53] {
            context.pendingWords = ["lumzo"]
            handle(.keyDown, checks.key(key))
            context.onEnter()
            XCTAssertNil(context.vocab.counts["lumzo"])
        }
    }

    func testExternalLayoutChangeClearsStaleState() {
        let saved = trace
        defer { trace = saved }
        trace = SourceTrace(source: englishID)
        context.pendingWords = ["lumzo"]
        context.word = checks.typed("dk", english: true)
        context.lastSwitch = ("tha", "tha", "솜", false, false)
        observeSource(koreanID)
        XCTAssertTrue(context.word.isEmpty)
        XCTAssertTrue(context.pendingWords.isEmpty)
        XCTAssertNil(context.lastSwitch)
    }

    func testManualSwitchAlreadyVisibleAtShortcut() {
        let saved = trace
        defer { trace = saved }
        let id = koreanID
        trace = SourceTrace(source: englishID)
        let space = checks.key(49)
        space.flags = .maskControl
        handle(.keyDown, space, id: id)
        XCTAssertEqual(context.manualLayout, id == koreanID)
        XCTAssertNil(trace.attempt)
    }
}

extension RegressionTests {
    func testUnsupportedLayoutsAndMixedWordsPassThrough() {
        let saved = trace
        defer { trace = saved }
        for id in ["com.apple.keylayout.Dvorak", "com.apple.inputmethod.Korean.3SetKorean"] {
            trackKey(checks.key(0), id: id)
            XCTAssertTrue(context.word.isEmpty)
        }
        trackKey(checks.key(49), id: englishID)
        trackKey(checks.key(2), id: englishID)
        trackKey(checks.key(40), id: englishID)
        trackKey(checks.key(1), id: koreanID)
        trackKey(checks.key(1), id: koreanID)
        XCTAssertTrue(context.word.isEmpty)
        trackKey(checks.key(49), id: koreanID)
        trackKey(checks.key(0), id: koreanID)
        XCTAssertEqual(context.word.keys, "a")
    }

    func testBackspaceIntoDifferentLayoutSkipsRestOfWord() {
        let saved = trace
        defer { trace = saved }
        trace = SourceTrace(source: englishID)
        context.earlier = [checks.typed("dkssud")]
        trackKey(checks.key(51), id: englishID)
        trackKey(checks.key(0), id: englishID)
        XCTAssertTrue(context.word.isEmpty)
        XCTAssertTrue(context.skipUntilBoundary)
        trackKey(checks.key(49), id: englishID)
        trackKey(checks.key(0), id: englishID)
        XCTAssertEqual(context.word.shown, "a")
    }
}

extension RegressionTests {
    func testImmediateUndoKeepsRestoredWordWhileLayoutIsChanging() {
        let saved = trace
        defer { trace = saved }
        trace = SourceTrace(source: koreanID)
        context.word = checks.typed("tha", english: true)
        context.onWordEnd(" ")
        trackKey(checks.key(51), id: koreanID)
        XCTAssertEqual(context.word.shown, "tha")
        XCTAssertTrue(context.word.keep)
        XCTAssertFalse(context.skipUntilBoundary)
    }

    func testUnsupportedInputDoesNotExposeSuffixAfterReturningToABC() {
        let saved = trace
        defer { trace = saved }
        trace = SourceTrace(source: englishID)
        trackKey(checks.key(0), id: englishID)
        trackKey(checks.key(1), id: "other")
        trackKey(checks.key(2), id: englishID)
        XCTAssertTrue(context.word.isEmpty)
    }
}
