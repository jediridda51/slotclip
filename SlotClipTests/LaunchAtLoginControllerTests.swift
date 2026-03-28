import Foundation
import XCTest
@testable import SlotClip

@MainActor
final class LaunchAtLoginControllerTests: XCTestCase {
    func testToggleEnablesLaunchAtLoginWhenRegistrationSucceeds() {
        let service = LaunchAtLoginServiceSpy(status: .notRegistered)
        let controller = LaunchAtLoginController(service: service)

        let result = controller.toggle()

        XCTAssertEqual(result, .launchAtLoginEnabled)
        XCTAssertEqual(controller.state, .enabled)
        XCTAssertEqual(service.registerCallCount, 1)
        XCTAssertEqual(service.unregisterCallCount, 0)
    }

    func testToggleReturnsApprovalWhenRegistrationNeedsUserConsent() {
        let service = LaunchAtLoginServiceSpy(status: .notRegistered)
        service.statusAfterRegister = .requiresApproval
        let controller = LaunchAtLoginController(service: service)

        let result = controller.toggle()

        XCTAssertEqual(result, .launchAtLoginRequiresApproval)
        XCTAssertEqual(controller.state, .requiresApproval)
    }

    func testToggleDisablesLaunchAtLoginFromEnabledState() {
        let service = LaunchAtLoginServiceSpy(status: .enabled)
        let controller = LaunchAtLoginController(service: service)

        let result = controller.toggle()

        XCTAssertEqual(result, .launchAtLoginDisabled)
        XCTAssertEqual(controller.state, .disabled)
        XCTAssertEqual(service.unregisterCallCount, 1)
    }

    func testToggleReturnsUnavailableMessageForRegistrationError() {
        let service = LaunchAtLoginServiceSpy(status: .notRegistered)
        service.registerError = NSError(domain: NSCocoaErrorDomain, code: 4, userInfo: [NSLocalizedDescriptionKey: "Not signed"])
        let controller = LaunchAtLoginController(service: service)

        let result = controller.toggle()

        XCTAssertEqual(result, .launchAtLoginUnavailable(message: "Not signed"))
        XCTAssertEqual(controller.state, .disabled)
    }
}

private final class LaunchAtLoginServiceSpy: LaunchAtLoginService {
    var registrationStatus: LaunchAtLoginRegistrationStatus
    var statusAfterRegister: LaunchAtLoginRegistrationStatus = .enabled
    var statusAfterUnregister: LaunchAtLoginRegistrationStatus = .notRegistered
    var registerError: Error?
    var unregisterError: Error?
    var registerCallCount = 0
    var unregisterCallCount = 0

    init(status: LaunchAtLoginRegistrationStatus) {
        registrationStatus = status
    }

    func register() throws {
        registerCallCount += 1

        if let registerError {
            throw registerError
        }

        registrationStatus = statusAfterRegister
    }

    func unregister() throws {
        unregisterCallCount += 1

        if let unregisterError {
            throw unregisterError
        }

        registrationStatus = statusAfterUnregister
    }
}
