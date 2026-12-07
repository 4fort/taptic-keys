import Foundation

/// Shared preferences and lightweight IPC constants between `TapticKeys` and the on-demand `TapticKeysSettings` helper.
public enum TapticPreferences {
    public static let suiteName = "com.local.TapticKeys"

    /// Controls how `TapticKeys` appears and behaves in the macOS menu bar.
    public enum MenuBarMode: String, CaseIterable, Hashable {
        case directClick = "directClick"
        case dropdownMenu = "dropdownMenu"
        case hidden = "hidden"

        /// Short title shown in the Settings picker.
        public var title: String {
            switch self {
            case .directClick: return "Direct"
            case .dropdownMenu: return "Menu"
            case .hidden: return "Hidden"
            }
        }

        /// Helpful subtitle explaining the mode's interaction and memory behavior.
        public var subtitle: String {
            switch self {
            case .directClick: return "Click the icon directly with customizable left- and right-click actions (lowest memory)"
            case .dropdownMenu: return "Click to open a quick dropdown menu for presets and strength"
            case .hidden: return "Hide icon — launch TapticKeys from Spotlight or Raycast to open Settings"
            }
        }
    }

    /// Actions that can be assigned to left-click or right-click when `MenuBarMode.directClick` is selected.
    public enum DirectClickAction: String, CaseIterable, Hashable, Identifiable {
        case openSettings = "openSettings"
        case toggleEnabled = "toggleEnabled"
        case openMenu = "openMenu"
        case none = "none"

        public var id: String { rawValue }

        /// Human-readable title shown in Settings pickers.
        public var title: String {
            switch self {
            case .openSettings: return "Open Settings"
            case .toggleEnabled: return "Toggle Pause"
            case .openMenu: return "Show Menu"
            case .none: return "Do Nothing"
            }
        }

        /// SF Symbol paired with the action in Settings menus.
        public var symbolName: String {
            switch self {
            case .openSettings: return "gearshape"
            case .toggleEnabled: return "pause.circle"
            case .openMenu: return "list.bullet"
            case .none: return "nosign"
            }
        }

        /// Short phrase used when building the menu bar tooltip, or `nil` when disabled.
        public func tooltipLabel(isEnabled: Bool) -> String? {
            switch self {
            case .openSettings: return "Open Settings"
            case .toggleEnabled: return isEnabled ? "Pause" : "Resume"
            case .openMenu: return "Show Menu"
            case .none: return nil
            }
        }
    }

    public enum Key {
        public static let enabled = "tapticKeys.enabled"
        public static let profile = "tapticKeys.profile"
        public static let strength = "tapticKeys.strength"
        public static let menuBarMode = "tapticKeys.menuBarMode"
        public static let directLeftClickAction = "tapticKeys.directLeftClickAction"
        public static let directRightClickAction = "tapticKeys.directRightClickAction"
        public static let keyUp = "tapticKeys.triggerOnKeyUp"
        public static let distinctHeavy = "tapticKeys.useDistinctHeavyKeys"
        public static let keyDownID = "tapticKeys.keyDownID"
        public static let heavyKeyID = "tapticKeys.heavyKeyID"
        public static let keyUpID = "tapticKeys.keyUpID"

        // Runtime status keys published by the main process for the Settings helper.
        public static let statusHasPermission = "tapticKeys.status.hasPermission"
        public static let statusHasActuator = "tapticKeys.status.hasActuator"
        public static let statusLaunchAtLogin = "tapticKeys.status.launchAtLogin"
    }

    /// Snapshot of persisted user preferences.
    public struct Config: Equatable {
        public var isEnabled: Bool
        public var profile: TapticEngine.Profile
        public var strength: TapticEngine.Strength
        public var menuBarMode: MenuBarMode
        public var directLeftClickAction: DirectClickAction
        public var directRightClickAction: DirectClickAction
        public var triggerOnKeyUp: Bool
        public var useDistinctHeavyKeys: Bool
        public var keyDownActuationID: Int32
        public var heavyKeyActuationID: Int32
        public var keyUpActuationID: Int32

        public init(
            isEnabled: Bool = true,
            profile: TapticEngine.Profile = .pebble,
            strength: TapticEngine.Strength = .firm,
            menuBarMode: MenuBarMode = .directClick,
            directLeftClickAction: DirectClickAction = .openSettings,
            directRightClickAction: DirectClickAction = .toggleEnabled,
            triggerOnKeyUp: Bool = false,
            useDistinctHeavyKeys: Bool = true,
            keyDownActuationID: Int32 = TapticEngine.Profile.pebble.keyDownPulse.primaryID,
            heavyKeyActuationID: Int32 = TapticEngine.Profile.pebble.heavyKeyPulse.primaryID,
            keyUpActuationID: Int32 = TapticEngine.Profile.pebble.keyUpPulse.primaryID
        ) {
            self.isEnabled = isEnabled
            self.profile = profile
            self.strength = strength
            self.menuBarMode = menuBarMode
            self.directLeftClickAction = directLeftClickAction
            self.directRightClickAction = directRightClickAction
            self.triggerOnKeyUp = triggerOnKeyUp
            self.useDistinctHeavyKeys = useDistinctHeavyKeys
            self.keyDownActuationID = keyDownActuationID
            self.heavyKeyActuationID = heavyKeyActuationID
            self.keyUpActuationID = keyUpActuationID
        }
    }

    /// Snapshot of runtime system status owned by the main `TapticKeys` process.
    public struct RuntimeStatus: Equatable {
        public var hasPermission: Bool
        public var hasActuator: Bool
        public var launchAtLogin: Bool

        public init(hasPermission: Bool = false, hasActuator: Bool = false, launchAtLogin: Bool = false) {
            self.hasPermission = hasPermission
            self.hasActuator = hasActuator
            self.launchAtLogin = launchAtLogin
        }
    }

