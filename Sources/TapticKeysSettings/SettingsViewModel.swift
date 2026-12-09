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

    @Published var customTuning: TapticEngine.CustomTuning = TapticEngine.CustomTuning()
    @Published private(set) var customKeyDownSecondaryID: Int32?
    @Published private(set) var customKeyDownSecondaryDelayMs: Int = 14
    @Published private(set) var customHeavySecondaryID: Int32?
    @Published private(set) var customHeavySecondaryDelayMs: Int = 16

    @Published private(set) var hasPermission: Bool = false
    @Published private(set) var hasActuator: Bool = false

    private var lastStudioPreviewPulse: TapticEngine.Pulse?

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
        if customTuning != config.customTuning { customTuning = config.customTuning }
        if customKeyDownSecondaryID != config.customKeyDownSecondaryID { customKeyDownSecondaryID = config.customKeyDownSecondaryID }
        if customKeyDownSecondaryDelayMs != config.customKeyDownSecondaryDelayMs { customKeyDownSecondaryDelayMs = config.customKeyDownSecondaryDelayMs }
        if customHeavySecondaryID != config.customHeavySecondaryID { customHeavySecondaryID = config.customHeavySecondaryID }
        if customHeavySecondaryDelayMs != config.customHeavySecondaryDelayMs { customHeavySecondaryDelayMs = config.customHeavySecondaryDelayMs }

        let status = TapticPreferences.loadRuntimeStatus()
        if hasPermission != status.hasPermission { hasPermission = status.hasPermission }
        if hasActuator != status.hasActuator { hasActuator = status.hasActuator }
        if launchAtLogin != status.launchAtLogin { launchAtLogin = status.launchAtLogin }
    }

    /// Activates the Custom profile using the current studio coordinates and fires a preview pulse.
    func activateCustomStudio() {
        applyCustomStudio(customTuning, forcePreview: true)
    }

    /// Updates the Custom Studio coordinates, maps them to hardware pulses, persists,
    /// and fires a crisp haptic detent whenever the resolved Key Down pulse changes.
    func updateCustomStudio(intensity: Double? = nil, padX: Double? = nil, padY: Double? = nil) {
        let updated = TapticEngine.CustomTuning(
            intensity: intensity ?? customTuning.intensity,
            padX: padX ?? customTuning.padX,
            padY: padY ?? customTuning.padY
        )
        applyCustomStudio(updated, forcePreview: false)
    }

    /// Resets the Custom Studio back to balanced center coordinates.
    func resetCustomStudio() {
        applyCustomStudio(TapticEngine.CustomTuning(intensity: 0.5, padX: 0.5, padY: 0.5), forcePreview: true)
    }

    /// Summary of the currently active custom Key Down waveform (e.g., `"ID 4 + ID 2 · 14ms"`).
    var customWaveformSummary: String {
        if let secondary = customKeyDownSecondaryID {
            return "ID \(keyDownActuationID) + ID \(secondary) · \(customKeyDownSecondaryDelayMs)ms (2×)"
        }
        return "ID \(keyDownActuationID) · Single (1×)"
    }

    private func applyCustomStudio(_ tuning: TapticEngine.CustomTuning, forcePreview: Bool) {
        guard hasPermission else {
            refresh()
            return
        }

        let pulses = TapticEngine.customPulses(for: tuning)
        let pulseChanged = forcePreview || (lastStudioPreviewPulse != pulses.keyDown) || profile != .custom

        isSyncing = true
        customTuning = tuning
        profile = .custom
        keyDownActuationID = pulses.keyDown.primaryID
        customKeyDownSecondaryID = pulses.keyDown.secondaryID
        customKeyDownSecondaryDelayMs = pulses.keyDown.secondaryDelayMs
        heavyKeyActuationID = pulses.heavyKey.primaryID
        customHeavySecondaryID = pulses.heavyKey.secondaryID
        customHeavySecondaryDelayMs = pulses.heavyKey.secondaryDelayMs
        keyUpActuationID = pulses.keyUp.primaryID
        isSyncing = false

        if pulseChanged {
            lastStudioPreviewPulse = pulses.keyDown
        }
        persistAndNotify(preview: pulseChanged ? .keyDown : nil)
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
            keyUpActuationID: keyUpActuationID,
            customTuning: customTuning,
            customKeyDownSecondaryID: customKeyDownSecondaryID,
            customKeyDownSecondaryDelayMs: customKeyDownSecondaryDelayMs,
            customHeavySecondaryID: customHeavySecondaryID,
            customHeavySecondaryDelayMs: customHeavySecondaryDelayMs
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
        if preview == .keyDown {
            customKeyDownSecondaryID = nil
        } else if preview == .heavyKey {
            customHeavySecondaryID = nil
        }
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
