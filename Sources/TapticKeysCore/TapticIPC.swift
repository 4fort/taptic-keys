import Foundation

/// Cross-process `DistributedNotificationCenter` signals between `TapticKeys` and `TapticKeysSettings`.
public enum TapticIPC {
    /// Named distributed notifications exchanged between the menu-bar app and Settings helper.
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

    /// Identifies which pulse waveform to preview via `NotificationName.testPulse`.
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

    /// Registers a main-actor observer for a distributed notification and returns its token.
    public static func observe(
        _ name: Notification.Name,
        handler: @escaping @MainActor (String?) -> Void
    ) -> NSObjectProtocol {
        DistributedNotificationCenter.default().addObserver(
            forName: name,
            object: nil,
            queue: .main
        ) { notification in
            let payload = notification.object as? String
            MainActor.assumeIsolated {
                handler(payload)
            }
        }
    }

    /// Unregisters and clears a collection of distributed notification observer tokens.
    public static func removeObservers(_ observers: inout [NSObjectProtocol]) {
        let center = DistributedNotificationCenter.default()
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
    }
}
