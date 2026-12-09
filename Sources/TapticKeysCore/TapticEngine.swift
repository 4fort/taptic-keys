import Darwin
import Foundation

/// Direct, low-latency wrapper around macOS's private `MultitouchSupport.framework` actuator API.
/// Keeps an open `MTActuatorRef` so per-keystroke calls incur no allocation or lookup overhead.
public final class TapticEngine {
    /// Hardware actuation IDs supported by Apple Force Touch trackpads.
    public static let supportedActuationIDs: [Int32] = [15, 16, 1, 2, 3, 4, 5, 6]

    /// Actuation IDs ordered from lightest to strongest tactile click.
    private static let intensityLadder: [Int32] = [15, 1, 2, 3, 4, 5, 6]

    /// A single or double-tap tactile waveform specification.
    public struct Pulse: Equatable {
        /// Primary actuation ID fired immediately on the key event.
        public let primaryID: Int32
        /// Optional follow-up actuation ID for clicky or reinforced mechanical profiles.
        public let secondaryID: Int32?
        /// Delay in milliseconds before firing `secondaryID`.
        public let secondaryDelayMs: Int

        public init(primaryID: Int32, secondaryID: Int32? = nil, secondaryDelayMs: Int = 14) {
            self.primaryID = primaryID
            self.secondaryID = secondaryID
            self.secondaryDelayMs = secondaryDelayMs
        }
    }

    /// Normalized 3-axis coordinates (`0...1`) for the interactive Custom Profile Studio.
    public struct CustomTuning: Equatable {
        /// Vertical slider (`0` = lightest `ID 15`, `1` = heaviest `ID 6`).
        public var intensity: Double
        /// Horizontal pad axis (`0` = clean single tap, `1` = bold double-tap).
        public var padX: Double
        /// Vertical pad axis (`0` = wide resonant pulse, `1` = tight sharp pulse).
        public var padY: Double

        public init(intensity: Double = 0.5, padX: Double = 0.5, padY: Double = 0.5) {
            self.intensity = Self.clamped(intensity)
            self.padX = Self.clamped(padX)
            self.padY = Self.clamped(padY)
        }

        private static func clamped(_ value: Double) -> Double {
            min(max(value, 0.0), 1.0)
        }
    }

    /// Maps normalized Custom Studio coordinates onto real Force Touch hardware pulses.
    public static func customPulses(for tuning: CustomTuning) -> (keyDown: Pulse, heavyKey: Pulse, keyUp: Pulse) {
        let ladder = intensityLadder
        let maxIdx = ladder.count - 1
        let clampedIntensity = min(max(tuning.intensity, 0.0), 1.0)
        let clampedX = min(max(tuning.padX, 0.0), 1.0)
        let clampedY = min(max(tuning.padY, 0.0), 1.0)

        let primaryIdx = Int((clampedIntensity * Double(maxIdx)).rounded())
        let primaryID = ladder[primaryIdx]

        // Y-axis controls timing & resonance: top (1.0) = tight sharp pulse (8ms), bottom (0.0) = wide resonant pulse (24ms).
        let delayMs = Int((24.0 - clampedY * 16.0).rounded())

        // X-axis controls tap character: left (< 0.28) = pure single tap, center = light echo, right = bold double-tap.
        let keyDownSecondaryID: Int32?
        if clampedX < 0.28 {
            keyDownSecondaryID = nil
        } else if clampedX < 0.65 {
            keyDownSecondaryID = ladder[max(0, primaryIdx - 2)]
        } else if clampedX < 0.88 {
            keyDownSecondaryID = ladder[max(0, primaryIdx - 1)]
        } else {
            keyDownSecondaryID = ladder[primaryIdx]
        }

        let keyDown = Pulse(
            primaryID: primaryID,
            secondaryID: keyDownSecondaryID,
            secondaryDelayMs: delayMs
        )

        // Heavy keys get a stronger boost toward the bottom (Deep/Resonant) and an optional resonant secondary tap.
        let heavyBoost = clampedY < 0.45 ? 2 : 1
        let heavyPrimaryIdx = min(maxIdx, primaryIdx + heavyBoost)
        let heavySecondaryID: Int32?
        if let keyDownSecondaryID {
            let secIdx = ladder.firstIndex(of: keyDownSecondaryID) ?? max(0, primaryIdx - 1)
            heavySecondaryID = ladder[min(maxIdx, secIdx + 1)]
        } else if clampedY < 0.4 {
            heavySecondaryID = ladder[max(0, heavyPrimaryIdx - 2)]
        } else {
            heavySecondaryID = nil
        }
        let heavyKey = Pulse(
            primaryID: ladder[heavyPrimaryIdx],
            secondaryID: heavySecondaryID,
            secondaryDelayMs: min(26, delayMs + 2)
        )

        // Key-up pulse is lighter when Crisp (top) and fuller when Deep (bottom).
        let keyUpDrop = clampedY >= 0.55 ? 3 : 2
        let keyUp = Pulse(primaryID: ladder[max(0, primaryIdx - keyUpDrop)])

        return (keyDown, heavyKey, keyUp)
    }

