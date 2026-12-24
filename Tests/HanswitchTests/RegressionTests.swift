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
    func testManualSwitches() { checks.manualSwitches() }
}
