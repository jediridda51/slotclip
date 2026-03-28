import AppKit
import Combine

enum MenuBarIconRenderer {
    static func makeImage() -> NSImage {
        let image = NSImage(size: AppDesign.MenuBarIcon.canvasSize)
        image.lockFocus()

        defer {
            image.unlockFocus()
            image.isTemplate = true
        }

        NSColor.black.setStroke()
        NSColor.black.setFill()

        let slotFrames = slotFrames(in: AppDesign.MenuBarIcon.canvasSize)
        for (index, frame) in slotFrames.enumerated() {
            let path = NSBezierPath(
                roundedRect: frame,
                xRadius: AppDesign.MenuBarIcon.cornerRadius,
                yRadius: AppDesign.MenuBarIcon.cornerRadius
            )
            path.lineWidth = AppDesign.MenuBarIcon.strokeWidth

            if index < 3 {
                path.fill()
            }

            path.stroke()
        }

        return image
    }

    private static func slotFrames(in canvasSize: NSSize) -> [NSRect] {
        let squareSize = AppDesign.MenuBarIcon.squareSize
        let gap = AppDesign.MenuBarIcon.gap
        let totalWidth = (squareSize * 2) + gap
        let totalHeight = (squareSize * 2) + gap
        let originX = floor((canvasSize.width - totalWidth) / 2)
        let originY = floor((canvasSize.height - totalHeight) / 2)

        return [
            NSRect(x: originX, y: originY + squareSize + gap, width: squareSize, height: squareSize),
            NSRect(x: originX + squareSize + gap, y: originY + squareSize + gap, width: squareSize, height: squareSize),
            NSRect(x: originX, y: originY, width: squareSize, height: squareSize),
            NSRect(x: originX + squareSize + gap, y: originY, width: squareSize, height: squareSize)
        ]
    }
}

@MainActor
final class MenuBarController: NSObject, SlotMenuPresenting, NSMenuDelegate {
    private let appModel: AppModel
    private let slotStore: InMemorySlotStore
    private let permissionMonitor: SystemPermissionMonitor
    private let launchAtLoginController: LaunchAtLoginController
    private let statusItem: NSStatusItem
    private let viewDataBuilder = SlotMenuViewDataBuilder(
        previewFormatter: SlotPreviewFormatter(maxLength: AppDesign.Preview.menuMaxLength)
    )
    private var cancellables: Set<AnyCancellable> = []
    private weak var activeMenu: NSMenu?
    private var isMenuOpen = false

    init(
        appModel: AppModel,
        slotStore: InMemorySlotStore,
        permissionMonitor: SystemPermissionMonitor,
        launchAtLoginController: LaunchAtLoginController
    ) {
        self.appModel = appModel
        self.slotStore = slotStore
        self.permissionMonitor = permissionMonitor
        self.launchAtLoginController = launchAtLoginController
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        super.init()

        configureButton()
        bind()
        rebuildMenu()
    }

    private func configureButton() {
        guard let button = statusItem.button else {
            return
        }

        button.imageScaling = .scaleProportionallyDown
        button.imagePosition = .imageOnly
        button.toolTip = "SlotClip"
        button.image = MenuBarIconRenderer.makeImage()
        button.title = ""
    }

    private func bind() {
        slotStore.$records
            .sink { [weak self] _ in
                self?.rebuildMenu()
            }
            .store(in: &cancellables)

        permissionMonitor.$isTrusted
            .sink { [weak self] _ in
                self?.rebuildMenu()
            }
            .store(in: &cancellables)

        launchAtLoginController.$state
            .sink { [weak self] _ in
                self?.rebuildMenu()
            }
            .store(in: &cancellables)
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        menu.delegate = self
        let sections = viewDataBuilder.build(records: slotStore.records, isAccessibilityGranted: permissionMonitor.isTrusted)

        for section in sections {
            let previewItem = NSMenuItem(title: section.previewTitle, action: nil, keyEquivalent: "")
            previewItem.isEnabled = true
            menu.addItem(previewItem)

            let pasteItem = NSMenuItem(title: section.pasteTitle, action: #selector(pasteSlot(_:)), keyEquivalent: "")
            pasteItem.target = self
            pasteItem.isEnabled = section.isPasteEnabled
            pasteItem.representedObject = section.slotID.rawValue as NSNumber
            menu.addItem(pasteItem)

            let clearItem = NSMenuItem(title: section.clearTitle, action: #selector(clearSlot(_:)), keyEquivalent: "")
            clearItem.target = self
            clearItem.isEnabled = section.isClearEnabled
            clearItem.representedObject = section.slotID.rawValue as NSNumber
            menu.addItem(clearItem)

            if section.slotID != .four {
                menu.addItem(.separator())
            }
        }

        menu.addItem(.separator())

        let clearAllItem = NSMenuItem(title: "Clear All", action: #selector(clearAllSlots), keyEquivalent: "")
        clearAllItem.target = self
        clearAllItem.isEnabled = !slotStore.records.isEmpty
        menu.addItem(clearAllItem)

        menu.addItem(.separator())

        let showMenuItem = NSMenuItem(title: "Open Slot Menu", action: #selector(showSlotMenuFromMenu), keyEquivalent: "")
        showMenuItem.target = self
        menu.addItem(showMenuItem)

        let setupItem = NSMenuItem(title: "Set Up SlotClip", action: #selector(openSetupAssistant), keyEquivalent: "")
        setupItem.target = self
        menu.addItem(setupItem)

        let launchAtLoginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLoginItem.target = self
        launchAtLoginItem.state = launchAtLoginController.state.menuState
        launchAtLoginItem.isEnabled = launchAtLoginController.state.isToggleEnabled
        menu.addItem(launchAtLoginItem)

        if let statusTitle = launchAtLoginController.state.statusTitle {
            let statusItem = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
            statusItem.isEnabled = false
            menu.addItem(statusItem)
        }

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)

        activeMenu = menu
        statusItem.menu = menu
    }

    @objc
    private func pasteSlot(_ sender: NSMenuItem) {
        guard let slotID = sender.representedSlotID else {
            return
        }

        appModel.paste(from: slotID)
    }

    @objc
    private func clearSlot(_ sender: NSMenuItem) {
        guard let slotID = sender.representedSlotID else {
            return
        }

        appModel.clear(slotID)
    }

    @objc
    private func clearAllSlots() {
        appModel.clearAll()
    }

    @objc
    private func openSetupAssistant() {
        appModel.openSetupAssistant()
    }

    @objc
    private func showSlotMenuFromMenu() {
        showSlotMenu()
    }

    @objc
    private func toggleLaunchAtLogin() {
        appModel.toggleLaunchAtLogin()
    }

    @objc
    private func quit() {
        NSApplication.shared.terminate(nil)
    }

    func showSlotMenu() {
        if isMenuOpen {
            activeMenu?.cancelTrackingWithoutAnimation()
            return
        }

        rebuildMenu()
        statusItem.button?.performClick(nil)
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
    }
}

private extension NSMenuItem {
    var representedSlotID: SlotID? {
        guard let number = representedObject as? NSNumber else {
            return nil
        }

        return SlotID(rawValue: number.intValue)
    }
}
