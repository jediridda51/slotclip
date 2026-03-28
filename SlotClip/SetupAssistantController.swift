import AppKit
import Combine
import Foundation

enum AppInstallationState: Equatable {
    case installed
    case needsMove(currentPath: String)
}

enum SetupStepKind: String, CaseIterable, Identifiable {
    case appLocation
    case accessibility
    case hotkeys
    case launchAtLogin
    case guidedTest

    var id: String { rawValue }
}

enum SetupStepStatus: Equatable {
    case complete
    case actionRequired
    case blocked
}

struct SetupStepViewData: Equatable, Identifiable {
    let kind: SetupStepKind
    let title: String
    let detail: String
    let note: String?
    let status: SetupStepStatus

    var id: SetupStepKind { kind }
}

struct SetupAssistantState: Equatable {
    let steps: [SetupStepViewData]
    let summaryTitle: String
    let summaryDetail: String
    let primaryActionTitle: String
    let canFinish: Bool
    let isWorkingNow: Bool

    func step(for kind: SetupStepKind) -> SetupStepViewData? {
        steps.first { $0.kind == kind }
    }
}

struct SetupAssistantStateBuilder {
    func build(
        installationState: AppInstallationState,
        isAccessibilityGranted: Bool,
        launchAtLoginState: LaunchAtLoginState,
        hotkeyConfigurationState: HotkeyConfigurationState
    ) -> SetupAssistantState {
        let installStep = buildInstallStep(for: installationState)
        let accessibilityStep = buildAccessibilityStep(isGranted: isAccessibilityGranted)
        let hotkeyStep = buildHotkeyStep(for: hotkeyConfigurationState)
        let launchStep = buildLaunchStep(for: launchAtLoginState)
        let guidedStep = buildGuidedStep(isAccessibilityGranted: isAccessibilityGranted)

        let isWorkingNow = installStep.status == .complete &&
            accessibilityStep.status == .complete &&
            hotkeyStep.status == .complete

        let canFinish = isWorkingNow
        let primaryActionTitle = launchStep.status == .complete ? "Finish Setup" : "Finish for Now"

        let summary: (title: String, detail: String)
        switch (isWorkingNow, launchStep.status) {
        case (true, .complete):
            summary = (
                title: "SlotClip is ready.",
                detail: "It is installed, allowed and checked. From here on it should stay out of your way."
            )
        case (true, _):
            summary = (
                title: "SlotClip works now.",
                detail: "Copying and pasting with slots is ready. Automatic start still needs one more step if you want it fully hands-off."
            )
        default:
            summary = (
                title: "A few quick steps are still missing.",
                detail: "Follow the cards below from top to bottom. Each card turns green as soon as SlotClip is ready for that part."
            )
        }

        return SetupAssistantState(
            steps: [installStep, accessibilityStep, hotkeyStep, launchStep, guidedStep],
            summaryTitle: summary.title,
            summaryDetail: summary.detail,
            primaryActionTitle: primaryActionTitle,
            canFinish: canFinish,
            isWorkingNow: isWorkingNow
        )
    }

    private func buildInstallStep(for state: AppInstallationState) -> SetupStepViewData {
        switch state {
        case .installed:
            return SetupStepViewData(
                kind: .appLocation,
                title: "Put SlotClip in Applications",
                detail: "SlotClip is already in Applications. That is the right place for a small always-on utility.",
                note: nil,
                status: .complete
            )
        case .needsMove(let currentPath):
            return SetupStepViewData(
                kind: .appLocation,
                title: "Put SlotClip in Applications",
                detail: "Move SlotClip into Applications, then open it again from there.",
                note: currentPath,
                status: .actionRequired
            )
        }
    }

    private func buildAccessibilityStep(isGranted: Bool) -> SetupStepViewData {
        SetupStepViewData(
            kind: .accessibility,
            title: "Allow SlotClip to control copy and paste",
            detail: isGranted
                ? "Accessibility access is on. SlotClip can now use its shortcuts across your apps."
                : "Open the Accessibility list, switch SlotClip on, then come back and check again.",
            note: isGranted
                ? nil
                : "If this card stays yellow after you switched it on, reset SlotClip in Accessibility and add /Applications/SlotClip.app again. macOS sometimes ties this permission to an older app build.",
            status: isGranted ? .complete : .actionRequired
        )
    }

