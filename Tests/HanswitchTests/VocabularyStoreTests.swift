import XCTest
@testable import Hanswitch

final class VocabularyStoreTests: XCTestCase {
    func testUnreadableDataIsPreserved() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let partial = Data("{".utf8)
        try partial.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertNil(loadVocabulary(url))
        XCTAssertEqual(try Data(contentsOf: url), partial)
    }

    func testMissingFileStartsEmpty() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let vocab = try XCTUnwrap(loadVocabulary(url))
        XCTAssertTrue(vocab.learned.isEmpty)
        XCTAssertTrue(vocab.counts.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
