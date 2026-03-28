import XCTest
@testable import SlotClip

@MainActor
final class UseCaseTests: XCTestCase {
    func testCopyToSlotStoresSelectionAndRestoresClipboard() async {
        let store = InMemorySlotStore()
        let snapshot = PasteboardSnapshot(items: [PasteboardItemSnapshot(dataByType: [.string: Data("seed".utf8)])])
        let clipboard = ClipboardClientSpy(changeCount: 4, snapshotValue: snapshot)
        let eventSimulator = EventSimulatorSpy()
        let permissionMonitor = PermissionMonitorSpy(isTrusted: true)

        eventSimulator.onCopy = {
            clipboard.stringValue = "Alpha Beta"
            clipboard.changeCount += 1
        }

        let useCase = CopyToSlotUseCase(
            slotStore: store,
            clipboard: clipboard,
            eventSimulator: eventSimulator,
            permissionMonitor: permissionMonitor,
            pollIntervalNanoseconds: 1_000_000,
            retryDelayNanoseconds: 4_000_000,
            timeoutNanoseconds: 10_000_000
        )

        let result = await useCase.execute(slotID: .two)

        XCTAssertEqual(result, .saved(slot: .two, preview: "Alpha Beta"))
        XCTAssertEqual(store.record(for: .two)?.content, "Alpha Beta")
        XCTAssertEqual(clipboard.restoredSnapshots, [snapshot])
    }

    func testCopyToSlotReturnsNoSelectionOnTimeout() async {
        let store = InMemorySlotStore()
        let snapshot = PasteboardSnapshot(items: [])
        let clipboard = ClipboardClientSpy(changeCount: 2, snapshotValue: snapshot)
        let useCase = CopyToSlotUseCase(
            slotStore: store,
            clipboard: clipboard,
            eventSimulator: EventSimulatorSpy(),
            permissionMonitor: PermissionMonitorSpy(isTrusted: true),
            pollIntervalNanoseconds: 1_000_000,
            retryDelayNanoseconds: 1_000_000,
            timeoutNanoseconds: 2_000_000
        )

        let result = await useCase.execute(slotID: .one)

        XCTAssertEqual(result, .noSelection(slot: .one))
        XCTAssertNil(store.record(for: .one))
        XCTAssertEqual(clipboard.restoredSnapshots, [snapshot])
    }

    func testCopyToSlotReturnsNoSelectionForNonTextPayload() async {
        let store = InMemorySlotStore()
        let snapshot = PasteboardSnapshot(items: [])
        let clipboard = ClipboardClientSpy(changeCount: 7, snapshotValue: snapshot)
        let eventSimulator = EventSimulatorSpy()

        eventSimulator.onCopy = {
            clipboard.changeCount += 1
            clipboard.stringValue = nil
        }

        let useCase = CopyToSlotUseCase(
            slotStore: store,
            clipboard: clipboard,
            eventSimulator: eventSimulator,
            permissionMonitor: PermissionMonitorSpy(isTrusted: true),
            pollIntervalNanoseconds: 1_000_000,
            retryDelayNanoseconds: 4_000_000,
            timeoutNanoseconds: 10_000_000
        )

        let result = await useCase.execute(slotID: .three)

        XCTAssertEqual(result, .noSelection(slot: .three))
        XCTAssertNil(store.record(for: .three))
        XCTAssertEqual(clipboard.restoredSnapshots, [snapshot])
    }

    func testCopyToSlotBlocksWhenPermissionIsMissing() async {
        let store = InMemorySlotStore()
        let clipboard = ClipboardClientSpy(changeCount: 1, snapshotValue: PasteboardSnapshot(items: []))
        let permissionMonitor = PermissionMonitorSpy(isTrusted: false)
        permissionMonitor.refreshedValue = false

        let useCase = CopyToSlotUseCase(
            slotStore: store,
            clipboard: clipboard,
            eventSimulator: EventSimulatorSpy(),
            permissionMonitor: permissionMonitor,
            pollIntervalNanoseconds: 1_000_000,
            retryDelayNanoseconds: 1_000_000,
            timeoutNanoseconds: 2_000_000
        )

        let result = await useCase.execute(slotID: .four)

        XCTAssertEqual(result, .permissionRequired(.copy))
        XCTAssertTrue(clipboard.restoredSnapshots.isEmpty)
    }

    func testPasteFromSlotWritesClipboardAndTriggersPaste() {
        let store = InMemorySlotStore()
        store.write(content: "Value", to: .three)

        let clipboard = ClipboardClientSpy(changeCount: 0, snapshotValue: PasteboardSnapshot(items: []))
        let eventSimulator = EventSimulatorSpy()
        let useCase = PasteFromSlotUseCase(
            slotStore: store,
            clipboard: clipboard,
            eventSimulator: eventSimulator,
            permissionMonitor: PermissionMonitorSpy(isTrusted: true)
        )

        let result = useCase.execute(slotID: .three)

        XCTAssertEqual(result, .pasted(slot: .three))
        XCTAssertEqual(clipboard.writtenStrings, ["Value"])
        XCTAssertEqual(eventSimulator.pasteCount, 1)
    }

    func testPasteFromSlotReturnsEmptySlotWhenNoValueExists() {
        let useCase = PasteFromSlotUseCase(
            slotStore: InMemorySlotStore(),
            clipboard: ClipboardClientSpy(changeCount: 0, snapshotValue: PasteboardSnapshot(items: [])),
            eventSimulator: EventSimulatorSpy(),
            permissionMonitor: PermissionMonitorSpy(isTrusted: true)
        )

        let result = useCase.execute(slotID: .one)

        XCTAssertEqual(result, .emptySlot(slot: .one))
    }

