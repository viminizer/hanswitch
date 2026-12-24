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
        let id = currentSourceID()
        trace = SourceTrace(source: id == englishID ? koreanID : englishID)
        trace.attempt = 1
        handle(.keyDown, checks.key(0))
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
