import Foundation
import AppKit

@MainActor
protocol SetupAssistantPresenting: AnyObject {
    func show()
    func hide()
}

@MainActor
protocol SlotMenuPresenting: AnyObject {
    func showSlotMenu()
}

@MainActor
protocol HUDPresenter: AnyObject {
    func present(_ result: SlotActionResult)
}

@MainActor
final class AppModel: ObservableObject {
    let slotStore: InMemorySlotStore
    let permissionMonitor: SystemPermissionMonitor
    let launchAtLoginController: LaunchAtLoginController
    let setupAssistantController: SetupAssistantController

    weak var setupAssistantPresenter: SetupAssistantPresenting?
    weak var slotMenuPresenter: SlotMenuPresenting?

    private let copyUseCase: CopyToSlotUseCase
    private let pasteUseCase: PasteFromSlotUseCase
    private let hotkeyManager: HotkeyManager
    private let hudPresenter: HUDPresenter
    private let quickActionController: QuickActionController

    init(
        slotStore: InMemorySlotStore,
        permissionMonitor: SystemPermissionMonitor,
        launchAtLoginController: LaunchAtLoginController,
        setupAssistantController: SetupAssistantController,
        copyUseCase: CopyToSlotUseCase,
        pasteUseCase: PasteFromSlotUseCase,
        hotkeyManager: HotkeyManager,
        hudPresenter: HUDPresenter,
        quickActionController: QuickActionController
    ) {
        self.slotStore = slotStore
        self.permissionMonitor = permissionMonitor
        self.launchAtLoginController = launchAtLoginController
        self.setupAssistantController = setupAssistantController
        self.copyUseCase = copyUseCase
        self.pasteUseCase = pasteUseCase
        self.hotkeyManager = hotkeyManager
        self.hudPresenter = hudPresenter
        self.quickActionController = quickActionController
    }

    func start() {
        launchAtLoginController.refresh()
        setupAssistantController.refresh()

        do {
            try hotkeyManager.registerHandlers(
                copyHandler: { [weak self] slotID in
                    self?.copy(to: slotID)
                },
                pasteHandler: { [weak self] slotID in
                    self?.paste(from: slotID)
                },
                quickActionHandler: { [weak self] in
                    self?.toggleQuickActionPrompt()
                }
            )
            setupAssistantController.clearHotkeyConflict()
        } catch {
            setupAssistantController.setHotkeyConflict()
            hudPresenter.present(.hotkeyRegistrationFailed)
        }

        showSetupAssistantIfNeeded()
    }

    func stop() {
        quickActionController.cancel()
        hotkeyManager.unregisterAll()
    }

    func copy(to slotID: SlotID) {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            let result = await copyUseCase.execute(slotID: slotID)
            handle(result)
        }
    }

    func paste(from slotID: SlotID) {
        let result = pasteUseCase.execute(slotID: slotID)
        handle(result)
    }

    func clear(_ slotID: SlotID) {
        slotStore.clear(slotID)
    }

    func clearAll() {
        slotStore.clearAll()
    }

    func toggleLaunchAtLogin() {
        let result = launchAtLoginController.toggle()
        handle(result)
    }

    private func handle(_ result: SlotActionResult) {
        if case .permissionRequired = result {
            setupAssistantPresenter?.show()
        }

        hudPresenter.present(result)
    }

    func openSetupAssistant() {
        setupAssistantPresenter?.show()
    }

    func openSlotMenu() {
        slotMenuPresenter?.showSlotMenu()
    }

    func toggleQuickActionPrompt() {
        if quickActionController.isActive {
            quickActionController.cancel()
            return
        }

        quickActionController.begin { [weak self] mode, slotID, sourceApplication in
            self?.commitQuickAction(mode: mode, slotID: slotID, sourceApplication: sourceApplication)
        }
    }

    private func commitQuickAction(
        mode: QuickActionMode,
        slotID: SlotID,
        sourceApplication: NSRunningApplication?
    ) {
        switch mode {
        case .copy:
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }

                await refocus(sourceApplication)
                let result = await copyUseCase.execute(slotID: slotID)
                handle(result)
            }
        case .paste:
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }

                await refocus(sourceApplication)
                let result = pasteUseCase.execute(slotID: slotID)
                handle(result)
            }
        }
    }

    private func refocus(_ sourceApplication: NSRunningApplication?) async {
        guard let sourceApplication else {
            return
        }

        sourceApplication.unhide()
        sourceApplication.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        try? await Task.sleep(nanoseconds: AppDesign.Timing.quickActionRefocusDelayNanoseconds)

        let deadline = DispatchTime.now().uptimeNanoseconds + AppDesign.Timing.quickActionRefocusTimeoutNanoseconds
        while DispatchTime.now().uptimeNanoseconds < deadline {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == sourceApplication.processIdentifier {
                return
            }

            sourceApplication.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
    }

    private func showSetupAssistantIfNeeded() {
        guard setupAssistantController.shouldShowOnLaunch else {
            return
        }

        DispatchQueue.main.async { [weak self] in
            self?.setupAssistantPresenter?.show()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.setupAssistantController.shouldShowOnLaunch else {
                return
            }

            self.setupAssistantPresenter?.show()
        }
    }
}
