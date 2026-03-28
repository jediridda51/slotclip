import AppKit
import Carbon
import SwiftUI

@MainActor
final class QuickActionController: NSObject {
    private enum CapturePhase {
        case prompt
        case chooser
    }

    private let slotStore: InMemorySlotStore
    private let workspace: NSWorkspace
    private let viewDataBuilder = QuickActionViewDataBuilder(
        previewFormatter: SlotPreviewFormatter(maxLength: AppDesign.Preview.menuMaxLength)
    )
    private let chooserViewModel = QuickActionChooserViewModel()

    private var globalKeyMonitor: Any?
    private var promptDismissWorkItem: DispatchWorkItem?
    private var sourceApplication: NSRunningApplication?
    private var onCommit: ((QuickActionMode, SlotID, NSRunningApplication?) -> Void)?
    private var promptEventTap: CFMachPort?
    private var promptEventTapSource: CFRunLoopSource?
    private var suppressedPromptKeyCode: CGKeyCode?
    private var capturePhase: CapturePhase?

    var isActive: Bool {
        promptEventTap != nil || globalKeyMonitor != nil || promptPanel.isVisible || chooserPanel.isVisible
    }

    private lazy var promptPanel: NSPanel = {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: AppDesign.Layout.quickActionPromptSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.contentViewController = NSHostingController(rootView: QuickActionPromptView())
        return panel
    }()

    private lazy var chooserPanel: NSPanel = {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: AppDesign.Layout.quickActionChooserSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentViewController = NSHostingController(rootView: QuickActionChooserView(viewModel: chooserViewModel))
        return panel
    }()

    init(
        slotStore: InMemorySlotStore,
        workspace: NSWorkspace = .shared
    ) {
        self.slotStore = slotStore
        self.workspace = workspace
    }

    func begin(onCommit: @escaping (QuickActionMode, SlotID, NSRunningApplication?) -> Void) {
        cancel()

        self.onCommit = onCommit
        sourceApplication = workspace.frontmostApplication
        capturePhase = .prompt

        showPrompt()
        installPromptEventCapture()
        schedulePromptDismiss()
    }

    func cancel() {
        removePromptEventCapture()
        removeGlobalKeyMonitor()
        promptDismissWorkItem?.cancel()
        promptDismissWorkItem = nil
        promptPanel.orderOut(nil)
        chooserPanel.orderOut(nil)
        sourceApplication = nil
        onCommit = nil
        capturePhase = nil
    }

    private func installPromptEventCapture() {
        let eventMask =
            (CGEventMask(1) << CGEventType.keyDown.rawValue) |
            (CGEventMask(1) << CGEventType.keyUp.rawValue)

        guard let promptEventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: Self.handlePromptEventTap,
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else {
            installGlobalKeyMonitor()
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, promptEventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: promptEventTap, enable: true)

        self.promptEventTap = promptEventTap
        promptEventTapSource = source
        removeGlobalKeyMonitor()
    }

    private func installGlobalKeyMonitor() {
        guard globalKeyMonitor == nil else {
            return
        }

        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }

