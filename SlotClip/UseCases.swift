import Foundation

@MainActor
final class CopyToSlotUseCase {
    private let slotStore: SlotStore
    private let clipboard: ClipboardClient
    private let eventSimulator: EventSimulator
    private let permissionMonitor: PermissionMonitor
    private let previewFormatter: SlotPreviewFormatter
    private let pollIntervalNanoseconds: UInt64
    private let retryDelayNanoseconds: UInt64
    private let timeoutNanoseconds: UInt64
    private let maxAttempts: Int

    init(
        slotStore: SlotStore,
        clipboard: ClipboardClient,
        eventSimulator: EventSimulator,
        permissionMonitor: PermissionMonitor,
        previewFormatter: SlotPreviewFormatter = SlotPreviewFormatter(maxLength: AppDesign.Preview.hudMaxLength),
        pollIntervalNanoseconds: UInt64 = AppDesign.Timing.clipboardPollIntervalNanoseconds,
        retryDelayNanoseconds: UInt64 = AppDesign.Timing.copyRetryDelayNanoseconds,
        timeoutNanoseconds: UInt64 = AppDesign.Timing.copyTimeoutNanoseconds,
        maxAttempts: Int = AppDesign.Timing.copyMaxAttempts
    ) {
        self.slotStore = slotStore
        self.clipboard = clipboard
        self.eventSimulator = eventSimulator
        self.permissionMonitor = permissionMonitor
        self.previewFormatter = previewFormatter
        self.pollIntervalNanoseconds = pollIntervalNanoseconds
        self.retryDelayNanoseconds = retryDelayNanoseconds
        self.timeoutNanoseconds = timeoutNanoseconds
        self.maxAttempts = max(1, maxAttempts)
    }

    func execute(slotID: SlotID) async -> SlotActionResult {
        guard permissionMonitor.isTrusted || permissionMonitor.refresh(promptIfNeeded: false) else {
            return .permissionRequired(.copy)
        }

        let snapshot = clipboard.snapshot()
        defer {
            clipboard.restore(snapshot)
        }

        let initialChangeCount = clipboard.changeCount

        do {
            try eventSimulator.simulateCopy()
        } catch {
            return .failure(message: "Copy failed")
        }

        let start = DispatchTime.now().uptimeNanoseconds
        let deadline = start + timeoutNanoseconds
        var attemptCount = 1
        var nextRetryDeadline = start + retryDelayNanoseconds

        while DispatchTime.now().uptimeNanoseconds < deadline {
            let currentChangeCount = clipboard.changeCount

            if currentChangeCount != initialChangeCount,
               let content = clipboard.currentString() {
                let record = slotStore.write(content: content, to: slotID)
                return .saved(slot: slotID, preview: previewFormatter.preview(for: record.content))
            }

            let now = DispatchTime.now().uptimeNanoseconds
            if currentChangeCount == initialChangeCount,
               attemptCount < maxAttempts,
               now >= nextRetryDeadline {
                do {
                    try eventSimulator.simulateCopy()
                    attemptCount += 1
                    nextRetryDeadline = now + retryDelayNanoseconds
                } catch {
                    return .failure(message: "Copy failed")
                }
            }

            try? await Task.sleep(nanoseconds: pollIntervalNanoseconds)
        }

        return .noSelection(slot: slotID)
    }
}

@MainActor
final class PasteFromSlotUseCase {
    private let slotStore: SlotStore
    private let clipboard: ClipboardClient
    private let eventSimulator: EventSimulator
    private let permissionMonitor: PermissionMonitor
    private let preparationDelayMicroseconds: useconds_t

    init(
        slotStore: SlotStore,
        clipboard: ClipboardClient,
        eventSimulator: EventSimulator,
        permissionMonitor: PermissionMonitor,
        preparationDelayMicroseconds: useconds_t = AppDesign.Timing.pastePreparationDelayMicroseconds
    ) {
        self.slotStore = slotStore
        self.clipboard = clipboard
        self.eventSimulator = eventSimulator
        self.permissionMonitor = permissionMonitor
        self.preparationDelayMicroseconds = preparationDelayMicroseconds
    }

    func execute(slotID: SlotID) -> SlotActionResult {
        guard permissionMonitor.isTrusted || permissionMonitor.refresh(promptIfNeeded: false) else {
            return .permissionRequired(.paste)
        }

        guard let record = slotStore.record(for: slotID) else {
            return .emptySlot(slot: slotID)
        }

        clipboard.write(string: record.content)
        usleep(preparationDelayMicroseconds)

        do {
            try eventSimulator.simulatePaste()
            return .pasted(slot: slotID)
        } catch {
            return .failure(message: "Paste failed")
        }
    }
}
