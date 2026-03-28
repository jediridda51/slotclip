import XCTest
@testable import SlotClip

final class MenuViewDataBuilderTests: XCTestCase {
    func testBuilderCreatesTruncatedPreviewAndStableOrdering() {
        let builder = SlotMenuViewDataBuilder(previewFormatter: SlotPreviewFormatter(maxLength: 10))
        let records: [SlotID: SlotRecord] = [
            .four: SlotRecord(id: .four, content: "1234567890123", updatedAt: .distantPast),
            .one: SlotRecord(id: .one, content: "Primary", updatedAt: .distantPast),
        ]

        let items = builder.build(records: records, isAccessibilityGranted: true)

        XCTAssertEqual(items.map(\.slotID), [.one, .two, .three, .four])
        XCTAssertEqual(items[0].previewTitle, "Slot 1: Primary")
        XCTAssertEqual(items[3].previewTitle, "Slot 4: 123456789…")
    }

    func testBuilderDisablesPasteWhenAccessibilityIsMissingAndRepresentsEmptySlots() {
        let builder = SlotMenuViewDataBuilder(previewFormatter: SlotPreviewFormatter(maxLength: 12))
        let record = SlotRecord(id: .two, content: "Available", updatedAt: .distantPast)

        let items = builder.build(records: [.two: record], isAccessibilityGranted: false)

        XCTAssertEqual(items[0].previewTitle, "Slot 1: —")
        XCTAssertFalse(items[1].isPasteEnabled)
        XCTAssertTrue(items[1].isClearEnabled)
        XCTAssertEqual(items[1].clearTitle, "Clear Slot 2")
    }

    func testQuickActionBuilderCreatesStableOrderingAndTruncatedPreviews() {
        let builder = QuickActionViewDataBuilder(previewFormatter: SlotPreviewFormatter(maxLength: 10))
        let records: [SlotID: SlotRecord] = [
            .three: SlotRecord(id: .three, content: "1234567890123", updatedAt: .distantPast),
            .one: SlotRecord(id: .one, content: "Headline", updatedAt: .distantPast),
        ]

        let items = builder.build(records: records)

        XCTAssertEqual(items.map(\.slotID), [.one, .two, .three, .four])
        XCTAssertEqual(items[0].preview, "Headline")
        XCTAssertEqual(items[1].preview, "—")
        XCTAssertEqual(items[2].preview, "123456789…")
        XCTAssertFalse(items[1].isFilled)
    }
}
