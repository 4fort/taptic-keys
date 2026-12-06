import ApplicationServices
import CoreFoundation
import Foundation

/// Low-overhead passive `CGEventTap` listener for global keystrokes.
final class KeyEventMonitor {
    private static let heavyKeyCodes: Set<Int64> = [
        36,  // Return
        48,  // Tab
        49,  // Space
        51,  // Delete (Backspace)
        53,  // Escape
        76,  // Keypad Enter
        117  // Forward Delete
    ]

    private let engine: TapticEngine
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    var isEnabled: Bool = true
    var triggerOnKeyUp: Bool = false
    var useDistinctHeavyKeys: Bool = true
    var profile: TapticEngine.Profile = .crisp {
        didSet {
            guard profile != .custom else { return }
            keyDownActuationID = profile.keyDownID
            heavyKeyActuationID = profile.heavyKeyID
            keyUpActuationID = profile.keyUpID
        }
    }
    var keyDownActuationID: Int32 = TapticEngine.Profile.crisp.keyDownID
    var heavyKeyActuationID: Int32 = TapticEngine.Profile.crisp.heavyKeyID
    var keyUpActuationID: Int32 = TapticEngine.Profile.crisp.keyUpID

    var isRunning: Bool {
        eventTap != nil
    }

    init(engine: TapticEngine) {
        self.engine = engine
    }

    deinit {
        stop()
    }

    static func hasAccessibilityPermission(prompt: Bool) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    func start() -> Bool {
        if eventTap != nil {
            return true
        }

        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let monitor = Unmanaged<KeyEventMonitor>.fromOpaque(userInfo).takeUnretainedValue()
                monitor.handleEvent(type: type, event: event)
                return Unmanaged.passUnretained(event)
            },
            userInfo: selfPtr
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    @inline(__always)
    private func handleEvent(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return
        }

        guard isEnabled else { return }

        if type == .keyDown {
            // Ignore key-repeat events while a key is held down.
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let isHeavy = useDistinctHeavyKeys && Self.heavyKeyCodes.contains(keyCode)
            let actuationID = isHeavy ? heavyKeyActuationID : keyDownActuationID
            engine.trigger(actuationID: actuationID)
        } else if type == .keyUp && triggerOnKeyUp {
            engine.trigger(actuationID: keyUpActuationID)
        }
    }
}
