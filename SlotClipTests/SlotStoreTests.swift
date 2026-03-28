import XCTest
@testable import SlotClip

@MainActor
final class SlotStoreTests: XCTestCase {
    func testWriteOverwriteAndReadUseLatestTimestamp() {
        var now = Date(timeIntervalSince1970: 100)
        let store = InMemorySlotStore(now: { now })

        let first = store.write(content: "First", to: .one)
        now = Date(timeIntervalSince1970: 200)
        let second = store.write(content: "Second", to: .one)

        XCTAssertEqual(first.id, .one)
        XCTAssertEqual(second.content, "Second")
        XCTAssertEqual(store.record(for: .one), second)
        XCTAssertNotEqual(first.updatedAt, second.updatedAt)
    }

    func testOrderedRecordsFollowSlotSequence() {
        let store = InMemorySlotStore()
        store.write(content: "Three", to: .three)
        store.write(content: "One", to: .one)

        let ordered = store.orderedRecords()

        XCTAssertEqual(ordered.count, 4)
        XCTAssertEqual(ordered[0]?.content, "One")
        XCTAssertNil(ordered[1])
        XCTAssertEqual(ordered[2]?.content, "Three")
        XCTAssertNil(ordered[3])
    }

    func testClearAndClearAllRemoveStoredSlots() {
        let store = InMemorySlotStore()
        store.write(content: "One", to: .one)
        store.write(content: "Two", to: .two)

        store.clear(.one)
        XCTAssertNil(store.record(for: .one))
        XCTAssertEqual(store.record(for: .two)?.content, "Two")

        store.clearAll()
        XCTAssertTrue(store.records.isEmpty)
    }

    func testPreviewFormatterCompactsWhitespaceAndTruncates() {
        let formatter = SlotPreviewFormatter(maxLength: 10)

        XCTAssertEqual(formatter.preview(for: "  a\nb\tc  "), "a b c")
        XCTAssertEqual(formatter.preview(for: "1234567890123"), "123456789…")
    }
}