                switch self.capturePhase {
                case .prompt:
                    guard let key = event.fallbackPromptKey else {
                        return
                    }

                    self.handlePromptKey(key)
                case .chooser:
                    guard let action = self.fallbackChooserAction(for: event) else {
                        return
                    }

                    self.handleChooserAction(action)
                case nil:
                    return
                }
            }
        }
    }

    private func removeGlobalKeyMonitor() {
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
    }

    private func removePromptEventCapture() {
        suppressedPromptKeyCode = nil

        if let promptEventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), promptEventTapSource, .commonModes)
            self.promptEventTapSource = nil
        }

        if let promptEventTap {
            CFMachPortInvalidate(promptEventTap)
            self.promptEventTap = nil
        }
    }

    private static let handlePromptEventTap: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }

        let controller = Unmanaged<QuickActionController>.fromOpaque(userInfo).takeUnretainedValue()
        return controller.handlePromptEvent(type: type, event: event)
    }

    private func handlePromptEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let promptEventTap {
                CGEvent.tapEnable(tap: promptEventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        case .keyDown, .keyUp:
            break
        default:
            return Unmanaged.passUnretained(event)
        }

        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))

        if type == .keyUp, suppressedPromptKeyCode == keyCode {
            suppressedPromptKeyCode = nil
            return nil
        }

        guard type == .keyDown else {
            return Unmanaged.passUnretained(event)
        }

        switch capturePhase {
        case .prompt:
            guard let key = promptKey(for: event, keyCode: keyCode) else {
                return Unmanaged.passUnretained(event)
            }

            suppressedPromptKeyCode = keyCode

            Task { @MainActor [weak self] in
                self?.handlePromptKey(key)
            }

            return nil
        case .chooser:
            guard let chooserAction = chooserAction(for: event, keyCode: keyCode) else {
                return Unmanaged.passUnretained(event)
            }

            suppressedPromptKeyCode = keyCode

            Task { @MainActor [weak self] in
                self?.handleChooserAction(chooserAction)
            }

            return nil
        case nil:
            return Unmanaged.passUnretained(event)
        }
    }

    private func promptKey(for event: CGEvent, keyCode: CGKeyCode) -> String? {
        guard event.significantPromptModifierFlags.isEmpty else {
            return nil
        }

        switch keyCode {
        case CGKeyCode(kVK_ANSI_C):
            return "c"
        case CGKeyCode(kVK_ANSI_V):
            return "v"
        case CGKeyCode(kVK_Escape):
            return "\u{1b}"
        default:
            return nil
        }
    }

    private func handlePromptKey(_ key: String) {
        switch key {
        case "c":
            showChooser(mode: .copy)
        case "v":
            showChooser(mode: .paste)
        case "\u{1b}":
            cancel()
        default:
            break
        }
    }

    private func chooserAction(for event: CGEvent, keyCode: CGKeyCode) -> Selector? {
        switch keyCode {
        case CGKeyCode(kVK_ANSI_1):
            return #selector(commitSlotOneAction)
        case CGKeyCode(kVK_ANSI_2):
            return #selector(commitSlotTwoAction)
        case CGKeyCode(kVK_ANSI_3):
            return #selector(commitSlotThreeAction)
        case CGKeyCode(kVK_ANSI_4):
            return #selector(commitSlotFourAction)
        case CGKeyCode(kVK_UpArrow):
            return #selector(selectPreviousSlot)
        case CGKeyCode(kVK_DownArrow):
            return #selector(selectNextSlot)
        case CGKeyCode(kVK_Return), CGKeyCode(kVK_ANSI_KeypadEnter):
            return #selector(commitSelectionAction)
        case CGKeyCode(kVK_Escape):
            return #selector(cancelAction)
        default:
            guard event.significantPromptModifierFlags.isEmpty else {
                return nil
            }

            switch keyCode {
            case CGKeyCode(kVK_ANSI_C):
                return #selector(setCopyMode)
            case CGKeyCode(kVK_ANSI_V):
                return #selector(setPasteMode)
            default:
                return nil
            }
        }
    }

    @objc
    private func selectPreviousSlot() {
        chooserViewModel.moveSelection(by: -1)
    }

    @objc
    private func selectNextSlot() {
        chooserViewModel.moveSelection(by: 1)
    }

    @objc
    private func commitSelectionAction() {
        commitSelection()
    }

    @objc
    private func commitSlotOneAction() {
        commitDirectSelection(slotID: .one)
    }

    @objc
    private func commitSlotTwoAction() {
        commitDirectSelection(slotID: .two)
    }

    @objc
    private func commitSlotThreeAction() {
        commitDirectSelection(slotID: .three)
    }

    @objc
    private func commitSlotFourAction() {
        commitDirectSelection(slotID: .four)
    }

    @objc
    private func cancelAction() {
        cancel()
    }

    @objc
    private func setCopyMode() {
        configureChooser(mode: .copy)
    }

    @objc
    private func setPasteMode() {
        configureChooser(mode: .paste)
    }

    private func fallbackChooserAction(for event: NSEvent) -> Selector? {
        switch event.keyCode {
        case UInt16(kVK_ANSI_1):
            return #selector(commitSlotOneAction)
        case UInt16(kVK_ANSI_2):
            return #selector(commitSlotTwoAction)
        case UInt16(kVK_ANSI_3):
            return #selector(commitSlotThreeAction)
        case UInt16(kVK_ANSI_4):
            return #selector(commitSlotFourAction)
        case UInt16(kVK_UpArrow):
            return #selector(selectPreviousSlot)
        case UInt16(kVK_DownArrow):
            return #selector(selectNextSlot)
        case UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter):
            return #selector(commitSelectionAction)
        case UInt16(kVK_Escape):
            return #selector(cancelAction)
        default:
            switch event.fallbackPromptKey {
            case "c":
                return #selector(setCopyMode)
            case "v":
                return #selector(setPasteMode)
            default:
                return nil
            }
        }
    }

    private func handleChooserAction(_ action: Selector) {
        switch action {
        case #selector(commitSlotOneAction):
            commitDirectSelection(slotID: .one)
        case #selector(commitSlotTwoAction):
            commitDirectSelection(slotID: .two)
        case #selector(commitSlotThreeAction):
            commitDirectSelection(slotID: .three)
        case #selector(commitSlotFourAction):
            commitDirectSelection(slotID: .four)
        case #selector(selectPreviousSlot):
            chooserViewModel.moveSelection(by: -1)
        case #selector(selectNextSlot):
            chooserViewModel.moveSelection(by: 1)
        case #selector(commitSelectionAction):
            commitSelection()
        case #selector(cancelAction):
            cancel()
        case #selector(setCopyMode):
            configureChooser(mode: .copy)
        case #selector(setPasteMode):
            configureChooser(mode: .paste)
        default:
            break
        }
    }

    private func schedulePromptDismiss() {
        promptDismissWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            self?.cancel()
        }

        promptDismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + .nanoseconds(Int(AppDesign.Timing.quickActionPromptTimeoutNanoseconds)),
            execute: workItem
        )
    }

    private func showPrompt() {
        position(promptPanel)
        promptPanel.alphaValue = 1
        promptPanel.orderFrontRegardless()
    }

    private func showChooser(mode: QuickActionMode) {
        promptDismissWorkItem?.cancel()
        promptPanel.orderOut(nil)
        capturePhase = .chooser

        configureChooser(mode: mode)
        position(chooserPanel)
        chooserPanel.orderFrontRegardless()
    }

    private func configureChooser(mode: QuickActionMode) {
        let items = viewDataBuilder.build(records: slotStore.records)

        chooserViewModel.mode = mode
        chooserViewModel.items = items
        chooserViewModel.selectedIndex = preferredSelectionIndex(for: mode, items: items)
    }

    private func preferredSelectionIndex(
        for mode: QuickActionMode,
        items: [QuickActionSlotItemViewData]
    ) -> Int {
        switch mode {
        case .copy:
            return items.firstIndex(where: { !$0.isFilled }) ?? 0
        case .paste:
            return items.firstIndex(where: \.isFilled) ?? 0
        }
    }

    private func commitSelection() {
        guard let selectedItem = chooserViewModel.selectedItem else {
            cancel()
            return
        }

        let mode = chooserViewModel.mode
        let sourceApplication = sourceApplication
        let onCommit = onCommit

        cancel()
        onCommit?(mode, selectedItem.slotID, sourceApplication)
    }

    private func commitDirectSelection(slotID: SlotID) {
        let mode = chooserViewModel.mode
        let sourceApplication = sourceApplication
        let onCommit = onCommit

        cancel()
        onCommit?(mode, slotID, sourceApplication)
    }

    private func position(_ panel: NSPanel) {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let origin = NSPoint(
            x: visibleFrame.midX - (panel.frame.width / 2),
            y: visibleFrame.midY - (panel.frame.height / 2)
        )
        panel.setFrameOrigin(origin)
    }
}

