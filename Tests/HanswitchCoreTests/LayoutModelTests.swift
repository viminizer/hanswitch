import XCTest
@testable import HanswitchCore

final class LayoutModelTests: XCTestCase {
    private func makeEngine(_ policy: DetectionPolicy) -> TypingContext {
        let engine = TypingContext(isWord: { word, lang in
            lang == "ko" ? ["민", "춤", "안녕"].contains(word) : ["hello", "rod", "ldldl"].contains(word)
        }, suggestions: { _ in [] })
        engine.policy = policy
        return engine
    }

    func testScoresMatchPythonAndUnsupportedKeysUseRules() throws {
        let model = try XCTUnwrap(LayoutModel.bundled)
        XCTAssertEqual(try XCTUnwrap(model.koreanScore("dkssud")), 0.99886512, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(model.koreanScore("hello")), 0.00014569, accuracy: 0.000001)
        XCTAssertNil(model.koreanScore("don't"))
        XCTAssertNil(model.koreanScore("3tl"))
        XCTAssertNil(model.koreanScore(String(repeating: "a", count: 41)))
        XCTAssertEqual(makeEngine(.assisted).replacement(keys: "3tl", koreanMode: false), "3시")
    }

    func testManualPreferenceAppliesToFirstWordOnly() {
        let engine = makeEngine(.assisted)
        engine.manualLayout = false
        engine.word = Word(typing: "als", english: true)
        engine.onWordEnd(" ")
        XCTAssertNil(engine.lastSwitch)
        XCTAssertNil(engine.manualLayout)
        engine.reset("test")
        XCTAssertEqual(engine.replacement(keys: "als", koreanMode: false), "민")
        XCTAssertEqual(engine.replacement(keys: "dkssud", koreanMode: false, manual: true), "안녕")
        engine.manualLayout = true
        engine.reset("focus changed")
        XCTAssertNil(engine.manualLayout)
    }

    func testShadowNeverChangesRules() {
        for (keys, korean, manual) in [
            ("suv", false, true), ("waht", true, false),
            ("rodldldl", true, true), ("als", false, true)
        ] {
            let original = makeEngine(.rules).replacement(keys: keys, koreanMode: korean, manual: manual)
            XCTAssertEqual(makeEngine(.shadow).replacement(keys: keys, koreanMode: korean, manual: manual), original)
            XCTAssertNotEqual(makeEngine(.assisted).replacement(keys: keys, koreanMode: korean, manual: manual), original)
        }
    }

    func testLearnedWordsAndRecentUndoTakePriority() {
        let engine = makeEngine(.assisted)
        XCTAssertNil(engine.replacement(keys: "rodldldl", koreanMode: true))
        engine.vocab.learned.insert("rodldldl")
        XCTAssertEqual(engine.replacement(keys: "rodldldl", koreanMode: true), "rodldldl")
        engine.rejected.remember(("waht", "ㅈ못", "waht", true, false))
        engine.word = Word(typing: "waht")
        engine.onWordEnd(" ")
        XCTAssertNil(engine.lastSwitch)
        XCTAssertEqual(engine.earlier.last?.shown, "ㅈ못")
    }

    func testTypoProtectionDoesNotOverrideRealKorean() {
        let engine = makeEngine(.assisted)
        XCTAssertEqual(engine.replacement(keys: "waht", koreanMode: true), "waht")
        XCTAssertNil(engine.replacement(keys: "cna", koreanMode: true))
        XCTAssertNil(engine.replacement(keys: "suv", koreanMode: false))
        XCTAssertEqual(engine.replacement(keys: "spq", koreanMode: false), "넵")
    }
}

extension LayoutModelTests {
    func testIncompleteKoreanAfterKoreanDoesNotTriggerEnglishTypoRecovery() {
        let engine = makeEngine(.assisted)
        var edits: [Edit] = []
        engine.onEdit = { edits.append($0) }
        engine.word = Word(typing: "dkssud")
        engine.onWordEnd(" ")
        engine.onWordEnd(" ")
        engine.word = Word(typing: "teh")
        engine.onWordEnd(" ")
        XCTAssertTrue(edits.isEmpty)
        XCTAssertNil(engine.lastSwitch)
        engine.word = Word(typing: "hello")
        engine.onWordEnd(" ")
        XCTAssertEqual(edits.map(\.text), ["hello"])
    }

    func testManualKoreanChoiceOutweighsEnglishTypoRecovery() {
        let engine = makeEngine(.assisted)
        XCTAssertEqual(makeEngine(.shadow).replacement(keys: "waht", koreanMode: true, manual: true),
                       makeEngine(.rules).replacement(keys: "waht", koreanMode: true, manual: true))
        engine.manualLayout = true
        engine.word = Word(typing: "waht")
        engine.onWordEnd(" ")
        XCTAssertNil(engine.lastSwitch)
        XCTAssertNil(engine.manualLayout)
        engine.reset("enter")
        XCTAssertEqual(engine.replacement(keys: "waht", koreanMode: true), "waht")
    }
}