    /// Global strength multiplier applied on top of any preset or custom pulse.
    public enum Strength: Int, CaseIterable, Hashable {
        case soft = 0
        case medium = 1
        case firm = 2
        case max = 3

        /// Human-readable label shown in the menu bar and Settings UI.
        public var title: String {
            switch self {
            case .soft: return "Soft"
            case .medium: return "Medium"
            case .firm: return "Firm"
            case .max: return "Max"
            }
        }

        /// Step offset applied along `TapticEngine.intensityLadder`.
        fileprivate var ladderOffset: Int {
            switch self {
            case .soft: return -2
            case .medium: return -1
            case .firm: return 0
            case .max: return 1
            }
        }
    }

    /// Original tactile feel presets ordered from lightest to boldest.
    public enum Profile: String, CaseIterable, Hashable {
        case whisper = "Whisper"
        case pebble = "Pebble"
        case velvet = "Velvet"
        case spark = "Spark"
        case obsidian = "Obsidian"
        case anvil = "Anvil"
        case custom = "Custom"

        /// Migrates legacy saved profile names from earlier versions.
        public init?(storedValue: String) {
            if let exact = Profile(rawValue: storedValue) {
                self = exact
                return
            }
            switch storedValue {
            case "Subtle Tactile", "Linear Red": self = .whisper
            case "Crisp Click", "Tactile Brown": self = .pebble
            case "Holy Panda": self = .velvet
            case "Clicky Blue": self = .spark
            case "Heavy Thock", "Deep Thock": self = .obsidian
            case "Typewriter": self = .anvil
            default: return nil
            }
        }

        /// Pulse fired for standard character keys.
        public var keyDownPulse: Pulse {
            switch self {
            case .whisper: return Pulse(primaryID: 1)
            case .pebble: return Pulse(primaryID: 3)
            case .velvet: return Pulse(primaryID: 5)
            case .spark: return Pulse(primaryID: 3, secondaryID: 1, secondaryDelayMs: 14)
            case .obsidian: return Pulse(primaryID: 6)
            case .anvil: return Pulse(primaryID: 5, secondaryID: 3, secondaryDelayMs: 13)
            case .custom: return Pulse(primaryID: 3)
            }
        }

        /// Pulse fired for larger keys (`Space`, `Return`, `Tab`, `Delete`, modifiers).
        public var heavyKeyPulse: Pulse {
            switch self {
            case .whisper: return Pulse(primaryID: 2)
            case .pebble: return Pulse(primaryID: 5)
            case .velvet: return Pulse(primaryID: 6)
            case .spark: return Pulse(primaryID: 6, secondaryID: 3, secondaryDelayMs: 15)
            case .obsidian: return Pulse(primaryID: 6, secondaryID: 4, secondaryDelayMs: 15)
            case .anvil: return Pulse(primaryID: 6, secondaryID: 5, secondaryDelayMs: 14)
            case .custom: return Pulse(primaryID: 5)
            }
        }

