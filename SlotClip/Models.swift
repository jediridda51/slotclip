import AppKit
import Foundation

enum SlotID: Int, CaseIterable, Identifiable {
    case one = 1
    case two = 2
    case three = 3
    case four = 4

    var id: Int { rawValue }

    var displayName: String {
        "Slot \(rawValue)"
    }
}

struct SlotRecord: Equatable {
    let id: SlotID
    let content: String
    let updatedAt: Date
}

enum UserActionKind: Equatable {
    case copy
    case paste
}

enum QuickActionMode: Equatable {
    case copy
    case paste

    var title: String {
        switch self {
        case .copy:
            return "Save selected text"
        case .paste:
            return "Paste from a slot"
        }
    }

    var instruction: String {
        switch self {
        case .copy:
            return "Press 1 to 4 to use a slot right away, or use the arrow keys and Enter."
        case .paste:
            return "Press 1 to 4 to use a slot right away, or use the arrow keys and Enter."
        }
    }
}

enum SlotActionResult: Equatable {
    case saved(slot: SlotID, preview: String)
    case pasted(slot: SlotID)
    case noSelection(slot: SlotID)
    case emptySlot(slot: SlotID)
    case permissionRequired(UserActionKind)
    case launchAtLoginEnabled
    case launchAtLoginDisabled
    case launchAtLoginRequiresApproval
    case launchAtLoginUnavailable(message: String)
    case hotkeyRegistrationFailed
    case failure(message: String)
}

enum LaunchAtLoginState: Equatable {
    case enabled
    case disabled
    case requiresApproval
    case unavailable

    var menuState: NSControl.StateValue {
        switch self {
        case .enabled:
            return .on
        case .disabled, .unavailable:
            return .off
        case .requiresApproval:
            return .mixed
        }
    }

    var isToggleEnabled: Bool {
        self != .unavailable
    }

    var statusTitle: String? {
        switch self {
        case .requiresApproval:
            return "Approval needed in Login Items"
        case .unavailable:
            return "Launch at Login unavailable for this build"
        case .enabled, .disabled:
            return nil
        }
    }
}

enum HotkeyConfigurationState: Equatable {
    case ready
    case conflict
}

struct SlotPreviewFormatter: Equatable {
    let maxLength: Int

    func preview(for content: String) -> String {
        let compact = content
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !compact.isEmpty else {
            return AppDesign.emptySlotGlyph
        }

        guard compact.count > maxLength else {
            return compact
        }

        let truncatedEndIndex = compact.index(compact.startIndex, offsetBy: max(maxLength - 1, 0))
        return String(compact[..<truncatedEndIndex]) + "…"
    }
}

struct SlotMenuItemViewData: Equatable {
    let slotID: SlotID
    let previewTitle: String
    let pasteTitle: String
    let clearTitle: String
    let isPasteEnabled: Bool
    let isClearEnabled: Bool
}

struct QuickActionSlotItemViewData: Equatable, Identifiable {
    let slotID: SlotID
    let title: String
    let preview: String
    let isFilled: Bool

    var id: SlotID { slotID }
}

struct SlotOccupancyIndicator: Equatable {
    let isSlotOneFilled: Bool
    let isSlotTwoFilled: Bool
    let isSlotThreeFilled: Bool
    let isSlotFourFilled: Bool

    init(records: [SlotID: SlotRecord]) {
        isSlotOneFilled = records[.one] != nil
        isSlotTwoFilled = records[.two] != nil
        isSlotThreeFilled = records[.three] != nil
        isSlotFourFilled = records[.four] != nil
    }

    var orderedFillStates: [Bool] {
        [isSlotOneFilled, isSlotTwoFilled, isSlotThreeFilled, isSlotFourFilled]
    }
}

struct QuickActionViewDataBuilder {
    let previewFormatter: SlotPreviewFormatter

    func build(records: [SlotID: SlotRecord]) -> [QuickActionSlotItemViewData] {
        SlotID.allCases.map { slotID in
            let record = records[slotID]

            return QuickActionSlotItemViewData(
                slotID: slotID,
                title: slotID.displayName,
                preview: record.map { previewFormatter.preview(for: $0.content) } ?? AppDesign.emptySlotGlyph,
                isFilled: record != nil
            )
        }
    }
}

struct SlotMenuViewDataBuilder {
    let previewFormatter: SlotPreviewFormatter

    func build(records: [SlotID: SlotRecord], isAccessibilityGranted: Bool) -> [SlotMenuItemViewData] {
        SlotID.allCases.map { slotID in
            let record = records[slotID]
            let preview = record.map { previewFormatter.preview(for: $0.content) } ?? AppDesign.emptySlotGlyph

            return SlotMenuItemViewData(
                slotID: slotID,
                previewTitle: "\(slotID.displayName): \(preview)",
                pasteTitle: "Paste \(slotID.displayName)",
                clearTitle: "Clear \(slotID.displayName)",
                isPasteEnabled: record != nil && isAccessibilityGranted,
                isClearEnabled: record != nil
            )
        }
    }
}