@MainActor
private final class QuickActionChooserViewModel: ObservableObject {
    @Published var mode: QuickActionMode = .copy
    @Published var items: [QuickActionSlotItemViewData] = []
    @Published var selectedIndex = 0

    var selectedItem: QuickActionSlotItemViewData? {
        guard items.indices.contains(selectedIndex) else {
            return nil
        }

        return items[selectedIndex]
    }

    func moveSelection(by delta: Int) {
        guard !items.isEmpty else {
            selectedIndex = 0
            return
        }

        let nextIndex = max(0, min(items.count - 1, selectedIndex + delta))
        selectedIndex = nextIndex
    }
}

private struct QuickActionPromptView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: AppDesign.Layout.compactSpacing) {
            Text("SlotClip quick actions")
                .font(.system(size: 15, weight: .semibold, design: .rounded))

            Text("Press C to save selected text, or V to paste from a slot.")
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(AppTheme.secondaryText)

            Text("Esc closes this prompt.")
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(AppTheme.secondaryText)
        }
        .frame(width: AppDesign.Layout.quickActionPromptSize.width, alignment: .leading)
        .padding(AppDesign.Layout.cardInset)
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

private struct QuickActionChooserView: View {
    @ObservedObject var viewModel: QuickActionChooserViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: AppDesign.Layout.regularSpacing) {
            VStack(alignment: .leading, spacing: AppDesign.Layout.compactSpacing) {
                Text(viewModel.mode.title)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))

                Text(viewModel.mode.instruction)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(AppTheme.secondaryText)

                Text("Press C or V to switch mode. Esc closes.")
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundStyle(AppTheme.secondaryText)
            }

            VStack(spacing: AppDesign.Layout.compactSpacing) {
                ForEach(Array(viewModel.items.enumerated()), id: \.element.id) { index, item in
                    QuickActionRowView(
                        item: item,
                        isSelected: index == viewModel.selectedIndex
                    )
                }
            }

            HStack(spacing: AppDesign.Layout.regularSpacing) {
                QuickActionFooterHint(label: "1-4", title: "Choose directly")
                QuickActionFooterHint(label: "↑↓", title: "Move selection")
                QuickActionFooterHint(label: "↩", title: "Confirm")
                QuickActionFooterHint(label: "Esc", title: "Close")
            }
        }
        .padding(AppDesign.Layout.sectionSpacing)
        .frame(
            width: AppDesign.Layout.quickActionChooserSize.width,
            height: AppDesign.Layout.quickActionChooserSize.height,
            alignment: .topLeading
        )
        .background(
            RoundedRectangle(cornerRadius: AppDesign.Layout.cornerRadius, style: .continuous)
                .fill(AppTheme.quickActionPanelBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: AppDesign.Layout.cornerRadius, style: .continuous)
                        .stroke(AppTheme.quickActionPanelBorder, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.14), radius: AppDesign.HUD.shadowRadius, y: 12)
        )
        .padding(AppDesign.Layout.outerInset)
    }
}

