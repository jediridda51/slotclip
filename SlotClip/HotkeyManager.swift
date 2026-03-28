import Carbon
import Foundation

enum HotkeyManagerError: Error, Equatable {
    case registrationFailed(status: OSStatus)
}

protocol HotkeyManager: AnyObject {
    func registerHandlers(
        copyHandler: @escaping (SlotID) -> Void,
        pasteHandler: @escaping (SlotID) -> Void,
        quickActionHandler: @escaping () -> Void
    ) throws
    func unregisterAll()
}

final class CarbonHotkeyManager: HotkeyManager {
    private enum Registration: UInt32, CaseIterable {
        case copyOne = 1
        case copyTwo
        case copyThree
        case copyFour
        case pasteOne
        case pasteTwo
        case pasteThree
        case pasteFour
        case quickAction

        var hotKeyID: EventHotKeyID {
            EventHotKeyID(signature: 0x53434C50, id: rawValue)
        }

        var keyCode: UInt32 {
            switch self {
            case .copyOne, .pasteOne:
                return UInt32(kVK_ANSI_1)
            case .copyTwo, .pasteTwo:
                return UInt32(kVK_ANSI_2)
            case .copyThree, .pasteThree:
                return UInt32(kVK_ANSI_3)
            case .copyFour, .pasteFour:
                return UInt32(kVK_ANSI_4)
            case .quickAction:
                return UInt32(kVK_Space)
            }
        }

        var modifiers: UInt32 {
            switch self {
            case .copyOne, .copyTwo, .copyThree, .copyFour:
                return UInt32(cmdKey | controlKey)
            case .pasteOne, .pasteTwo, .pasteThree, .pasteFour:
                return UInt32(cmdKey | optionKey)
            case .quickAction:
                return UInt32(cmdKey | shiftKey)
            }
        }

        var slotID: SlotID? {
            switch self {
            case .copyOne, .pasteOne:
                return .one
            case .copyTwo, .pasteTwo:
                return .two
            case .copyThree, .pasteThree:
                return .three
            case .copyFour, .pasteFour:
                return .four
            case .quickAction:
                return nil
            }
        }

        var isCopy: Bool {
            switch self {
            case .copyOne, .copyTwo, .copyThree, .copyFour:
                return true
            case .pasteOne, .pasteTwo, .pasteThree, .pasteFour, .quickAction:
                return false
            }
        }

        var isRequired: Bool {
            self != .quickAction
        }
    }

    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private var actions: [UInt32: () -> Void] = [:]

    func registerHandlers(
        copyHandler: @escaping (SlotID) -> Void,
        pasteHandler: @escaping (SlotID) -> Void,
        quickActionHandler: @escaping () -> Void
    ) throws {
        unregisterAll()
        try installEventHandlerIfNeeded()

        for registration in Registration.allCases {
            switch registration {
            case .quickAction:
                actions[registration.rawValue] = quickActionHandler
            default:
                guard let slotID = registration.slotID else {
                    continue
                }

                actions[registration.rawValue] = registration.isCopy
                    ? { copyHandler(slotID) }
                    : { pasteHandler(slotID) }
            }

            let hotKeyID = registration.hotKeyID
            var hotKeyRef: EventHotKeyRef?

            let status = RegisterEventHotKey(
                registration.keyCode,
                registration.modifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &hotKeyRef
            )

            if status == noErr, let hotKeyRef {
                hotKeyRefs.append(hotKeyRef)
                continue
            }

            if registration.isRequired {
                unregisterAll()
                throw HotkeyManagerError.registrationFailed(status: status)
            }

            actions.removeValue(forKey: registration.rawValue)
        }
    }

    func unregisterAll() {
        for hotKeyRef in hotKeyRefs {
            UnregisterEventHotKey(hotKeyRef)
        }

        hotKeyRefs.removeAll()
        actions.removeAll()

        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    private func installEventHandlerIfNeeded() throws {
        guard eventHandlerRef == nil else {
            return
        }

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.handleEvent,
            1,
            &eventType,
            UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque()),
            &eventHandlerRef
        )

        guard status == noErr else {
            throw HotkeyManagerError.registrationFailed(status: status)
        }
    }

    private static let handleEvent: EventHandlerUPP = { _, eventRef, userData in
        guard let eventRef, let userData else {
            return OSStatus(eventNotHandledErr)
        }

        let hotkeyManager = Unmanaged<CarbonHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
        var hotKeyID = EventHotKeyID()

        let status = GetEventParameter(
            eventRef,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )

        guard status == noErr else {
            return status
        }

        if let action = hotkeyManager.actions[hotKeyID.id] {
            action()
            return noErr
        }

        return OSStatus(eventNotHandledErr)
    }
}
