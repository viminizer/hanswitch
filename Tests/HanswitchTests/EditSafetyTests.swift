import AppKit
import XCTest
@testable import Hanswitch

final class EditSafetyTests: XCTestCase {
    private let original = Focus(pid: 1, window: nil, field: "original" as CFString)
    private let other = Focus(pid: 1, window: nil, field: "other" as CFString)

    override func tearDown() {
        active = nil
        canceledKeys.removeAll()
    }

    func testOnlyExactTextAtOriginalOffsetIsEligible() {
        let start = TextAnchor(focus: original, offset: 7)
        let end = TextAnchor(focus: original, offset: 10)
        XCTAssertTrue(start.matches("안녕 ", at: end) { range in
            XCTAssertEqual(range.location, 7)
            XCTAssertEqual(range.length, 3)
            return "안녕 "
        })
        XCTAssertFalse(start.matches("안녕 ", at: end) { _ in "안녕!" })
        XCTAssertFalse(start.matches("안녕 ", at: end) { _ in nil })
        for moved in [nil, TextAnchor(focus: original, offset: 11), TextAnchor(focus: other, offset: 10)] {
            XCTAssertFalse(start.matches("안녕 ", at: moved) { _ in
                XCTFail("Read after focus or caret changed")
                return "안녕 "
            })
        }
    }

    private func key(_ code: CGKeyCode, down: Bool) -> CGEvent {
        CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
    }

    func testQuickTapsAreReleasedInOrderBeforeClick() {
        let edit = Retype(original)
        active = edit
        XCTAssertFalse(interceptKey(key(49, down: false)))
        XCTAssertTrue(interceptKey(key(0, down: true)))
        XCTAssertTrue(interceptKey(key(1, down: true)))
        XCTAssertTrue(interceptKey(key(0, down: false)))
        XCTAssertTrue(interceptKey(key(1, down: false)))
        var events: [CGEvent] = []
        edit.drain(to: original) { events.append($0) }
        XCTAssertEqual(events.map(\.type), [.keyDown, .keyDown, .keyUp, .keyUp])
        XCTAssertEqual(events.map { $0.getIntegerValueField(.keyboardEventKeycode) }, [0, 1, 0, 1])
        edit.drain(to: original) { _ in XCTFail("Repeated delivery") }
    }

    func testCanceledPressDoesNotLeakIntoNewField() {
        let edit = Retype(original)
        active = edit
        XCTAssertTrue(interceptKey(key(0, down: true)))
        edit.drain(to: other) { _ in XCTFail("Replayed into another field") }
        active = nil
        XCTAssertTrue(interceptKey(key(0, down: false)))
        XCTAssertFalse(interceptKey(key(0, down: true)))
        XCTAssertFalse(interceptKey(key(0, down: false)))
    }
}

extension EditSafetyTests {
    func testRepeatOfPreviouslyDeliveredPressDoesNotOwnRelease() {
        let edit = Retype(original)
        active = edit
        let repeated = key(49, down: true)
        repeated.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        _ = interceptKey(repeated)
        edit.drain(to: nil) { _ in XCTFail("Canceled input") }
        active = nil
        XCTAssertFalse(interceptKey(key(49, down: false)))
    }
}

extension EditSafetyTests {
    func testClickFinishesOpenPressBeforeChangingFields() {
        let edit = Retype(original)
        active = edit
        XCTAssertTrue(interceptKey(key(1, down: true)))
        var delivered: [CGEventType] = []
        edit.drain(to: original, beforeClick: true) { delivered.append($0.type) }
        active = nil
        XCTAssertEqual(delivered, [.keyDown, .keyUp])
        XCTAssertTrue(interceptKey(key(1, down: false)))
    }
}