    func testCopyToSlotWaitsForPlainTextAfterClipboardChanges() async {
        let store = InMemorySlotStore()
        let snapshot = PasteboardSnapshot(items: [])
        let clipboard = ClipboardClientSpy(changeCount: 3, snapshotValue: snapshot)
        let eventSimulator = EventSimulatorSpy()

        eventSimulator.onCopy = {
            clipboard.changeCount += 1

            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000)
                clipboard.stringValue = "Browser Copy"
            }
        }

        let useCase = CopyToSlotUseCase(
            slotStore: store,
            clipboard: clipboard,
            eventSimulator: eventSimulator,
            permissionMonitor: PermissionMonitorSpy(isTrusted: true),
            pollIntervalNanoseconds: 1_000_000,
            retryDelayNanoseconds: 4_000_000,
            timeoutNanoseconds: 10_000_000
        )

        let result = await useCase.execute(slotID: .one)

        XCTAssertEqual(result, .saved(slot: .one, preview: "Browser Copy"))
        XCTAssertEqual(store.record(for: .one)?.content, "Browser Copy")
        XCTAssertEqual(clipboard.restoredSnapshots, [snapshot])
    }

    func testCopyToSlotRetriesOnceWhenClipboardDoesNotChangeImmediately() async {
        let store = InMemorySlotStore()
        let snapshot = PasteboardSnapshot(items: [])
        let clipboard = ClipboardClientSpy(changeCount: 5, snapshotValue: snapshot)
        let eventSimulator = EventSimulatorSpy()

        eventSimulator.onCopy = {
            if eventSimulator.copyCount == 2 {
                clipboard.stringValue = "Second Try"
                clipboard.changeCount += 1
            }
        }

        let useCase = CopyToSlotUseCase(
            slotStore: store,
            clipboard: clipboard,
            eventSimulator: eventSimulator,
            permissionMonitor: PermissionMonitorSpy(isTrusted: true),
            pollIntervalNanoseconds: 1_000_000,
            retryDelayNanoseconds: 2_000_000,
            timeoutNanoseconds: 10_000_000,
            maxAttempts: 3
        )

        let result = await useCase.execute(slotID: .four)

        XCTAssertEqual(result, .saved(slot: .four, preview: "Second Try"))
        XCTAssertEqual(eventSimulator.copyCount, 2)
        XCTAssertEqual(store.record(for: .four)?.content, "Second Try")
    }

    func testCopyToSlotRetriesUpToThirdAttemptWhenNeeded() async {
        let store = InMemorySlotStore()
        let snapshot = PasteboardSnapshot(items: [])
        let clipboard = ClipboardClientSpy(changeCount: 9, snapshotValue: snapshot)
        let eventSimulator = EventSimulatorSpy()

        eventSimulator.onCopy = {
            if eventSimulator.copyCount == 3 {
                clipboard.stringValue = "Third Try"
                clipboard.changeCount += 1
            }
        }

        let useCase = CopyToSlotUseCase(
            slotStore: store,
            clipboard: clipboard,
            eventSimulator: eventSimulator,
            permissionMonitor: PermissionMonitorSpy(isTrusted: true),
            pollIntervalNanoseconds: 1_000_000,
            retryDelayNanoseconds: 2_000_000,
            timeoutNanoseconds: 24_000_000,
            maxAttempts: 3
        )

        let result = await useCase.execute(slotID: .four)

        XCTAssertEqual(result, .saved(slot: .four, preview: "Third Try"))
        XCTAssertEqual(eventSimulator.copyCount, 3)
        XCTAssertEqual(store.record(for: .four)?.content, "Third Try")
    }
}

@MainActor
private final class ClipboardClientSpy: ClipboardClient {
    var changeCount: Int
    var stringValue: String?
    let snapshotValue: PasteboardSnapshot
    var restoredSnapshots: [PasteboardSnapshot] = []
    var writtenStrings: [String] = []

    init(changeCount: Int, snapshotValue: PasteboardSnapshot) {
        self.changeCount = changeCount
        self.snapshotValue = snapshotValue
    }

    func currentString() -> String? {
        stringValue
    }

    func snapshot() -> PasteboardSnapshot {
        snapshotValue
    }

    func restore(_ snapshot: PasteboardSnapshot) {
        restoredSnapshots.append(snapshot)
    }

    func write(string: String) {
        writtenStrings.append(string)
        stringValue = string
        changeCount += 1
    }
}

private final class EventSimulatorSpy: EventSimulator {
    var onCopy: (() -> Void)?
    var copyCount = 0
    var pasteCount = 0

    func simulateCopy() throws {
        copyCount += 1
        onCopy?()
    }

    func simulatePaste() throws {
        pasteCount += 1
    }
}

@MainActor
private final class PermissionMonitorSpy: PermissionMonitor {
    var isTrusted: Bool
    var refreshedValue: Bool?

    init(isTrusted: Bool) {
        self.isTrusted = isTrusted
    }

    func refresh(promptIfNeeded: Bool) -> Bool {
        let resolved = refreshedValue ?? isTrusted
        isTrusted = resolved
        return resolved
    }

    func openSystemSettings() {}
}
