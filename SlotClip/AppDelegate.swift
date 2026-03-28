import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appModel: AppModel?
    private var menuBarController: MenuBarController?
    private var setupAssistantWindowController: SetupAssistantWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let slotStore = InMemorySlotStore()
        let permissionMonitor = SystemPermissionMonitor()
        let launchAtLoginController = LaunchAtLoginController()
        let installationController = AppInstallationController()
        let setupAssistantController = SetupAssistantController(
            permissionMonitor: permissionMonitor,
            launchAtLoginController: launchAtLoginController,
            installationController: installationController
        )
        let clipboardClient = SystemClipboardClient()
        let eventSimulator = SystemEventSimulator()
        let hudPresenter = HUDWindowController()
        let hotkeyManager = CarbonHotkeyManager()
        let quickActionController = QuickActionController(slotStore: slotStore)

        let copyUseCase = CopyToSlotUseCase(
            slotStore: slotStore,
            clipboard: clipboardClient,
            eventSimulator: eventSimulator,
            permissionMonitor: permissionMonitor
        )

        let pasteUseCase = PasteFromSlotUseCase(
            slotStore: slotStore,
            clipboard: clipboardClient,
            eventSimulator: eventSimulator,
            permissionMonitor: permissionMonitor
        )

        let appModel = AppModel(
            slotStore: slotStore,
            permissionMonitor: permissionMonitor,
            launchAtLoginController: launchAtLoginController,
            setupAssistantController: setupAssistantController,
            copyUseCase: copyUseCase,
            pasteUseCase: pasteUseCase,
            hotkeyManager: hotkeyManager,
            hudPresenter: hudPresenter,
            quickActionController: quickActionController
        )

        let setupAssistantWindowController = SetupAssistantWindowController(setupAssistantController: setupAssistantController)
        appModel.setupAssistantPresenter = setupAssistantWindowController

        self.appModel = appModel
        self.menuBarController = MenuBarController(
            appModel: appModel,
            slotStore: slotStore,
            permissionMonitor: permissionMonitor,
            launchAtLoginController: launchAtLoginController
        )
        appModel.slotMenuPresenter = menuBarController
        setupAssistantController.slotMenuPresenter = menuBarController
        self.setupAssistantWindowController = setupAssistantWindowController

        let activationPolicy: NSApplication.ActivationPolicy = setupAssistantController.shouldShowOnLaunch
            ? .regular
            : .accessory
        NSApp.setActivationPolicy(activationPolicy)

        appModel.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        appModel?.stop()
    }
}
