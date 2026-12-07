import AppKit
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private enum DefaultsKey {
        static let enabled = "tapticKeys.enabled"
        static let profile = "tapticKeys.profile"
        static let strength = "tapticKeys.strength"
        static let keyUp = "tapticKeys.triggerOnKeyUp"
        static let distinctHeavy = "tapticKeys.useDistinctHeavyKeys"
        static let keyDownID = "tapticKeys.keyDownID"
        static let heavyKeyID = "tapticKeys.heavyKeyID"
        static let keyUpID = "tapticKeys.keyUpID"
    }

    private let engine = TapticEngine()
    private lazy var monitor = KeyEventMonitor(engine: engine)
    private var settingsController: SettingsWindowController?

    private var statusItem: NSStatusItem!
    private var permissionTimer: Timer?

    private var statusMenuItem: NSMenuItem!
    private var enabledMenuItem: NSMenuItem!
    private var keyUpMenuItem: NSMenuItem!
    private var strengthParentMenuItem: NSMenuItem!
    private var permissionMenuItem: NSMenuItem!
    private var profileMenuItems: [TapticEngine.Profile: NSMenuItem] = [:]
    private var strengthMenuItems: [TapticEngine.Strength: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadPreferences()
        setupStatusItem()
        startMonitoringIfPermitted(prompt: true)
        refreshUI()
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        monitor.stop()
        engine.closeActuator()
    }

    private func loadPreferences() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: DefaultsKey.enabled) != nil {
            monitor.isEnabled = defaults.bool(forKey: DefaultsKey.enabled)
        }
        if defaults.object(forKey: DefaultsKey.keyUp) != nil {
            monitor.triggerOnKeyUp = defaults.bool(forKey: DefaultsKey.keyUp)
        }
        if defaults.object(forKey: DefaultsKey.distinctHeavy) != nil {
            monitor.useDistinctHeavyKeys = defaults.bool(forKey: DefaultsKey.distinctHeavy)
        }
        if let rawProfile = defaults.string(forKey: DefaultsKey.profile),
           let profile = TapticEngine.Profile(storedValue: rawProfile) {
            monitor.profile = profile
        }
        if defaults.object(forKey: DefaultsKey.strength) != nil,
           let strength = TapticEngine.Strength(rawValue: defaults.integer(forKey: DefaultsKey.strength)) {
            monitor.strength = strength
        }
        if monitor.profile == .custom {
            if defaults.object(forKey: DefaultsKey.keyDownID) != nil {
                monitor.keyDownActuationID = Int32(defaults.integer(forKey: DefaultsKey.keyDownID))
            }
            if defaults.object(forKey: DefaultsKey.heavyKeyID) != nil {
                monitor.heavyKeyActuationID = Int32(defaults.integer(forKey: DefaultsKey.heavyKeyID))
            }
            if defaults.object(forKey: DefaultsKey.keyUpID) != nil {
                monitor.keyUpActuationID = Int32(defaults.integer(forKey: DefaultsKey.keyUpID))
            }
        }
    }

    private func savePreferences() {
        let defaults = UserDefaults.standard
        defaults.set(monitor.isEnabled, forKey: DefaultsKey.enabled)
        defaults.set(monitor.triggerOnKeyUp, forKey: DefaultsKey.keyUp)
        defaults.set(monitor.useDistinctHeavyKeys, forKey: DefaultsKey.distinctHeavy)
        defaults.set(monitor.profile.rawValue, forKey: DefaultsKey.profile)
        defaults.set(monitor.strength.rawValue, forKey: DefaultsKey.strength)
        defaults.set(Int(monitor.keyDownActuationID), forKey: DefaultsKey.keyDownID)
        defaults.set(Int(monitor.heavyKeyActuationID), forKey: DefaultsKey.heavyKeyID)
        defaults.set(Int(monitor.keyUpActuationID), forKey: DefaultsKey.keyUpID)
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.autoenablesItems = false

        statusMenuItem = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        menu.addItem(.separator())

        enabledMenuItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "e")
        enabledMenuItem.target = self
        menu.addItem(enabledMenuItem)

        keyUpMenuItem = NSMenuItem(title: "Trigger on Key Up", action: #selector(toggleKeyUp), keyEquivalent: "")
        keyUpMenuItem.target = self
        menu.addItem(keyUpMenuItem)

        menu.addItem(.separator())

        let profileHeader = NSMenuItem(title: "Feel Profile", action: nil, keyEquivalent: "")
        profileHeader.isEnabled = false
        menu.addItem(profileHeader)

        for profile in TapticEngine.Profile.allCases where profile != .custom {
            let item = NSMenuItem(title: profile.rawValue, action: #selector(selectProfile(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = profile.rawValue
            profileMenuItems[profile] = item
            menu.addItem(item)
        }

        strengthParentMenuItem = NSMenuItem(title: "Strength", action: nil, keyEquivalent: "")
        let strengthSubmenu = NSMenu()
        strengthSubmenu.autoenablesItems = false
        for strength in TapticEngine.Strength.allCases {
            let item = NSMenuItem(title: strength.title, action: #selector(selectStrength(_:)), keyEquivalent: "")
            item.target = self
            item.tag = strength.rawValue
            strengthMenuItems[strength] = item
            strengthSubmenu.addItem(item)
        }
        strengthParentMenuItem.submenu = strengthSubmenu
        menu.addItem(.separator())
        menu.addItem(strengthParentMenuItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        permissionMenuItem = NSMenuItem(
            title: "Grant Accessibility Permission…",
            action: #selector(requestAccessibilityPermission),
            keyEquivalent: ""
        )
        permissionMenuItem.target = self
        menu.addItem(permissionMenuItem)

        let quitItem = NSMenuItem(title: "Quit TapticKeys", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func startMonitoringIfPermitted(prompt: Bool) {
        let trusted = KeyEventMonitor.hasAccessibilityPermission(prompt: prompt)
        if trusted, monitor.start() {
            permissionTimer?.invalidate()
            permissionTimer = nil
            return
        }

        // Poll briefly only until the user grants Accessibility permission in System Settings.
        if permissionTimer == nil {
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if KeyEventMonitor.hasAccessibilityPermission(prompt: false), self.monitor.start() {
                        self.permissionTimer?.invalidate()
                        self.permissionTimer = nil
                        self.refreshUI()
                    }
                }
            }
        }
    }

    private func refreshUI() {
        let hasPermission = monitor.isRunning
        let hasActuator = engine.isAvailable

        if !hasPermission {
            statusMenuItem.title = "Status: Waiting for Accessibility Permission"
        } else if !hasActuator {
            statusMenuItem.title = "Status: No Force Touch Trackpad Detected"
        } else if monitor.isEnabled {
            statusMenuItem.title = "Status: Active"
        } else {
            statusMenuItem.title = "Status: Paused"
        }

        enabledMenuItem.state = monitor.isEnabled ? .on : .off
        enabledMenuItem.isEnabled = hasPermission
        keyUpMenuItem.state = monitor.triggerOnKeyUp ? .on : .off
        keyUpMenuItem.isEnabled = hasPermission
        strengthParentMenuItem.isEnabled = hasPermission
        permissionMenuItem.isHidden = hasPermission

        for (profile, item) in profileMenuItems {
            item.state = (profile == monitor.profile) ? .on : .off
            item.isEnabled = hasPermission
        }
        for (strength, item) in strengthMenuItems {
            item.state = (strength == monitor.strength) ? .on : .off
            item.isEnabled = hasPermission
        }

        if let button = statusItem.button {
            let isActive = hasPermission && hasActuator && monitor.isEnabled
            let image = MenuBarIcon.makeImage(showWaves: isActive)
            image.accessibilityDescription = "TapticKeys"
            button.image = image
            button.appearsDisabled = !isActive
        }

        settingsController?.refresh()
    }

    @objc private func openSettings() {
        if settingsController == nil {
            settingsController = SettingsWindowController(
                engine: engine,
                monitor: monitor,
                onConfigChanged: { [weak self] in
                    self?.savePreferences()
                    self?.refreshUI()
                },
                onRequestPermission: { [weak self] in
                    self?.requestAccessibilityPermission()
                },
                onClose: { [weak self] in
                    self?.settingsController = nil
                }
            )
        }
        settingsController?.show()
    }

    @objc private func toggleEnabled() {
        guard monitor.isRunning else { return }
        monitor.isEnabled.toggle()
        savePreferences()
        if monitor.isEnabled {
            engine.trigger(monitor.keyDownPulse, strength: monitor.strength)
        }
        refreshUI()
    }

    @objc private func toggleKeyUp() {
        guard monitor.isRunning else { return }
        monitor.triggerOnKeyUp.toggle()
        savePreferences()
        refreshUI()
    }

    @objc private func selectProfile(_ sender: NSMenuItem) {
        guard monitor.isRunning,
              let raw = sender.representedObject as? String,
              let profile = TapticEngine.Profile(rawValue: raw) else { return }
        monitor.profile = profile
        savePreferences()
        engine.trigger(monitor.keyDownPulse, strength: monitor.strength)
        refreshUI()
    }

    @objc private func selectStrength(_ sender: NSMenuItem) {
        guard monitor.isRunning,
              let strength = TapticEngine.Strength(rawValue: sender.tag) else { return }
        monitor.strength = strength
        savePreferences()
        engine.trigger(monitor.keyDownPulse, strength: monitor.strength)
        refreshUI()
    }

    @objc private func requestAccessibilityPermission() {
        startMonitoringIfPermitted(prompt: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshUI()
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
