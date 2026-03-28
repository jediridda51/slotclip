import AppKit
import ApplicationServices
import Carbon
import Combine
import Foundation

struct PasteboardItemSnapshot: Equatable {
    let dataByType: [NSPasteboard.PasteboardType: Data]
}

struct PasteboardSnapshot: Equatable {
    let items: [PasteboardItemSnapshot]
}

@MainActor
protocol ClipboardClient {
    var changeCount: Int { get }
    func currentString() -> String?
    func snapshot() -> PasteboardSnapshot
    func restore(_ snapshot: PasteboardSnapshot)
    func write(string: String)
}

@MainActor
final class SystemClipboardClient: ClipboardClient {
    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    var changeCount: Int {
        pasteboard.changeCount
    }

    func currentString() -> String? {
        pasteboard.string(forType: .string)
    }

    func snapshot() -> PasteboardSnapshot {
        let items: [PasteboardItemSnapshot] = pasteboard.pasteboardItems?.map { item in
            let dataByType = item.types.reduce(into: [NSPasteboard.PasteboardType: Data]()) { partialResult, type in
                if let data = item.data(forType: type) {
                    partialResult[type] = data
                }
            }

            return PasteboardItemSnapshot(dataByType: dataByType)
        } ?? []

        return PasteboardSnapshot(items: items)
    }

    func restore(_ snapshot: PasteboardSnapshot) {
        pasteboard.clearContents()

        guard !snapshot.items.isEmpty else {
            return
        }

        let items = snapshot.items.map { snapshot in
            let item = NSPasteboardItem()

            for (type, data) in snapshot.dataByType {
                item.setData(data, forType: type)
            }

            return item
        }

        pasteboard.writeObjects(items)
    }

    func write(string: String) {
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
    }
}

enum EventSimulationError: Error {
    case sourceUnavailable
    case eventCreationFailed
}

protocol EventSimulator {
    func simulateCopy() throws
    func simulatePaste() throws
}

final class SystemEventSimulator: EventSimulator {
    private let eventSourceProvider: () -> CGEventSource?
    private let keyPressDurationMicroseconds: useconds_t

    init(
        eventSourceProvider: @escaping () -> CGEventSource? = { CGEventSource(stateID: .hidSystemState) },
        keyPressDurationMicroseconds: useconds_t = AppDesign.Timing.simulatedKeyPressDurationMicroseconds
    ) {
        self.eventSourceProvider = eventSourceProvider
        self.keyPressDurationMicroseconds = keyPressDurationMicroseconds
    }

    func simulateCopy() throws {
        try postKeyCommand(keyCode: CGKeyCode(kVK_ANSI_C))
    }

    func simulatePaste() throws {
        try postKeyCommand(keyCode: CGKeyCode(kVK_ANSI_V))
    }

    private func postKeyCommand(keyCode: CGKeyCode) throws {
        guard let source = eventSourceProvider() else {
            throw EventSimulationError.sourceUnavailable
        }

        guard
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else {
            throw EventSimulationError.eventCreationFailed
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        usleep(keyPressDurationMicroseconds)
        keyUp.post(tap: .cghidEventTap)
    }
}

@MainActor
protocol PermissionMonitor: AnyObject {
    var isTrusted: Bool { get }
    @discardableResult
    func refresh(promptIfNeeded: Bool) -> Bool
    func openSystemSettings()
}

@MainActor
final class SystemPermissionMonitor: ObservableObject, PermissionMonitor {
    @Published private(set) var isTrusted = false

    private let workspace: NSWorkspace
    private var activationObserver: Any?

    init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
        self.isTrusted = refresh(promptIfNeeded: false)

        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                _ = self?.refresh(promptIfNeeded: false)
            }
        }
    }

    @discardableResult
    func refresh(promptIfNeeded: Bool) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": promptIfNeeded] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)

        if trusted != isTrusted {
            isTrusted = trusted
        }

        return trusted
    }

    func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }

        workspace.open(url)
    }
}
