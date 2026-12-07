import AppKit
import Foundation
import TapticKeysCore

/// Observable view model for the on-demand `TapticKeysSettings` helper, synced with the main
/// `TapticKeys` menu-bar process via shared `UserDefaults` and `DistributedNotificationCenter`.
@MainActor
final class SettingsViewModel: ObservableObject {
    let appIcon: NSImage
    let appVersion: String

    private var isSyncing = false
    private var ipcObservers: [NSObjectProtocol] = []

    @Published var isEnabled: Bool = true {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: isEnabled ? .keyDown : nil)
        }
    }

    @Published var launchAtLogin: Bool = false {
        didSet {
            guard !isSyncing else { return }
            TapticIPC.post(
                TapticIPC.NotificationName.setLaunchAtLogin,
                object: launchAtLogin ? "true" : "false"
            )
        }
    }

    @Published var profile: TapticEngine.Profile = .pebble {
        didSet {
            guard !isSyncing else { return }
            if profile != .custom {
                isSyncing = true
                keyDownActuationID = profile.keyDownPulse.primaryID
                heavyKeyActuationID = profile.heavyKeyPulse.primaryID
                keyUpActuationID = profile.keyUpPulse.primaryID
                isSyncing = false
            }
            persistAndNotify(preview: .keyDown)
        }
    }

    @Published var strength: TapticEngine.Strength = .firm {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: .keyDown)
        }
    }

    @Published var menuBarMode: TapticPreferences.MenuBarMode = .directClick {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: nil)
        }
    }

    @Published var directLeftClickAction: TapticPreferences.DirectClickAction = .openSettings {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: nil)
        }
    }

    @Published var directRightClickAction: TapticPreferences.DirectClickAction = .toggleEnabled {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: nil)
        }
    }

    @Published var keyDownActuationID: Int32 = TapticEngine.Profile.pebble.keyDownPulse.primaryID {
        didSet {
            guard !isSyncing else { return }
            isSyncing = true
            profile = .custom
            isSyncing = false
            persistAndNotify(preview: .keyDown)
        }
    }

    @Published var useDistinctHeavyKeys: Bool = true {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: nil)
        }
    }

    @Published var heavyKeyActuationID: Int32 = TapticEngine.Profile.pebble.heavyKeyPulse.primaryID {
        didSet {
            guard !isSyncing else { return }
            isSyncing = true
            profile = .custom
            isSyncing = false
            persistAndNotify(preview: .heavyKey)
        }
    }

    @Published var triggerOnKeyUp: Bool = false {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: nil)
        }
    }

    @Published var keyUpActuationID: Int32 = TapticEngine.Profile.pebble.keyUpPulse.primaryID {
        didSet {
            guard !isSyncing else { return }
            isSyncing = true
            profile = .custom
            isSyncing = false
            persistAndNotify(preview: .keyUp)
        }
    }

    @Published private(set) var hasPermission: Bool = false
    @Published private(set) var hasActuator: Bool = false
    @Published private(set) var lastKeyEvent: String = "—"

    init(appBundlePath: String) {
        self.appIcon = NSWorkspace.shared.icon(forFile: appBundlePath)
        self.appVersion = Bundle(path: appBundlePath)?
            .object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"

        refresh()
        setupIPCObservers()
    }

    deinit {
        for observer in ipcObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    /// Reloads both user configuration and runtime status from shared `UserDefaults`.
    func refresh() {
        isSyncing = true
        defer { isSyncing = false }

        let config = TapticPreferences.loadConfig()
        isEnabled = config.isEnabled
        profile = config.profile
        strength = config.strength
        menuBarMode = config.menuBarMode
        directLeftClickAction = config.directLeftClickAction
        directRightClickAction = config.directRightClickAction
        triggerOnKeyUp = config.triggerOnKeyUp
        useDistinctHeavyKeys = config.useDistinctHeavyKeys
        keyDownActuationID = config.keyDownActuationID
        heavyKeyActuationID = config.heavyKeyActuationID
        keyUpActuationID = config.keyUpActuationID

        let status = TapticPreferences.loadRuntimeStatus()
        hasPermission = status.hasPermission
        hasActuator = status.hasActuator
        launchAtLogin = status.launchAtLogin
    }

    /// Requests the main process to fire a standard key-down preview pulse.
    func testKeyDown() {
        TapticIPC.post(TapticIPC.NotificationName.testPulse, object: TapticIPC.PulseKind.keyDown.rawValue)
    }

    /// Requests the main process to fire a heavy-key preview pulse.
    func testHeavyKey() {
        TapticIPC.post(TapticIPC.NotificationName.testPulse, object: TapticIPC.PulseKind.heavyKey.rawValue)
    }

    /// Requests the main process to fire a key-up preview pulse.
    func testKeyUp() {
        TapticIPC.post(TapticIPC.NotificationName.testPulse, object: TapticIPC.PulseKind.keyUp.rawValue)
    }

    /// Requests the main process to prompt for Accessibility permission and open System Settings.
    func requestAccessibilityPermission() {
        TapticIPC.post(TapticIPC.NotificationName.requestPermission)
    }

    /// Quits both the main `TapticKeys` menu-bar process and this Settings helper.
    func quitApp() {
        TapticIPC.post(TapticIPC.NotificationName.quitApp)
        NSApp.terminate(nil)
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

    private func persistAndNotify(preview: TapticIPC.PulseKind?) {
        guard hasPermission else {
            refresh()
            return
        }

        let config = TapticPreferences.Config(
            isEnabled: isEnabled,
            profile: profile,
            strength: strength,
            menuBarMode: menuBarMode,
            directLeftClickAction: directLeftClickAction,
            directRightClickAction: directRightClickAction,
            triggerOnKeyUp: triggerOnKeyUp,
            useDistinctHeavyKeys: useDistinctHeavyKeys,
            keyDownActuationID: keyDownActuationID,
            heavyKeyActuationID: heavyKeyActuationID,
            keyUpActuationID: keyUpActuationID
        )
        TapticPreferences.saveConfig(config)
        TapticIPC.post(TapticIPC.NotificationName.configChanged, object: "settings")

        if let preview {
            // Brief hop ensures the main process applies the new config before firing the preview.
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(20)) {
                TapticIPC.post(TapticIPC.NotificationName.testPulse, object: preview.rawValue)
            }
        }
    }

    private func setupIPCObservers() {
        let center = DistributedNotificationCenter.default()

        ipcObservers.append(
            center.addObserver(
                forName: TapticIPC.NotificationName.configChanged,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard (notification.object as? String) != "settings" else { return }
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        )

        ipcObservers.append(
            center.addObserver(
                forName: TapticIPC.NotificationName.statusChanged,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        )

        ipcObservers.append(
            center.addObserver(
                forName: TapticIPC.NotificationName.debugKeyEvent,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let text = notification.object as? String else { return }
                Task { @MainActor [weak self] in
                    self?.lastKeyEvent = text
                }
            }
        )
    }
}
