import AppKit
import XCTest
import HanswitchCore
@testable import Hanswitch

final class KittyReplayTests: XCTestCase {
    private let field = Focus(pid: 1, window: "one" as CFString, field: "kitty" as CFString)
    private let letters = [5, 40, 17, 35, 2, 16] // gktpdy

    override func setUp() {
        SelfChecks { message, file, line in XCTFail(message, file: file, line: line) }.prepare()
    }

    override func tearDown() {
        wordAnchor = nil
        previousAnchor = nil
        undoAnchor = nil
        canceledKeys.removeAll()
    }

    private func key(_ code: Int, down: Bool = true, flags: CGEventFlags = []) -> CGEvent {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)!
        event.flags = flags
        return event
    }

    private func enqueue(_ codes: [Int], into edit: Retype) {
        for code in codes {
            XCTAssertTrue(edit.hold(key(code)))
            XCTAssertTrue(edit.hold(key(code, down: false)))
        }
    }

    func testOverlappingSecondWordIsDeliveredAsHangulBeforeSpace() {
        let anchor = TextAnchor(focus: field, offset: 0, kittyPlaceholder: true)
        let edit = Retype(field, followUp: anchor)
        enqueue(letters + [49], into: edit)
        var received = "안녕 "
        let plan = edit.replayPlan(expired: false)
        context.policy = .assisted
        XCTAssertNil(context.replacement(keys: "gktpdy", koreanMode: true, afterKorean: true))
        XCTAssertFalse(edit.commitFollowUp(plan, at: nil) { _ in XCTFail("Focus lost") })
        XCTAssertTrue(edit.commitFollowUp(plan, at: anchor) { received += $0 })
        XCTAssertEqual(context.earlier.last?.shown, "하세요")
        XCTAssertNil(context.lastSwitch)
        XCTAssertTrue(edit.held.isEmpty)
        edit.drain(to: field) { event in
            if event.type == .keyDown {
                let code = event.getIntegerValueField(.keyboardEventKeycode)
                received.append(letterForKeyCode[code] ?? " ")
            }
        }
        XCTAssertEqual(received, "안녕 하세요 ")
    }
}

extension KittyReplayTests {
    func testWaitForCompleteWordButNeverHoldIndefinitely() {
        let edit = Retype(field)
        enqueue([5], into: edit)
        XCTAssertEqual(KittyReplay.plan(edit.held, expired: false), .pending)
        XCTAssertEqual(KittyReplay.plan(edit.held, expired: true), .passThrough)
        enqueue(Array(letters.dropFirst()), into: edit)
        XCTAssertEqual(KittyReplay.plan(edit.held, expired: true), .passThrough)
        enqueue([49], into: edit)
        XCTAssertEqual(KittyReplay.plan(edit.held, expired: false),
                       .word(keys: "gktpdy", text: "하세요 ", eventCount: 13))
    }

    func testUndoAndEditedOrModifiedInputStayInOriginalQueue() {
        for event in [key(51), key(36), key(49, flags: .maskControl), key(49, flags: .maskShift),
                      key(0, flags: .maskAlphaShift), key(0, flags: .maskCommand), key(0, flags: .maskAlternate)] {
            XCTAssertEqual(KittyReplay.plan([event], expired: false), .passThrough)
            let edit = Retype(field)
            enqueue(letters, into: edit)
            XCTAssertTrue(edit.hold(event))
            XCTAssertEqual(KittyReplay.plan(edit.held, expired: false), .passThrough)
        }
    }

    func testReleaseAcrossSeparatorAndNextWordAreNotDuplicated() {
        let edit = Retype(field)
        enqueue(Array(letters.dropLast()), into: edit)
        XCTAssertTrue(edit.hold(key(16)))
        XCTAssertTrue(edit.hold(key(49)))
        XCTAssertTrue(edit.hold(key(16, down: false)))
        XCTAssertTrue(edit.hold(key(49, down: false)))
        enqueue([16], into: edit)
        guard case let .word(_, text, count) = KittyReplay.plan(edit.held, expired: false)
            else { return XCTFail("Missing composed word") }
        XCTAssertEqual(text, "하세요 ")
        edit.consumeEvents(count)
        XCTAssertEqual(edit.held.map { $0.getIntegerValueField(.keyboardEventKeycode) }, [16, 16])
        XCTAssertEqual(edit.held.map(\.type), [.keyDown, .keyUp])
    }

    func testPhysicalReleaseAfterCommitIsConsumedJustOnce() {
        let edit = Retype(field)
        defer { canceledKeys.removeAll() }
        enqueue(Array(letters.dropLast()), into: edit)
        XCTAssertTrue(edit.hold(key(16)))
        edit.consumeEvents(edit.held.count)
        XCTAssertTrue(interceptKey(key(16, down: false)))
        XCTAssertFalse(interceptKey(key(16)))
        XCTAssertFalse(interceptKey(key(16, down: false)))
    }

    func testShiftedConsonantAndPunctuation() {
        let edit = Retype(field)
        XCTAssertTrue(edit.hold(key(14, flags: .maskShift)))
        XCTAssertTrue(edit.hold(key(14, down: false)))
        enqueue([4,5,40,1,47], into: edit)
        XCTAssertEqual(KittyReplay.plan(edit.held, expired: false),
                       .word(keys: "Ehgks", text: "또한.", eventCount: 11))
    }
}

extension KittyReplayTests {
    func testMultipleOverlappingWordsPreserveOrderAndBackspace() {
        let anchor = TextAnchor(focus: field, offset: 0, kittyPlaceholder: true)
        let edit = Retype(field, followUp: anchor)
        var text = ""
        for _ in 0..<2 { enqueue(letters + [49], into: edit) }
        for _ in 0..<2 {
            let plan = edit.replayPlan(expired: false)
            XCTAssertTrue(edit.commitFollowUp(plan, at: anchor) { text += $0 })
        }
        XCTAssertEqual(text, "하세요 하세요 ")
        XCTAssertTrue(edit.held.isEmpty)
        context.onBackspace(nil)
        context.onBackspace(nil)
        XCTAssertEqual(context.word.shown, "하세")
    }

    func testUntargetedReplayStillUsesPhysicalEvents() {
        let edit = Retype(field)
        enqueue(letters + [49], into: edit)
        XCTAssertEqual(edit.replayPlan(expired: false), .passThrough)
        XCTAssertEqual(edit.held.count, 14)
    }

    func testPauseDoesNotCommitAnUnfinishedSyllable() {
        let edit = Retype(field)
        enqueue([15, 40], into: edit)
        XCTAssertEqual(KittyReplay.plan(edit.held, expired: true), .passThrough)
        enqueue([1, 49], into: edit)
        XCTAssertEqual(KittyReplay.plan(edit.held, expired: false),
                       .word(keys: "rks", text: "간 ", eventCount: 7))
    }
}