    private func buildLaunchStep(for state: LaunchAtLoginState) -> SetupStepViewData {
        switch state {
        case .enabled:
            return SetupStepViewData(
                kind: .launchAtLogin,
                title: "Start SlotClip when you sign in",
                detail: "Automatic start is already on.",
                note: nil,
                status: .complete
            )
        case .disabled:
            return SetupStepViewData(
                kind: .launchAtLogin,
                title: "Start SlotClip when you sign in",
                detail: "Turn this on if you want SlotClip to always be there without opening it yourself.",
                note: nil,
                status: .actionRequired
            )
        case .requiresApproval:
            return SetupStepViewData(
                kind: .launchAtLogin,
                title: "Start SlotClip when you sign in",
                detail: "macOS is waiting for your approval in Login Items.",
                note: "Open Login Items, allow SlotClip, then check again.",
                status: .actionRequired
            )
        case .unavailable:
            return SetupStepViewData(
                kind: .launchAtLogin,
                title: "Start SlotClip when you sign in",
                detail: "This build cannot switch automatic start on by itself.",
                note: "You can still use SlotClip now. For automatic start, add it in Login Items manually or use a signed release later.",
                status: .blocked
            )
        }
    }

    private func buildHotkeyStep(for state: HotkeyConfigurationState) -> SetupStepViewData {
        switch state {
        case .ready:
            return SetupStepViewData(
                kind: .hotkeys,
                title: "Keyboard shortcuts are ready",
                detail: "Copy uses \(AppDesign.Shortcut.copySlotLabel(.one)) to \(AppDesign.Shortcut.copySlotLabel(.four)). Paste uses \(AppDesign.Shortcut.pasteSlotLabel(.one)) to \(AppDesign.Shortcut.pasteSlotLabel(.four)).",
                note: "Press \(AppDesign.Shortcut.quickActionLabel), then C to choose a slot for saving selected text, or V to choose a slot to paste.",
                status: .complete
            )
        case .conflict:
            return SetupStepViewData(
                kind: .hotkeys,
                title: "Another app is blocking SlotClip shortcuts",
                detail: "SlotClip could not claim one or more shortcuts on startup.",
                note: "Close the other app or change the conflicting shortcut, then relaunch SlotClip. Copy uses \(AppDesign.Shortcut.copySlotLabel(.one)) to \(AppDesign.Shortcut.copySlotLabel(.four)). The quick picker uses \(AppDesign.Shortcut.quickActionLabel).",
                status: .actionRequired
            )
        }
    }

    private func buildGuidedStep(isAccessibilityGranted: Bool) -> SetupStepViewData {
        let status: SetupStepStatus = isAccessibilityGranted ? .complete : .blocked

        return SetupStepViewData(
            kind: .guidedTest,
            title: "Try the shortcuts once",
            detail: "Save selected text with \(AppDesign.Shortcut.copySlotLabel(.one)) and paste it with \(AppDesign.Shortcut.pasteSlotLabel(.one)). Slots 2 to 4 work the same way.",
            note: "For a picker, press \(AppDesign.Shortcut.quickActionLabel), then C to choose a slot to overwrite or V to choose a slot to paste. You can also check slots from the menu bar.",
            status: status
        )
    }
}

protocol CommandCopying {
    func copy(_ command: String)
}

struct PasteboardCommandCopier: CommandCopying {
    func copy(_ command: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(command, forType: .string)
    }
}

@MainActor
final class AppInstallationController: ObservableObject {
    @Published private(set) var state: AppInstallationState

    private let bundleURLProvider: () -> URL
    private let workspace: NSWorkspace
    private let commandCopier: CommandCopying

    init(
        bundleURLProvider: @escaping () -> URL = { Bundle.main.bundleURL },
        workspace: NSWorkspace = .shared,
        commandCopier: CommandCopying = PasteboardCommandCopier()
    ) {
        self.bundleURLProvider = bundleURLProvider
        self.workspace = workspace
        self.commandCopier = commandCopier
        self.state = Self.state(for: bundleURLProvider().path)
    }

    func refresh() {
        state = Self.state(for: bundleURLProvider().path)
    }

    func revealCurrentApp() {
        workspace.activateFileViewerSelecting([bundleURLProvider()])
    }

    func openApplicationsFolder() {
        workspace.open(URL(fileURLWithPath: "/Applications", isDirectory: true))
    }

    func copyInstallCommand() {
        let source = bundleURLProvider().path.shellQuoted
        let destination = "/Applications/\(bundleURLProvider().lastPathComponent)".shellQuoted
        commandCopier.copy("ditto \(source) \(destination) && open \(destination)")
    }

    var currentPath: String? {
        switch state {
        case .installed:
            return nil
        case .needsMove(let currentPath):
            return currentPath
        }
    }

    nonisolated static func isApplicationsPath(_ path: String) -> Bool {
        let standardizedPath = NSString(string: path).standardizingPath
        let userApplicationsPath = NSString(string: "~/Applications").expandingTildeInPath

        return standardizedPath.hasPrefix("/Applications/") || standardizedPath.hasPrefix("\(userApplicationsPath)/")
    }

    nonisolated private static func state(for path: String) -> AppInstallationState {
        if isApplicationsPath(path) {
            return .installed
        }

        return .needsMove(currentPath: NSString(string: path).standardizingPath)
    }
}

@MainActor
final class SetupAssistantController: ObservableObject {
    @Published private(set) var state: SetupAssistantState
    @Published private(set) var copiedMessage: String?

