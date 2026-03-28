import AppKit
import SwiftUI

@MainActor
final class SetupAssistantWindowController: NSWindowController, SetupAssistantPresenting, NSWindowDelegate {
    private let setupAssistantController: SetupAssistantController

    init(setupAssistantController: SetupAssistantController) {
        self.setupAssistantController = setupAssistantController

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: AppDesign.Layout.setupWindowSize),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )

        window.title = "Set Up SlotClip"
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.isMovableByWindowBackground = true
        window.level = .normal
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()

        super.init(window: window)

        window.contentViewController = NSHostingController(
            rootView: SetupAssistantView(
                controller: setupAssistantController,
                finishAction: { [weak self] in
                    self?.hide()
                }
            )
        )
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func show() {
        guard let window else {
            return
        }

        setupAssistantController.refresh()
        let shouldCenterWindow = !window.isVisible
        activateAppForSetup()
        if shouldCenterWindow {
            window.center()
        }
        showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func hide() {
        window?.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    private func activateAppForSetup() {
        NSApp.setActivationPolicy(.regular)
        NSApp.unhide(nil)
        NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct SetupAssistantView: View {
    @ObservedObject var controller: SetupAssistantController
    let finishAction: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppDesign.Layout.sectionSpacing) {
                header

                ForEach(controller.state.steps) { step in
                    SetupStepCard(step: step) {
                        actions(for: step.kind)
                    } content: {
                        extraContent(for: step.kind)
                    }
                }

                footer
            }
        }
        .background(AppTheme.setupBackground)
        .padding(AppDesign.Layout.sectionSpacing)
        .frame(
            minWidth: AppDesign.Layout.setupWindowSize.width,
            minHeight: AppDesign.Layout.setupWindowSize.height,
            alignment: .topLeading
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppDesign.Layout.compactSpacing) {
            Text("Let’s get SlotClip ready")
                .font(.system(size: 26, weight: .semibold, design: .rounded))

            Text("This takes about a minute. We will check each step together so you know SlotClip is actually ready before you rely on it.")
                .font(.system(size: 14, weight: .regular, design: .rounded))
                .foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: AppDesign.Layout.regularSpacing) {
                Label(controller.state.summaryTitle, systemImage: controller.state.canFinish ? AppDesign.Symbol.setupComplete : AppDesign.Symbol.setupActionRequired)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(controller.state.canFinish ? AppTheme.statusPositive : AppTheme.secondaryText)

                Button("Check Again") {
                    controller.refresh()
                }
            }
        }
    }

    @ViewBuilder
    private func actions(for kind: SetupStepKind) -> some View {
        switch kind {
        case .appLocation:
            if controller.currentInstallPath != nil {
                Button("Open Applications Folder") {
                    controller.openApplicationsFolder()
                }

                Button("Show SlotClip") {
                    controller.revealCurrentApp()
                }

                Button("Copy Install Command") {
                    controller.copyInstallCommand()
                }
            }
        case .accessibility:
            Button("Ask macOS Again") {
                controller.requestAccessibilityAccess()
            }

            Button("Open Accessibility Settings") {
                controller.openAccessibilitySettings()
            }

            Button("Check Again") {
                controller.refresh()
            }

            Button("Copy Reset Command") {
                controller.copyAccessibilityResetCommand()
            }

            Button("Copy Settings Command") {
                controller.copyAccessibilityCommand()
            }
        case .hotkeys:
            Button("Open Slot Menu") {
                controller.openSlotMenu()
            }

            Button("Quit and Reopen Later") {
                NSApplication.shared.terminate(nil)
            }
        case .launchAtLogin:
            if controller.showsLaunchToggle {
                Button(controller.launchActionTitle) {
                    controller.toggleLaunchAtLogin()
                }
            }

            Button("Open Login Items") {
                controller.openLoginItemsSettings()
            }

            Button("Check Again") {
                controller.refresh()
            }

            Button("Copy Command") {
                controller.copyLoginItemsCommand()
            }
        case .guidedTest:
            Button("Open Slot Menu") {
                controller.openSlotMenu()
            }

            Button("Check Again") {
                controller.refresh()
            }
        }
    }

    @ViewBuilder
    private func extraContent(for kind: SetupStepKind) -> some View {
        switch kind {
        case .guidedTest:
            shortcutInstructions
        default:
            EmptyView()
        }
    }

    private var shortcutInstructions: some View {
        VStack(alignment: .leading, spacing: AppDesign.Layout.compactSpacing) {
            instructionRow(
                title: "Save to a slot",
                detail: "Mark text in any app, then press \(AppDesign.Shortcut.copySlotLabel(.one)). Use 2, 3 or 4 for the other slots."
            )

            instructionRow(
                title: "Paste from a slot",
                detail: "Click into a text field and press \(AppDesign.Shortcut.pasteSlotLabel(.one)). Use 2, 3 or 4 to paste the matching slot."
            )

            instructionRow(
                title: "Check what is stored",
                detail: "Press \(AppDesign.Shortcut.quickActionLabel), then C to pick the slot you want to overwrite, or V to pick the slot you want to paste. Open the slot menu from the menu bar any time."
            )
        }
        .padding(AppDesign.Layout.cardInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AppDesign.Layout.smallCornerRadius, style: .continuous)
                .fill(AppTheme.setupInsetBackground)
        )
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: AppDesign.Layout.compactSpacing) {
            Text(controller.state.summaryDetail)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let copiedMessage = controller.copiedMessage {
                Text(copiedMessage)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppTheme.statusPositive)
            }

            HStack(spacing: AppDesign.Layout.regularSpacing) {
                Button(controller.state.primaryActionTitle) {
                    finishAction()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!controller.canFinish)
            }
        }
        .padding(.top, AppDesign.Layout.compactSpacing)
    }

    private func instructionRow(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.secondaryText)

            Text(detail)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct SetupStepCard<Actions: View, Content: View>: View {
    let step: SetupStepViewData
    let actions: () -> Actions
    let content: () -> Content

    init(
        step: SetupStepViewData,
        @ViewBuilder actions: @escaping () -> Actions,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.step = step
        self.actions = actions
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppDesign.Layout.regularSpacing) {
            HStack(alignment: .top, spacing: AppDesign.Layout.regularSpacing) {
                Image(systemName: iconName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: AppDesign.Layout.compactSpacing) {
                    Text(step.title)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))

                    Text(step.detail)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)

                    if let note = step.note {
                        Text(note)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundStyle(AppTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            content()

            HStack(spacing: AppDesign.Layout.regularSpacing) {
                actions()
            }
            .buttonStyle(.bordered)
        }
        .padding(AppDesign.Layout.cardInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AppDesign.Layout.cornerRadius, style: .continuous)
                .fill(AppTheme.setupCardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppDesign.Layout.cornerRadius, style: .continuous)
                .stroke(AppTheme.setupCardBorder, lineWidth: 1)
        )
    }

    private var iconName: String {
        switch step.status {
        case .complete:
            return AppDesign.Symbol.setupComplete
        case .actionRequired:
            return AppDesign.Symbol.setupActionRequired
        case .blocked:
            return AppDesign.Symbol.setupBlocked
        }
    }

    private var iconColor: Color {
        switch step.status {
        case .complete:
            return AppTheme.statusPositive
        case .actionRequired:
            return AppTheme.statusWarning
        case .blocked:
            return AppTheme.statusCritical
        }
    }
}