private struct QuickActionRowView: View {
    let item: QuickActionSlotItemViewData
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: AppDesign.Layout.regularSpacing) {
            HStack(spacing: AppDesign.Layout.compactSpacing) {
                QuickActionSlotBadge(label: "\(item.slotID.rawValue)")

                Text(item.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .frame(width: AppDesign.Layout.quickActionSlotTitleWidth, alignment: .leading)
            }

            Text(item.preview)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(item.isFilled ? Color.primary : AppTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineLimit(2)
        }
        .padding(AppDesign.Layout.cardInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AppDesign.Layout.smallCornerRadius, style: .continuous)
                .fill(isSelected ? AppTheme.quickActionSelectionBackground : AppTheme.setupCardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppDesign.Layout.smallCornerRadius, style: .continuous)
                .stroke(isSelected ? AppTheme.quickActionSelectionBorder : AppTheme.setupCardBorder, lineWidth: 1)
        )
    }
}

private struct QuickActionSlotBadge: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(AppTheme.quickActionBadgeText)
            .frame(width: AppDesign.Layout.badgeSize, height: AppDesign.Layout.badgeSize)
            .background(
                RoundedRectangle(cornerRadius: AppDesign.Layout.smallCornerRadius, style: .continuous)
                    .fill(AppTheme.quickActionBadgeBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppDesign.Layout.smallCornerRadius, style: .continuous)
                    .stroke(AppTheme.quickActionBadgeBorder, lineWidth: 1)
            )
    }
}

private struct QuickActionFooterHint: View {
    let label: String
    let title: String

    var body: some View {
        HStack(spacing: AppDesign.Layout.compactSpacing) {
            QuickActionSlotBadge(label: label)

            Text(title)
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(AppTheme.secondaryText)
        }
    }
}

private extension NSEvent {
    var fallbackPromptKey: String? {
        let significantFlags = modifierFlags.intersection([.command, .control, .option, .function, .help])
        guard significantFlags.isEmpty,
              let characters = charactersIgnoringModifiers?.lowercased()
        else {
            return nil
        }

        return characters
    }
}

private extension CGEvent {
    var significantPromptModifierFlags: CGEventFlags {
        flags.intersection([
            .maskCommand,
            .maskControl,
            .maskAlternate,
            .maskSecondaryFn,
            .maskHelp
        ])
    }
}