        /// Pulse fired on key release when Trigger on Key Up is enabled.
        public var keyUpPulse: Pulse {
            switch self {
            case .whisper: return Pulse(primaryID: 15)
            case .pebble: return Pulse(primaryID: 1)
            case .velvet: return Pulse(primaryID: 2)
            case .spark: return Pulse(primaryID: 1)
            case .obsidian: return Pulse(primaryID: 3)
            case .anvil: return Pulse(primaryID: 2)
            case .custom: return Pulse(primaryID: 1)
            }
        }
    }

    private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias MTDeviceCreateDefaultFn = @convention(c) () -> UnsafeMutableRawPointer?
    private typealias MTDeviceGetDeviceIDFn = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias MTActuatorCreateFromDeviceIDFn = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
    private typealias MTActuatorOpenFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias MTActuatorCloseFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias MTActuatorActuateFn = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32

    private let frameworkHandle: UnsafeMutableRawPointer?
    private let mtDeviceCreateList: MTDeviceCreateListFn?
    private let mtDeviceCreateDefault: MTDeviceCreateDefaultFn?
    private let mtDeviceGetDeviceID: MTDeviceGetDeviceIDFn?
    private let mtActuatorCreateFromDeviceID: MTActuatorCreateFromDeviceIDFn?
    private let mtActuatorOpen: MTActuatorOpenFn?
    private let mtActuatorClose: MTActuatorCloseFn?
    private let mtActuatorActuate: MTActuatorActuateFn?

    private var actuator: UnsafeMutableRawPointer?
    private var secondaryTimer: DispatchSourceTimer?
    private var pendingSecondaryID: Int32 = 0

    /// Returns `true` when an open Force Touch trackpad actuator is ready.
    public var isAvailable: Bool {
        actuator != nil
    }

    /// Initializes the actuator bridge and attempts to open the primary Force Touch trackpad.
    public init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        let handle = dlopen(path, RTLD_LAZY)
        self.frameworkHandle = handle

        func loadSymbol<T>(_ name: String) -> T? {
            guard let handle, let sym = dlsym(handle, name) else { return nil }
            return unsafeBitCast(sym, to: T.self)
        }

        self.mtDeviceCreateList = loadSymbol("MTDeviceCreateList")
        self.mtDeviceCreateDefault = loadSymbol("MTDeviceCreateDefault")
        self.mtDeviceGetDeviceID = loadSymbol("MTDeviceGetDeviceID")
        self.mtActuatorCreateFromDeviceID = loadSymbol("MTActuatorCreateFromDeviceID")
        self.mtActuatorOpen = loadSymbol("MTActuatorOpen")
        self.mtActuatorClose = loadSymbol("MTActuatorClose")
        self.mtActuatorActuate = loadSymbol("MTActuatorActuate")

