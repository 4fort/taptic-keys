import AppKit
import ApplicationServices
import TapticKeysCore

/// Low-overhead passive `CGEventTap` listener for global keystrokes.
final class KeyEventMonitor {
    private static let systemDefinedEventRawValue: UInt32 = 14
    private static let auxControlButtonsSubtype: Int16 = 8

    private let engine: TapticEngine
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var pressedModifierBits: UInt16 = 0

    var isEnabled: Bool = true
    var triggerOnKeyUp: Bool = false
    var useDistinctHeavyKeys: Bool = true
    var strength: TapticEngine.Strength = .firm {
        didSet {
            if strength != oldValue {
                recomputeResolvedPulses()
            }
        }
    }
    var profile: TapticEngine.Profile = .pebble {
        didSet {
            guard profile != .custom else { return }
            keyDownPulse = profile.keyDownPulse
            heavyKeyPulse = profile.heavyKeyPulse
            keyUpPulse = profile.keyUpPulse
        }
    }
    private var keyDownPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.keyDownPulse {
        didSet { resolvedKeyDownPulse = engine.resolvedPulse(from: keyDownPulse, strength: strength) }
    }
    private var heavyKeyPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.heavyKeyPulse {
        didSet { resolvedHeavyKeyPulse = engine.resolvedPulse(from: heavyKeyPulse, strength: strength) }
    }
    private var keyUpPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.keyUpPulse {
        didSet { resolvedKeyUpPulse = engine.resolvedPulse(from: keyUpPulse, strength: strength) }
    }

    private(set) var resolvedKeyDownPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.keyDownPulse
    private(set) var resolvedHeavyKeyPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.heavyKeyPulse
    private(set) var resolvedKeyUpPulse: TapticEngine.Pulse = TapticEngine.Profile.pebble.keyUpPulse

    @inline(__always)
    private static func isHeavyKey(_ keyCode: Int64) -> Bool {
        switch keyCode {
        case 36, 48, 49, 51, 53...63, 76, 117, 179:
            true
        default:
            false
        }
    }

    @inline(__always)
    private static func modifierInfo(for keyCode: Int64) -> (bit: UInt16, mask: CGEventFlags)? {
        switch keyCode {
        case 54: (1 << 0, .maskCommand)
        case 55: (1 << 1, .maskCommand)
        case 56: (1 << 2, .maskShift)
        case 58: (1 << 4, .maskAlternate)
        case 59: (1 << 5, .maskControl)
        case 60: (1 << 6, .maskShift)
        case 61: (1 << 7, .maskAlternate)
        case 62: (1 << 8, .maskControl)
        case 63: (1 << 9, .maskSecondaryFn)
        case 179: (1 << 10, .maskSecondaryFn)
        default: nil
        }
    }

    private static let capsLockBit: UInt16 = 1 << 3

    private var customTuning: TapticEngine.CustomTuning = TapticEngine.CustomTuning()

    var onDebugEvent: ((String) -> Void)?

    /// Applies a persisted `Config` snapshot to the active event monitor.
    func apply(_ config: TapticPreferences.Config) {
        isEnabled = config.isEnabled
        triggerOnKeyUp = config.triggerOnKeyUp
        useDistinctHeavyKeys = config.useDistinctHeavyKeys
        strength = config.strength
        customTuning = config.customTuning
        profile = config.profile
        if config.profile == .custom {
            keyDownPulse = TapticEngine.Pulse(
                primaryID: config.keyDownActuationID,
                secondaryID: config.customKeyDownSecondaryID,
                secondaryDelayMs: config.customKeyDownSecondaryDelayMs
            )
            heavyKeyPulse = TapticEngine.Pulse(
                primaryID: config.heavyKeyActuationID,
                secondaryID: config.customHeavySecondaryID,
                secondaryDelayMs: config.customHeavySecondaryDelayMs
            )
            keyUpPulse = TapticEngine.Pulse(primaryID: config.keyUpActuationID)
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
            keyDownActuationID: keyDownPulse.primaryID,
            heavyKeyActuationID: heavyKeyPulse.primaryID,
            keyUpActuationID: keyUpPulse.primaryID,
            customTuning: customTuning,
            customKeyDownSecondaryID: keyDownPulse.secondaryID,
            customKeyDownSecondaryDelayMs: keyDownPulse.secondaryDelayMs,
            customHeavySecondaryID: heavyKeyPulse.secondaryID,
            customHeavySecondaryDelayMs: heavyKeyPulse.secondaryDelayMs
        )
    }

    var isRunning: Bool {
        eventTap != nil
    }

    init(engine: TapticEngine) {
        self.engine = engine
        recomputeResolvedPulses()
    }

    private func recomputeResolvedPulses() {
        resolvedKeyDownPulse = engine.resolvedPulse(from: keyDownPulse, strength: strength)
        resolvedHeavyKeyPulse = engine.resolvedPulse(from: heavyKeyPulse, strength: strength)
        resolvedKeyUpPulse = engine.resolvedPulse(from: keyUpPulse, strength: strength)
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
        pressedModifierBits = 0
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

        switch type {
        case .keyDown:
            // Ignore key-repeat events while a key is held down.
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            triggerKeyDown(for: keyCode)
        case .keyUp:
            if triggerOnKeyUp {
                engine.trigger(resolvedPulse: resolvedKeyUpPulse)
            }
        case .flagsChanged:
            handleFlagsChanged(event)
        default:
            if type.rawValue == Self.systemDefinedEventRawValue {
                handleSystemDefined(event)
            }
        }
    }

    @inline(__always)
    private func triggerKeyDown(for keyCode: Int64) {
        let isHeavy = useDistinctHeavyKeys && Self.isHeavyKey(keyCode)
        let resolved = isHeavy ? resolvedHeavyKeyPulse : resolvedKeyDownPulse
        engine.trigger(resolvedPulse: resolved)
        if let onDebugEvent {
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
            if (pressedModifierBits & Self.capsLockBit) != 0 {
                pressedModifierBits &= ~Self.capsLockBit
                if triggerOnKeyUp {
                    engine.trigger(resolvedPulse: resolvedKeyUpPulse)
                }
            } else {
                pressedModifierBits |= Self.capsLockBit
                triggerKeyDown(for: keyCode)
            }
            return
        }

        guard let info = Self.modifierInfo(for: keyCode) else { return }

        if !event.flags.contains(info.mask) || (pressedModifierBits & info.bit) != 0 {
            pressedModifierBits &= ~info.bit
            if triggerOnKeyUp {
                engine.trigger(resolvedPulse: resolvedKeyUpPulse)
            }
        } else {
            pressedModifierBits |= info.bit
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
            engine.trigger(resolvedPulse: resolvedKeyDownPulse)
        } else if keyState == 0x0B && triggerOnKeyUp {
            engine.trigger(resolvedPulse: resolvedKeyUpPulse)
        }
    }
}