    /// Returns the shared `UserDefaults` domain accessible by both the main app and the Settings helper.
    public static func defaults() -> UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    /// Loads the current user configuration from shared `UserDefaults`.
    public static func loadConfig() -> Config {
        let defaults = defaults()
        var config = Config()

        if defaults.object(forKey: Key.enabled) != nil {
            config.isEnabled = defaults.bool(forKey: Key.enabled)
        }
        if defaults.object(forKey: Key.keyUp) != nil {
            config.triggerOnKeyUp = defaults.bool(forKey: Key.keyUp)
        }
        if defaults.object(forKey: Key.distinctHeavy) != nil {
            config.useDistinctHeavyKeys = defaults.bool(forKey: Key.distinctHeavy)
        }
        if let rawProfile = defaults.string(forKey: Key.profile),
           let profile = TapticEngine.Profile(storedValue: rawProfile) {
            config.profile = profile
            config.keyDownActuationID = profile.keyDownPulse.primaryID
            config.heavyKeyActuationID = profile.heavyKeyPulse.primaryID
            config.keyUpActuationID = profile.keyUpPulse.primaryID
        }
        if defaults.object(forKey: Key.strength) != nil,
           let strength = TapticEngine.Strength(rawValue: defaults.integer(forKey: Key.strength)) {
            config.strength = strength
        }
        if let rawMode = defaults.string(forKey: Key.menuBarMode),
           let mode = MenuBarMode(rawValue: rawMode) {
            config.menuBarMode = mode
        }
        if let rawLeft = defaults.string(forKey: Key.directLeftClickAction),
           let leftAction = DirectClickAction(rawValue: rawLeft) {
            config.directLeftClickAction = leftAction
        }
        if let rawRight = defaults.string(forKey: Key.directRightClickAction),
           let rightAction = DirectClickAction(rawValue: rawRight) {
            config.directRightClickAction = rightAction
        }
        if config.profile == .custom {
            if defaults.object(forKey: Key.keyDownID) != nil {
                config.keyDownActuationID = Int32(defaults.integer(forKey: Key.keyDownID))
            }
            if defaults.object(forKey: Key.heavyKeyID) != nil {
                config.heavyKeyActuationID = Int32(defaults.integer(forKey: Key.heavyKeyID))
            }
            if defaults.object(forKey: Key.keyUpID) != nil {
                config.keyUpActuationID = Int32(defaults.integer(forKey: Key.keyUpID))
            }
        }

        return config
    }

    /// Persists user configuration to shared `UserDefaults`.
    public static func saveConfig(_ config: Config) {
        let defaults = defaults()
        defaults.set(config.isEnabled, forKey: Key.enabled)
        defaults.set(config.triggerOnKeyUp, forKey: Key.keyUp)
        defaults.set(config.useDistinctHeavyKeys, forKey: Key.distinctHeavy)
        defaults.set(config.profile.rawValue, forKey: Key.profile)
        defaults.set(config.strength.rawValue, forKey: Key.strength)
        defaults.set(config.menuBarMode.rawValue, forKey: Key.menuBarMode)
        defaults.set(config.directLeftClickAction.rawValue, forKey: Key.directLeftClickAction)
        defaults.set(config.directRightClickAction.rawValue, forKey: Key.directRightClickAction)
        defaults.set(Int(config.keyDownActuationID), forKey: Key.keyDownID)
        defaults.set(Int(config.heavyKeyActuationID), forKey: Key.heavyKeyID)
        defaults.set(Int(config.keyUpActuationID), forKey: Key.keyUpID)
    }

    /// Publishes the main app's runtime status into shared `UserDefaults`.
    public static func saveRuntimeStatus(_ status: RuntimeStatus) {
        let defaults = defaults()
        defaults.set(status.hasPermission, forKey: Key.statusHasPermission)
        defaults.set(status.hasActuator, forKey: Key.statusHasActuator)
        defaults.set(status.launchAtLogin, forKey: Key.statusLaunchAtLogin)
    }

    /// Reads the latest runtime status published by the main app.
    public static func loadRuntimeStatus() -> RuntimeStatus {
        let defaults = defaults()
        return RuntimeStatus(
            hasPermission: defaults.bool(forKey: Key.statusHasPermission),
            hasActuator: defaults.bool(forKey: Key.statusHasActuator),
            launchAtLogin: defaults.bool(forKey: Key.statusLaunchAtLogin)
        )
    }
}

/// Cross-process `DistributedNotificationCenter` signals between `TapticKeys` and `TapticKeysSettings`.
public enum TapticIPC {
    public enum NotificationName {
        public static let configChanged = Notification.Name("com.local.TapticKeys.configChanged")
        public static let statusChanged = Notification.Name("com.local.TapticKeys.statusChanged")
        public static let requestPermission = Notification.Name("com.local.TapticKeys.requestPermission")
        public static let setLaunchAtLogin = Notification.Name("com.local.TapticKeys.setLaunchAtLogin")
        public static let testPulse = Notification.Name("com.local.TapticKeys.testPulse")
        public static let debugKeyEvent = Notification.Name("com.local.TapticKeys.debugKeyEvent")
        public static let focusSettings = Notification.Name("com.local.TapticKeys.focusSettings")
        public static let quitApp = Notification.Name("com.local.TapticKeys.quitApp")
    }

    public enum PulseKind: String {
        case keyDown
        case heavyKey
        case keyUp
    }

    /// Posts a distributed notification delivered immediately across processes.
    public static func post(_ name: Notification.Name, object: String? = nil) {
        DistributedNotificationCenter.default().postNotificationName(
            name,
            object: object,
            userInfo: nil,
            deliverImmediately: true
        )
    }
}