        openActuator()
    }

    deinit {
        closeActuator()
        if let frameworkHandle {
            dlclose(frameworkHandle)
        }
    }

    /// Opens the first available Force Touch trackpad actuator.
    @discardableResult
    public func openActuator() -> Bool {
        closeActuator()

        guard mtDeviceGetDeviceID != nil, mtActuatorCreateFromDeviceID != nil, mtActuatorOpen != nil else {
            return false
        }

        if let devicesRef = mtDeviceCreateList?()?.takeRetainedValue() {
            let count = CFArrayGetCount(devicesRef)
            for idx in 0..<count {
                guard let rawDevice = CFArrayGetValueAtIndex(devicesRef, idx) else { continue }
                if openActuator(for: UnsafeMutableRawPointer(mutating: rawDevice)) {
                    return true
                }
            }
        }

        if let defaultDevice = mtDeviceCreateDefault?() {
            defer { Unmanaged<AnyObject>.fromOpaque(defaultDevice).release() }
            if openActuator(for: defaultDevice) {
                return true
            }
        }

        return false
    }

    private func openActuator(for device: UnsafeMutableRawPointer) -> Bool {
        guard let mtDeviceGetDeviceID, let mtActuatorCreateFromDeviceID, let mtActuatorOpen else {
            return false
        }
        var deviceID: UInt64 = 0
        guard mtDeviceGetDeviceID(device, &deviceID) == 0,
              let created = mtActuatorCreateFromDeviceID(deviceID) else {
            return false
        }
        if mtActuatorOpen(created) == 0 {
            actuator = created
            return true
        }
        Unmanaged<AnyObject>.fromOpaque(created).release()
        return false
    }

    /// Closes and releases the active trackpad actuator handle.
    public func closeActuator() {
        cancelPendingSecondaryPulse()
        if let timer = secondaryTimer {
            timer.setEventHandler {}
            timer.cancel()
            secondaryTimer = nil
        }
        guard let actuator else { return }
        _ = mtActuatorClose?(actuator)
        Unmanaged<AnyObject>.fromOpaque(actuator).release()
        self.actuator = nil
    }

    /// Resolves a `Pulse` after applying the chosen `Strength` level.
    public func resolvedPulse(from pulse: Pulse, strength: Strength) -> Pulse {
        let primary = scaledActuationID(pulse.primaryID, by: strength.ladderOffset)

        if let secondary = pulse.secondaryID {
            let scaledSecondary = scaledActuationID(secondary, by: strength.ladderOffset)
            return Pulse(
                primaryID: primary,
                secondaryID: scaledSecondary,
                secondaryDelayMs: pulse.secondaryDelayMs
            )
        }

        // At Max strength, add a tight reinforcement click on strong pulses for extra mechanical snap.
        if strength == .max && primary >= 5 {
            let reinforceID = scaledActuationID(primary, by: -2)
            return Pulse(primaryID: primary, secondaryID: reinforceID, secondaryDelayMs: 11)
        }

        return Pulse(primaryID: primary)
    }

    /// Triggers a pre-resolved `Pulse` without allocation, cancelling any pending secondary tap.
    @inline(__always)
    public func trigger(resolvedPulse resolved: Pulse) {
        if pendingSecondaryID != 0 {
            cancelPendingSecondaryPulse()
        }

        trigger(actuationID: resolved.primaryID)

        if let secondaryID = resolved.secondaryID {
            scheduleSecondaryPulse(actuationID: secondaryID, delayMs: resolved.secondaryDelayMs)
        }
    }

    @inline(__always)
    private func cancelPendingSecondaryPulse() {
        pendingSecondaryID = 0
        secondaryTimer?.schedule(deadline: .distantFuture)
    }

    private func scheduleSecondaryPulse(actuationID: Int32, delayMs: Int) {
        pendingSecondaryID = actuationID
        let timer = ensureSecondaryTimer()
        timer.schedule(
            deadline: .now() + .milliseconds(delayMs),
            repeating: .never,
            leeway: .milliseconds(1)
        )
    }

    private func ensureSecondaryTimer() -> DispatchSourceTimer {
        if let secondaryTimer {
            return secondaryTimer
        }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.setEventHandler { [weak self] in
            guard let self, self.pendingSecondaryID != 0 else { return }
            let id = self.pendingSecondaryID
            self.pendingSecondaryID = 0
            self.trigger(actuationID: id)
        }
        timer.resume()
        secondaryTimer = timer
        return timer
    }

    /// Triggers a single raw hardware actuation ID immediately.
    @inline(__always)
    public func trigger(actuationID: Int32) {
        guard let mtActuatorActuate else { return }

        if actuator == nil, !openActuator() {
            return
        }
        guard let actuator else { return }

        let status = mtActuatorActuate(actuator, actuationID, 0, 0.0, 0.0)
        if status != 0 {
            // Re-open once in case the trackpad device was re-enumerated after sleep.
            if openActuator(), let reopened = self.actuator {
                _ = mtActuatorActuate(reopened, actuationID, 0, 0.0, 0.0)
            }
        }
    }

    @inline(__always)
    private func scaledActuationID(_ baseID: Int32, by offset: Int) -> Int32 {
        guard offset != 0 else { return baseID }
        let index: Int
        switch baseID {
        case 15, 16: index = 0
        case 1: index = 1
        case 2: index = 2
        case 3: index = 3
        case 4: index = 4
        case 5: index = 5
        case 6: index = 6
        default: return baseID
        }
        let clampedIndex = max(0, min(Self.intensityLadder.count - 1, index + offset))
        return Self.intensityLadder[clampedIndex]
    }
}
