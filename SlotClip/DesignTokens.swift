import SwiftUI

enum AppDesign {
    static let emptySlotGlyph = "—"

    enum Preview {
        static let menuMaxLength = 24
        static let hudMaxLength = 30
    }

    enum Shortcut {
        static let quickActionLabel = "⌘⇧Space"

        static func copySlotLabel(_ slotID: SlotID) -> String {
            "⌘⌃\(slotID.rawValue)"
        }

        static func pasteSlotLabel(_ slotID: SlotID) -> String {
            "⌘⌥\(slotID.rawValue)"
        }
    }

    enum Layout {
        static let compactSpacing: CGFloat = 8
        static let regularSpacing: CGFloat = 14
        static let sectionSpacing: CGFloat = 20
        static let cardInset: CGFloat = 18
        static let outerInset: CGFloat = 10
        static let cornerRadius: CGFloat = 16
        static let smallCornerRadius: CGFloat = 12
        static let badgeSize: CGFloat = 28
        static let quickActionSlotTitleWidth: CGFloat = 56
        static let setupWindowSize = CGSize(width: 700, height: 820)
        static let quickActionPromptSize = CGSize(width: 360, height: 116)
        static let quickActionChooserSize = CGSize(width: 520, height: 400)
    }

    enum HUD {
        static let width: CGFloat = 320
        static let height: CGFloat = 88
        static let topInset: CGFloat = 36
        static let fadeInDuration = 0.12
        static let fadeOutDuration = 0.22
        static let visibleDuration = 0.8
        static let shadowRadius: CGFloat = 18
    }

    enum Timing {
        static let clipboardPollIntervalNanoseconds: UInt64 = 20_000_000
        static let copyRetryDelayNanoseconds: UInt64 = 150_000_000
        static let copyTimeoutNanoseconds: UInt64 = 1_500_000_000
        static let copyMaxAttempts = 4
        static let simulatedKeyPressDurationMicroseconds: useconds_t = 16_000
        static let pastePreparationDelayMicroseconds: useconds_t = 24_000
        static let quickActionPromptTimeoutNanoseconds: UInt64 = 2_500_000_000
        static let quickActionRefocusDelayNanoseconds: UInt64 = 220_000_000
        static let quickActionRefocusTimeoutNanoseconds: UInt64 = 700_000_000
    }

    enum Symbol {
        static let menuBarFallbackTitle = "SC"
        static let setupComplete = "checkmark.circle.fill"
        static let setupActionRequired = "arrow.right.circle.fill"
        static let setupBlocked = "exclamationmark.triangle.fill"
    }

    enum MenuBarIcon {
        static let canvasSize = CGSize(width: 18, height: 18)
        static let squareSize: CGFloat = 6
        static let gap: CGFloat = 2
        static let cornerRadius: CGFloat = 1.5
        static let strokeWidth: CGFloat = 1.2
    }
}

enum AppTheme {
    static let hudBackground = Color(nsColor: .windowBackgroundColor).opacity(0.96)
    static let hudBorder = Color(nsColor: .separatorColor).opacity(0.35)
    static let secondaryText = Color(nsColor: .secondaryLabelColor)
    static let statusPositive = Color(nsColor: .controlAccentColor)
    static let statusWarning = Color(nsColor: .systemOrange)
    static let statusCritical = Color(nsColor: .systemRed)
    static let setupBackground = Color(nsColor: .windowBackgroundColor)
    static let setupCardBackground = Color(nsColor: .controlBackgroundColor).opacity(0.88)
    static let setupCardBorder = Color(nsColor: .separatorColor).opacity(0.25)
    static let setupInsetBackground = Color(nsColor: .textBackgroundColor).opacity(0.9)
    static let quickActionPanelBackground = Color(nsColor: .windowBackgroundColor).opacity(0.97)
    static let quickActionPanelBorder = Color(nsColor: .separatorColor).opacity(0.34)
    static let quickActionSelectionBackground = Color(nsColor: .controlAccentColor).opacity(0.16)
    static let quickActionSelectionBorder = Color(nsColor: .controlAccentColor).opacity(0.42)
    static let quickActionBadgeBackground = Color(nsColor: .controlBackgroundColor).opacity(0.92)
    static let quickActionBadgeBorder = Color(nsColor: .separatorColor).opacity(0.3)
    static let quickActionBadgeText = Color(nsColor: .secondaryLabelColor)
}
