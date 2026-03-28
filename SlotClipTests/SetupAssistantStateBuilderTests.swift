import XCTest
@testable import SlotClip

final class SetupAssistantStateBuilderTests: XCTestCase {
    func testBuilderAllowsFinishingWhenWorkingChecksPassEvenWithoutAutostart() {
        let builder = SetupAssistantStateBuilder()

        let state = builder.build(
            installationState: .installed,
            isAccessibilityGranted: true,
            launchAtLoginState: .unavailable,
            hotkeyConfigurationState: .ready
        )

        XCTAssertTrue(state.canFinish)
        XCTAssertTrue(state.isWorkingNow)
        XCTAssertEqual(state.primaryActionTitle, "Finish for Now")
        XCTAssertEqual(state.step(for: .launchAtLogin)?.status, .blocked)
    }

    func testBuilderMarksShortcutInstructionsCompleteWhenAccessibilityIsGranted() {
        let builder = SetupAssistantStateBuilder()

        let state = builder.build(
            installationState: .installed,
            isAccessibilityGranted: true,
            launchAtLoginState: .enabled,
            hotkeyConfigurationState: .ready
        )

        XCTAssertTrue(state.canFinish)
        XCTAssertEqual(state.step(for: .guidedTest)?.status, .complete)
    }

    func testBuilderBlocksShortcutInstructionsUntilAccessibilityIsGranted() {
        let builder = SetupAssistantStateBuilder()

        let state = builder.build(
            installationState: .installed,
            isAccessibilityGranted: false,
            launchAtLoginState: .enabled,
            hotkeyConfigurationState: .ready
        )

        XCTAssertFalse(state.canFinish)
        XCTAssertEqual(state.step(for: .guidedTest)?.status, .blocked)
    }

    func testBuilderRequiresHotkeysToBeAvailable() {
        let builder = SetupAssistantStateBuilder()

        let state = builder.build(
            installationState: .installed,
            isAccessibilityGranted: true,
            launchAtLoginState: .enabled,
            hotkeyConfigurationState: .conflict
        )

        XCTAssertFalse(state.canFinish)
        XCTAssertEqual(state.step(for: .hotkeys)?.status, .actionRequired)
    }

    func testApplicationsPathDetectionAcceptsSystemAndUserApplicationsFolders() {
        XCTAssertTrue(AppInstallationController.isApplicationsPath("/Applications/SlotClip.app"))
        XCTAssertTrue(AppInstallationController.isApplicationsPath("\(NSHomeDirectory())/Applications/SlotClip.app"))
        XCTAssertFalse(AppInstallationController.isApplicationsPath("/Users/meisennest/Downloads/SlotClip.app"))
    }
}
