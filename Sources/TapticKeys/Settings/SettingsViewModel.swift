import AppKit
import Foundation
import ServiceManagement

/// Observable bridge between `TapticEngine` / `KeyEventMonitor` and the lazy SwiftUI Settings UI.
@MainActor
final class SettingsViewModel: ObservableObject {
    private let engine: TapticEngine
    private let monitor: KeyEventMonitor
    private let onConfigChanged: () -> Void
    private let onRequestPermission: () -> Void
    private var isSyncingFromMonitor = false

    @Published var isEnabled: Bool = true {
        didSet {
            guard !isSyncingFromMonitor, monitor.isEnabled != isEnabled else { return }
            monitor.isEnabled = isEnabled
            if isEnabled {
                engine.trigger(monitor.keyDownPulse, strength: monitor.strength)
            }
            onConfigChanged()
            refresh()
        }
    }

    @Published var launchAtLogin: Bool = false {
        didSet {
            guard !isSyncingFromMonitor else { return }
            let target = launchAtLogin
            do {
                if target {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                isSyncingFromMonitor = true
                launchAtLogin = !target
                isSyncingFromMonitor = false
            }
        }
    }

    @Published var profile: TapticEngine.Profile = .pebble {
        didSet {
            guard !isSyncingFromMonitor, monitor.profile != profile else { return }
            monitor.profile = profile
            engine.trigger(monitor.keyDownPulse, strength: monitor.strength)
            onConfigChanged()
            refresh()
        }
    }

    @Published var strength: TapticEngine.Strength = .firm {
        didSet {
            guard !isSyncingFromMonitor, monitor.strength != strength else { return }
            monitor.strength = strength
            engine.trigger(monitor.keyDownPulse, strength: monitor.strength)
            onConfigChanged()
            refresh()
        }
    }

    @Published var keyDownActuationID: Int32 = TapticEngine.Profile.pebble.keyDownPulse.primaryID {
        didSet {
            guard !isSyncingFromMonitor, monitor.keyDownActuationID != keyDownActuationID else { return }
            monitor.keyDownActuationID = keyDownActuationID
            monitor.profile = .custom
            engine.trigger(monitor.keyDownPulse, strength: monitor.strength)
            onConfigChanged()
            refresh()
        }
    }

    @Published var useDistinctHeavyKeys: Bool = true {
        didSet {
            guard !isSyncingFromMonitor, monitor.useDistinctHeavyKeys != useDistinctHeavyKeys else { return }
            monitor.useDistinctHeavyKeys = useDistinctHeavyKeys
            onConfigChanged()
            refresh()
        }
    }

    @Published var heavyKeyActuationID: Int32 = TapticEngine.Profile.pebble.heavyKeyPulse.primaryID {
        didSet {
            guard !isSyncingFromMonitor, monitor.heavyKeyActuationID != heavyKeyActuationID else { return }
            monitor.heavyKeyActuationID = heavyKeyActuationID
            monitor.profile = .custom
            engine.trigger(monitor.heavyKeyPulse, strength: monitor.strength)
            onConfigChanged()
            refresh()
        }
    }

    @Published var triggerOnKeyUp: Bool = false {
        didSet {
            guard !isSyncingFromMonitor, monitor.triggerOnKeyUp != triggerOnKeyUp else { return }
            monitor.triggerOnKeyUp = triggerOnKeyUp
            onConfigChanged()
            refresh()
        }
    }

    @Published var keyUpActuationID: Int32 = TapticEngine.Profile.pebble.keyUpPulse.primaryID {
        didSet {
            guard !isSyncingFromMonitor, monitor.keyUpActuationID != keyUpActuationID else { return }
            monitor.keyUpActuationID = keyUpActuationID
            monitor.profile = .custom
            engine.trigger(monitor.keyUpPulse, strength: monitor.strength)
            onConfigChanged()
            refresh()
        }
    }

    @Published private(set) var hasPermission: Bool = false
    @Published private(set) var hasActuator: Bool = false
    @Published private(set) var lastKeyEvent: String = "—"

    init(
        engine: TapticEngine,
        monitor: KeyEventMonitor,
        onConfigChanged: @escaping () -> Void,
        onRequestPermission: @escaping () -> Void
    ) {
        self.engine = engine
        self.monitor = monitor
        self.onConfigChanged = onConfigChanged
        self.onRequestPermission = onRequestPermission

        monitor.onDebugEvent = { [weak self] text in
            Task { @MainActor [weak self] in
                self?.lastKeyEvent = text
            }
        }
        refresh()
    }

    deinit {
        monitor.onDebugEvent = nil
    }

    /// Pulls the latest monitor, engine, and login-item state into published properties.
    func refresh() {
        isSyncingFromMonitor = true
        defer { isSyncingFromMonitor = false }

        hasPermission = monitor.isRunning
        hasActuator = engine.isAvailable
        isEnabled = monitor.isEnabled
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
        profile = monitor.profile
        strength = monitor.strength
        keyDownActuationID = monitor.keyDownActuationID
        useDistinctHeavyKeys = monitor.useDistinctHeavyKeys
        heavyKeyActuationID = monitor.heavyKeyActuationID
        triggerOnKeyUp = monitor.triggerOnKeyUp
        keyUpActuationID = monitor.keyUpActuationID
    }

    /// Triggers a preview pulse for standard character keys.
    func testKeyDown() {
        engine.trigger(monitor.keyDownPulse, strength: monitor.strength)
    }

    /// Triggers a preview pulse for heavy keys (`Space`, `Return`, `Delete`, modifiers).
    func testHeavyKey() {
        engine.trigger(monitor.heavyKeyPulse, strength: monitor.strength)
    }

    /// Triggers a preview pulse for key release.
    func testKeyUp() {
        engine.trigger(monitor.keyUpPulse, strength: monitor.strength)
    }

    /// Opens Accessibility permission settings and re-checks monitoring status.
    func requestAccessibilityPermission() {
        onRequestPermission()
        refresh()
    }

    /// Returns a concise description of the given tactile profile.
    func description(for profile: TapticEngine.Profile) -> String {
        switch profile {
        case .whisper: return "Ultra-light single tap for quiet feedback"
        case .pebble: return "Balanced crisp tactile bump"
        case .velvet: return "Deep, rounded tactile thump"
        case .spark: return "Sharp, lively double-tap snap"
        case .obsidian: return "Heavy, resonant low thud"
        case .anvil: return "Bold mechanical double-snap"
        case .custom: return "Manual actuation IDs configured in Advanced"
        }
    }
}
