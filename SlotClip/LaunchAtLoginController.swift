import Combine
import Foundation
import ServiceManagement

enum LaunchAtLoginControllerError: Error {
    case unexpectedState
}

protocol LaunchAtLoginService {
    var registrationStatus: LaunchAtLoginRegistrationStatus { get }
    func register() throws
    func unregister() throws
}

enum LaunchAtLoginRegistrationStatus {
    case enabled
    case notRegistered
    case requiresApproval
    case notFound
}

@MainActor
protocol LaunchAtLoginControlling: AnyObject {
    var state: LaunchAtLoginState { get }
    func refresh()
    func toggle() -> SlotActionResult
}

struct SMAppServiceAdapter: LaunchAtLoginService {
    private let service: SMAppService

    init(service: SMAppService = .mainApp) {
        self.service = service
    }

    var registrationStatus: LaunchAtLoginRegistrationStatus {
        switch service.status {
        case .enabled:
            return .enabled
        case .notRegistered:
            return .notRegistered
        case .requiresApproval:
            return .requiresApproval
        case .notFound:
            return .notFound
        @unknown default:
            return .notFound
        }
    }

    func register() throws {
        try service.register()
    }

    func unregister() throws {
        try service.unregister()
    }
}

@MainActor
final class LaunchAtLoginController: ObservableObject, LaunchAtLoginControlling {
    @Published private(set) var state: LaunchAtLoginState

    private let service: LaunchAtLoginService

    init(service: LaunchAtLoginService = SMAppServiceAdapter()) {
        self.service = service
        self.state = LaunchAtLoginController.map(service.registrationStatus)
    }

    func refresh() {
        state = Self.map(service.registrationStatus)
    }

    func toggle() -> SlotActionResult {
        do {
            switch state {
            case .enabled, .requiresApproval:
                try service.unregister()
                refresh()
                return .launchAtLoginDisabled
            case .disabled:
                try service.register()
                refresh()

                switch state {
                case .enabled:
                    return .launchAtLoginEnabled
                case .requiresApproval:
                    return .launchAtLoginRequiresApproval
                case .disabled, .unavailable:
                    throw LaunchAtLoginControllerError.unexpectedState
                }
            case .unavailable:
                return .launchAtLoginUnavailable(message: "Launch at Login needs a signed app bundle.")
            }
        } catch {
            refresh()
            return .launchAtLoginUnavailable(message: Self.message(for: error))
        }
    }

    private static func map(_ status: LaunchAtLoginRegistrationStatus) -> LaunchAtLoginState {
        switch status {
        case .enabled:
            return .enabled
        case .notRegistered:
            return .disabled
        case .requiresApproval:
            return .requiresApproval
        case .notFound:
            return .unavailable
        }
    }

    private static func message(for error: Error) -> String {
        let nsError = error as NSError

        switch nsError.code {
        case kSMErrorInvalidSignature:
            return "Launch at Login needs a properly signed app bundle."
        case kSMErrorLaunchDeniedByUser:
            return "Launch at Login needs approval in System Settings."
        default:
            return nsError.localizedDescription
        }
    }
}
