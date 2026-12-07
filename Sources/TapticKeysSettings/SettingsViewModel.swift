import AppKit
import Combine
import TapticKeysCore

/// Observable view model for the on-demand `TapticKeysSettings` helper, synced with the main
/// `TapticKeys` menu-bar process via shared `UserDefaults` and `DistributedNotificationCenter`.
@MainActor
final class SettingsViewModel: ObservableObject {
    let appIcon: NSImage
    let appVersion: String
    let diagnostics = KeyEventDiagnostics()

    private var isSyncing = false
    private var ipcObservers: [NSObjectProtocol] = []
    private var previewTask: Task<Void, Never>?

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
        didSet { handleCustomActuationIDChange(preview: .keyDown) }
    }

    @Published var useDistinctHeavyKeys: Bool = true {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: nil)
        }
    }

    @Published var heavyKeyActuationID: Int32 = TapticEngine.Profile.pebble.heavyKeyPulse.primaryID {
        didSet { handleCustomActuationIDChange(preview: .heavyKey) }
    }

    @Published var triggerOnKeyUp: Bool = false {
        didSet {
            guard !isSyncing else { return }
            persistAndNotify(preview: nil)
        }
    }

    @Published var keyUpActuationID: Int32 = TapticEngine.Profile.pebble.keyUpPulse.primaryID {
        didSet { handleCustomActuationIDChange(preview: .keyUp) }
    }

    @Published private(set) var hasPermission: Bool = false
    @Published private(set) var hasActuator: Bool = false

    init(appBundlePath: String, appIcon: NSImage? = nil) {
        self.appIcon = appIcon ?? NSWorkspace.shared.icon(forFile: appBundlePath)
        self.appVersion = Bundle(path: appBundlePath)?
            .object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"

        refresh()
        setupIPCObservers()
    }

    deinit {
        previewTask?.cancel()
        TapticIPC.removeObservers(&ipcObservers)
    }

    /// Reloads both user configuration and runtime status from shared `UserDefaults`,
    /// updating published properties only when values actually differ.
    func refresh() {
        isSyncing = true
        defer { isSyncing = false }

        let config = TapticPreferences.loadConfig()
        if isEnabled != config.isEnabled { isEnabled = config.isEnabled }
        if profile != config.profile { profile = config.profile }
        if strength != config.strength { strength = config.strength }
        if menuBarMode != config.menuBarMode { menuBarMode = config.menuBarMode }
        if directLeftClickAction != config.directLeftClickAction { directLeftClickAction = config.directLeftClickAction }
        if directRightClickAction != config.directRightClickAction { directRightClickAction = config.directRightClickAction }
        if triggerOnKeyUp != config.triggerOnKeyUp { triggerOnKeyUp = config.triggerOnKeyUp }
        if useDistinctHeavyKeys != config.useDistinctHeavyKeys { useDistinctHeavyKeys = config.useDistinctHeavyKeys }
        if keyDownActuationID != config.keyDownActuationID { keyDownActuationID = config.keyDownActuationID }
        if heavyKeyActuationID != config.heavyKeyActuationID { heavyKeyActuationID = config.heavyKeyActuationID }
        if keyUpActuationID != config.keyUpActuationID { keyUpActuationID = config.keyUpActuationID }

        let status = TapticPreferences.loadRuntimeStatus()
        if hasPermission != status.hasPermission { hasPermission = status.hasPermission }
        if hasActuator != status.hasActuator { hasActuator = status.hasActuator }
        if launchAtLogin != status.launchAtLogin { launchAtLogin = status.launchAtLogin }
    }

    /// Requests the main process to fire a preview pulse of the specified kind.
    func testPulse(_ kind: TapticIPC.PulseKind) {
        TapticIPC.post(TapticIPC.NotificationName.testPulse, object: kind.rawValue)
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

        previewTask?.cancel()
        if let preview {
            // Brief hop ensures the main process applies the new config before firing the preview.
            previewTask = Task {
                try? await Task.sleep(for: .milliseconds(20))
                guard !Task.isCancelled else { return }
                TapticIPC.post(TapticIPC.NotificationName.testPulse, object: preview.rawValue)
            }
        }
    }

    private func handleCustomActuationIDChange(preview: TapticIPC.PulseKind) {
        guard !isSyncing else { return }
        isSyncing = true
        profile = .custom
        isSyncing = false
        persistAndNotify(preview: preview)
    }

    private func setupIPCObservers() {
        ipcObservers = [
            TapticIPC.observe(TapticIPC.NotificationName.configChanged) { [weak self] sender in
                guard sender != "settings" else { return }
                self?.refresh()
            },
            TapticIPC.observe(TapticIPC.NotificationName.statusChanged) { [weak self] _ in
                self?.refresh()
            },
            TapticIPC.observe(TapticIPC.NotificationName.debugKeyEvent) { [weak self] text in
                guard let text else { return }
                self?.diagnostics.update(text)
            }
        ]
    }
}
