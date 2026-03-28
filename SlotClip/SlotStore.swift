import Combine
import Foundation

@MainActor
protocol SlotStore: AnyObject {
    var records: [SlotID: SlotRecord] { get }
    func orderedRecords() -> [SlotRecord?]
    func record(for slotID: SlotID) -> SlotRecord?
    @discardableResult
    func write(content: String, to slotID: SlotID) -> SlotRecord
    func clear(_ slotID: SlotID)
    func clearAll()
}

@MainActor
final class InMemorySlotStore: ObservableObject, SlotStore {
    @Published private(set) var records: [SlotID: SlotRecord] = [:]

    private let now: () -> Date

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    func orderedRecords() -> [SlotRecord?] {
        SlotID.allCases.map { records[$0] }
    }

    func record(for slotID: SlotID) -> SlotRecord? {
        records[slotID]
    }

    @discardableResult
    func write(content: String, to slotID: SlotID) -> SlotRecord {
        let record = SlotRecord(id: slotID, content: content, updatedAt: now())
        records[slotID] = record
        return record
    }

    func clear(_ slotID: SlotID) {
        records.removeValue(forKey: slotID)
    }

    func clearAll() {
        records.removeAll()
    }
}