    weak var slotMenuPresenter: SlotMenuPresenting?

    private var hotkeyConfigurationState: HotkeyConfigurationState = .ready
    private let permissionMonitor: SystemPermissionMonitor
    private let launchAtLoginController: LaunchAtLoginController
    private let installationController: AppInstallationController
    private let workspace: NSWorkspace
    private let commandCopier: CommandCopying
    private let stateBuilder = SetupAssistantStateBuilder()
    private var cancellables: Set<AnyCancellable> = []

    init(
        permissionMonitor: SystemPermissionMonitor,
        launchAtLoginController: LaunchAtLoginController,
        installationController: AppInstallationController,
        workspace: NSWorkspace = .shared,
        commandCopier: CommandCopying = PasteboardCommandCopier()
    ) {
        self.permissionMonitor = permissionMonitor
        self.launchAtLoginController = launchAtLoginController
        self.installationController = installationController
        self.workspace = workspace
        self.commandCopier = commandCopier
        self.state = stateBuilder.build(
            installationState: installationController.state,
            isAccessibilityGranted: permissionMonitor.isTrusted,
            launchAtLoginState: launchAtLoginController.state,
            hotkeyConfigurationState: hotkeyConfigurationState
        )

        bind()
    }

    var shouldShowOnLaunch: Bool {
        !state.isWorkingNow
    }

    var canFinish: Bool {
        state.canFinish
    }

    var currentInstallPath: String? {
        installationController.currentPath
    }

    var launchActionTitle: String {
        launchAtLoginController.state == .enabled ? "Turn Off" : "Turn On Now"
    }

    var showsLaunchToggle: Bool {
        launchAtLoginController.state == .disabled
    }

    func refresh() {
        copiedMessage = nil
        installationController.refresh()
        _ = permissionMonitor.refresh(promptIfNeeded: false)
        launchAtLoginController.refresh()
        updateDerivedState()
    }

    func openAccessibilitySettings() {
        permissionMonitor.openSystemSettings()
    }

    func requestAccessibilityAccess() {
        copiedMessage = nil
        _ = permissionMonitor.refresh(promptIfNeeded: true)

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            self?.refresh()
        }
    }

    func openLoginItemsSettings() {
        guard let url = URL(string: Self.loginItemsSettingsURLString) else {
            return
        }

        workspace.open(url)
    }

    func openApplicationsFolder() {
        installationController.openApplicationsFolder()
    }

    func revealCurrentApp() {
        installationController.revealCurrentApp()
    }

    func copyInstallCommand() {
        installationController.copyInstallCommand()
        copiedMessage = "Install command copied."
    }

    func copyAccessibilityCommand() {
        commandCopier.copy(Self.accessibilitySettingsCommand)
        copiedMessage = "Accessibility command copied."
    }

    func copyAccessibilityResetCommand() {
        commandCopier.copy(Self.accessibilityResetCommand)
        copiedMessage = "Accessibility reset command copied."
    }

    func copyLoginItemsCommand() {
        commandCopier.copy(Self.loginItemsSettingsCommand)
        copiedMessage = "Login Items command copied."
    }

    func toggleLaunchAtLogin() {
        _ = launchAtLoginController.toggle()
        updateDerivedState()
    }

    func openSlotMenu() {
        slotMenuPresenter?.showSlotMenu()
    }

    func setHotkeyConflict() {
        guard hotkeyConfigurationState != .conflict else {
            return
        }

        hotkeyConfigurationState = .conflict
        updateDerivedState()
    }

    func clearHotkeyConflict() {
        guard hotkeyConfigurationState != .ready else {
            return
        }

        hotkeyConfigurationState = .ready
        updateDerivedState()
    }

    private func bind() {
        permissionMonitor.$isTrusted
            .sink { [weak self] _ in
                self?.updateDerivedState()
            }
            .store(in: &cancellables)

        launchAtLoginController.$state
            .sink { [weak self] _ in
                self?.updateDerivedState()
            }
            .store(in: &cancellables)

        installationController.$state
            .sink { [weak self] _ in
                self?.updateDerivedState()
            }
            .store(in: &cancellables)
    }

    private func updateDerivedState() {
        state = stateBuilder.build(
            installationState: installationController.state,
            isAccessibilityGranted: permissionMonitor.isTrusted,
            launchAtLoginState: launchAtLoginController.state,
            hotkeyConfigurationState: hotkeyConfigurationState
        )
    }

    private static let accessibilitySettingsCommand =
        "open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'"
    private static let accessibilityResetCommand =
        "tccutil reset Accessibility com.example.SlotClip && pkill -x SlotClip 2>/dev/null || true && open -na '/Applications/SlotClip.app'"
    private static let loginItemsSettingsURLString = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
    private static let loginItemsSettingsCommand = "open '\(loginItemsSettingsURLString)'"
}

private extension String {
    var shellQuoted: String {
        let escaped = replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)'"
    }
}
