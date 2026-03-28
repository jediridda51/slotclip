import AppKit
import SwiftUI

@MainActor
final class HUDWindowController: NSObject, HUDPresenter {
    private let viewModel = HUDViewModel()
    private var hideWorkItem: DispatchWorkItem?

    private lazy var panel: NSPanel = {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: CGSize(width: AppDesign.HUD.width, height: AppDesign.HUD.height)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isMovable = false
        panel.contentViewController = NSHostingController(rootView: HUDView(viewModel: viewModel))

        return panel
    }()

    func present(_ result: SlotActionResult) {
        let descriptor = HUDDescriptor(result: result)
        viewModel.title = descriptor.title
        viewModel.detail = descriptor.detail

        positionPanel()
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = AppDesign.HUD.fadeInDuration
            panel.animator().alphaValue = 1
        }

        scheduleHide()
    }

    private func positionPanel() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let x = visibleFrame.midX - (AppDesign.HUD.width / 2)
        let y = visibleFrame.maxY - AppDesign.HUD.topInset - AppDesign.HUD.height
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func scheduleHide() {
        hideWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else {
                return
            }

            NSAnimationContext.runAnimationGroup(
                { context in
                    context.duration = AppDesign.HUD.fadeOutDuration
                    self.panel.animator().alphaValue = 0
                },
                completionHandler: {
                    self.panel.orderOut(nil)
                }
            )
        }

        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + AppDesign.HUD.visibleDuration, execute: workItem)
    }
}

@MainActor
private final class HUDViewModel: ObservableObject {
    @Published var title = ""
    @Published var detail: String?
}

private struct HUDDescriptor {
    let title: String
    let detail: String?

    init(result: SlotActionResult) {
        switch result {
        case let .saved(slot, preview):
            title = "Saved to \(slot.displayName)"
            detail = preview
        case let .pasted(slot):
            title = "Pasted \(slot.displayName)"
            detail = nil
        case .launchAtLoginEnabled:
            title = "Launch at Login Enabled"
            detail = "SlotClip will start automatically after login."
        case .launchAtLoginDisabled:
            title = "Launch at Login Disabled"
            detail = "SlotClip will no longer start automatically."
        case .launchAtLoginRequiresApproval:
            title = "Launch at Login Pending"
            detail = "Approve SlotClip in System Settings > Login Items."
        case let .launchAtLoginUnavailable(message):
            title = "Launch at Login Unavailable"
            detail = message
        case .permissionRequired:
            title = "Accessibility Access Needed"
            detail = "Open Permissions to allow copy and paste between apps."
        case let .noSelection(slot):
            title = "No selection"
            detail = "\(slot.displayName) was not updated."
        case let .emptySlot(slot):
            title = "\(slot.displayName) is empty"
            detail = "Copy text into the slot before pasting."
        case .hotkeyRegistrationFailed:
            title = "Hotkeys unavailable"
            detail = "Another app may already be using SlotClip's shortcuts. Copy uses \(AppDesign.Shortcut.copySlotLabel(.one)) to \(AppDesign.Shortcut.copySlotLabel(.four))."
        case let .failure(message):
            title = message
            detail = nil
        }
    }
}

private struct HUDView: View {
    @ObservedObject var viewModel: HUDViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: AppDesign.Layout.compactSpacing) {
            Text(viewModel.title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.primary)

            if let detail = viewModel.detail {
                Text(detail)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(2)
            }
        }
        .frame(width: AppDesign.HUD.width, height: AppDesign.HUD.height, alignment: .leading)
        .padding(.horizontal, AppDesign.Layout.regularSpacing)
        .background(
            RoundedRectangle(cornerRadius: AppDesign.Layout.cornerRadius, style: .continuous)
                .fill(AppTheme.hudBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: AppDesign.Layout.cornerRadius, style: .continuous)
                        .stroke(AppTheme.hudBorder, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.12), radius: AppDesign.HUD.shadowRadius, y: 10)
        )
    }
}
