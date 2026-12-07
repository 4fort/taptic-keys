import AppKit
import ApplicationServices
import CoreFoundation
import Foundation
import TapticKeysCore

/// Low-overhead passive `CGEventTap` listener for global keystrokes.
final class KeyEventMonitor {
    private static let systemDefinedEventRawValue: UInt32 = 14
    private static let auxControlButtonsSubtype: Int16 = 8

    private static let heavyKeyCodes: Set<Int64> = [
        36,  // Return
        48,  // Tab
        49,  // Space
        51,  // Delete (Backspace)
        53,  // Escape
        54,  // Right Command
        55,  // Left Command
        56,  // Left Shift
        57,  // Caps Lock
        58,  // Left Option
        59,  // Left Control
        60,  // Right Shift
        61,  // Right Option
        62,  // Right Control
        63,  // Fn / Globe
        76,  // Keypad Enter
        117, // Forward Delete
        179  // Globe / Fn (Apple Silicon)
    ]

    private static let modifierMasksByKeyCode: [Int64: CGEventFlags] = [
        54: .maskCommand,
        55: .maskCommand,
        56: .maskShift,
        60: .maskShift,
        58: .maskAlternate,
        61: .maskAlternate,
        59: .maskControl,
        62: .maskControl,
        63: .maskSecondaryFn,
        179: .maskSecondaryFn
    ]

    private let engine: TapticEngine
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var pressedModifiers: Set<Int64> = []

    var isEnabled: Bool = true
    var triggerOnKeyUp: Bool = false
    var useDistinctHeavyKeys: Bool = true
    var strength: TapticEngine.Strength = .firm
    var profile: TapticEngine.Profile = .pebble {
        didSet {
            guard profile != .custom else { return }
            keyDownPulse = profile.keyDownPulse
            heavyKeyPulse = profile.heavyKeyPulse
            keyUpPulse = profile.keyUpPulse
        }
    }
    var keyDownPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.keyDownPulse
    var heavyKeyPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.heavyKeyPulse
    var keyUpPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.keyUpPulse

    var keyDownActuationID: Int32 {
        get { keyDownPulse.primaryID }
        set { keyDownPulse = TapticEngine.Pulse(primaryID: newValue) }
    }

    var heavyKeyActuationID: Int32 {
        get { heavyKeyPulse.primaryID }
        set { heavyKeyPulse = TapticEngine.Pulse(primaryID: newValue) }
    }

    var keyUpActuationID: Int32 {
        get { keyUpPulse.primaryID }
        set { keyUpPulse = TapticEngine.Pulse(primaryID: newValue) }
    }

    var onDebugEvent: ((String) -> Void)?

    /// Applies a persisted `Config` snapshot to the active event monitor.
    func apply(_ config: TapticPreferences.Config) {
        isEnabled = config.isEnabled
        triggerOnKeyUp = config.triggerOnKeyUp
        useDistinctHeavyKeys = config.useDistinctHeavyKeys
        strength = config.strength
        profile = config.profile
        if config.profile == .custom {
            keyDownActuationID = config.keyDownActuationID
            heavyKeyActuationID = config.heavyKeyActuationID
            keyUpActuationID = config.keyUpActuationID
        }
    }

    /// Captures the monitor's current settings as a `Config` snapshot.
    func currentConfig() -> TapticPreferences.Config {
        TapticPreferences.Config(
            isEnabled: isEnabled,
            profile: profile,
            strength: strength,
            triggerOnKeyUp: triggerOnKeyUp,
            useDistinctHeavyKeys: useDistinctHeavyKeys,
            keyDownActuationID: keyDownActuationID,
            heavyKeyActuationID: heavyKeyActuationID,
            keyUpActuationID: keyUpActuationID
        )
    }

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
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << Self.systemDefinedEventRawValue)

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
        pressedModifiers.removeAll()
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
            triggerKeyDown(for: keyCode)
        } else if type == .keyUp {
            if triggerOnKeyUp {
                engine.trigger(keyUpPulse, strength: strength)
            }
        } else if type == .flagsChanged {
            handleFlagsChanged(event)
        } else if type.rawValue == Self.systemDefinedEventRawValue {
            handleSystemDefined(event)
        }
    }

    @inline(__always)
    private func triggerKeyDown(for keyCode: Int64) {
        let isHeavy = useDistinctHeavyKeys && Self.heavyKeyCodes.contains(keyCode)
        let pulse = isHeavy ? heavyKeyPulse : keyDownPulse
        engine.trigger(pulse, strength: strength)
        if let onDebugEvent {
            let resolved = engine.resolvedPulse(from: pulse, strength: strength)
            if let secondary = resolved.secondaryID {
                onDebugEvent("keyDown code=\(keyCode) id=\(resolved.primaryID)+\(secondary)")
            } else {
                onDebugEvent("keyDown code=\(keyCode) id=\(resolved.primaryID)")
            }
        }
    }

    @inline(__always)
    private func handleFlagsChanged(_ event: CGEvent) {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        if keyCode == 57 {
            // Caps Lock toggles its flag only on press, and fires flagsChanged on both press and release.
            if pressedModifiers.contains(keyCode) {
                pressedModifiers.remove(keyCode)
                if triggerOnKeyUp {
                    engine.trigger(keyUpPulse, strength: strength)
                }
            } else {
                pressedModifiers.insert(keyCode)
                triggerKeyDown(for: keyCode)
            }
            return
        }

        guard let mask = Self.modifierMasksByKeyCode[keyCode] else { return }

        if !event.flags.contains(mask) || pressedModifiers.contains(keyCode) {
            pressedModifiers.remove(keyCode)
            if triggerOnKeyUp {
                engine.trigger(keyUpPulse, strength: strength)
            }
        } else {
            pressedModifiers.insert(keyCode)
            triggerKeyDown(for: keyCode)
        }
    }

    @inline(__always)
    private func handleSystemDefined(_ event: CGEvent) {
        guard let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == Self.auxControlButtonsSubtype else {
            return
        }

        let data1 = nsEvent.data1
        let keyState = (data1 & 0xFF00) >> 8
        let isRepeat = (data1 & 0x01) != 0

        if keyState == 0x0A && !isRepeat {
            engine.trigger(keyDownPulse, strength: strength)
        } else if keyState == 0x0B && triggerOnKeyUp {
            engine.trigger(keyUpPulse, strength: strength)
        }
    }
}
