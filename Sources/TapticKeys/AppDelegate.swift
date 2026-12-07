import AppKit
import ServiceManagement
import TapticKeysCore

/// Pure AppKit menu-bar application delegate. Keeps SwiftUI out of the main process by spawning
/// the bundled `TapticKeysSettings` helper only when the user opens Settings.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let engine = TapticEngine()
    private lazy var monitor = KeyEventMonitor(engine: engine)
    private var menuBarMode: TapticPreferences.MenuBarMode = .directClick
    private var directLeftClickAction: TapticPreferences.DirectClickAction = .openSettings
    private var directRightClickAction: TapticPreferences.DirectClickAction = .toggleEnabled
    private var settingsProcess: Process?
    private var ipcObservers: [NSObjectProtocol] = []
    private var lastPublishedStatus: TapticPreferences.RuntimeStatus?

    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var permissionTimer: Timer?

    private var statusMenuItem: NSMenuItem?
    private var enabledMenuItem: NSMenuItem?
    private var keyUpMenuItem: NSMenuItem?
    private var strengthParentMenuItem: NSMenuItem?
    private var permissionMenuItem: NSMenuItem?
    private var profileMenuItems: [TapticEngine.Profile: NSMenuItem] = [:]
    private var strengthMenuItems: [TapticEngine.Strength: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        let config = TapticPreferences.loadConfig()
        monitor.apply(config)
        menuBarMode = config.menuBarMode
        directLeftClickAction = config.directLeftClickAction
        directRightClickAction = config.directRightClickAction

        applyMenuBarMode()
        setupIPCObservers()
        startMonitoringIfPermitted(prompt: true)
        refreshUI()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Re-launching TapticKeys from Spotlight, Raycast, or Finder opens Settings (essential in Hidden mode).
        openSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        monitor.onDebugEvent = nil
        monitor.stop()
        engine.closeActuator()

        TapticIPC.removeObservers(&ipcObservers)

        if let process = settingsProcess, process.isRunning {
            process.terminate()
        }
        settingsProcess = nil
    }

    // MARK: - Menu Bar Modes

    private func applyMenuBarMode() {
        switch menuBarMode {
        case .hidden:
            if let existing = statusItem {
                NSStatusBar.system.removeStatusItem(existing)
                statusItem = nil
            }
            tearDownMenu()

        case .directClick:
            let item = ensureStatusItem()
            item.menu = nil
            tearDownMenu()
            if let button = item.button {
                button.target = self
                button.action = #selector(handleDirectStatusBarClick)
                button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }

        case .dropdownMenu:
            let item = ensureStatusItem()
            if let button = item.button {
                button.target = nil
                button.action = nil
            }
            if statusMenu == nil {
                buildStatusMenu()
            }
            statusMenu?.delegate = nil
            item.menu = statusMenu
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menuBarMode == .directClick, menu === statusMenu else { return }
        statusItem?.menu = nil
        Task { @MainActor [weak self] in
            guard let self, self.menuBarMode == .directClick, self.statusItem?.menu == nil else { return }
            self.tearDownMenu()
        }
    }

    private func ensureStatusItem() -> NSStatusItem {
        if let statusItem {
            return statusItem
        }
        let created = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem = created
        return created
    }

    private func tearDownMenu() {
        statusMenu = nil
        statusMenuItem = nil
        enabledMenuItem = nil
        keyUpMenuItem = nil
        strengthParentMenuItem = nil
        permissionMenuItem = nil
        profileMenuItems.removeAll()
        strengthMenuItems.removeAll()
    }

    private func buildStatusMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let status = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        statusMenuItem = status

        menu.addItem(.separator())

        let enabled = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "e")
        enabled.target = self
        menu.addItem(enabled)
        enabledMenuItem = enabled

        let keyUp = NSMenuItem(title: "Trigger on Key Up", action: #selector(toggleKeyUp), keyEquivalent: "")
        keyUp.target = self
        menu.addItem(keyUp)
        keyUpMenuItem = keyUp

        menu.addItem(.separator())

        let profileHeader = NSMenuItem(title: "Feel Profile", action: nil, keyEquivalent: "")
        profileHeader.isEnabled = false
        menu.addItem(profileHeader)

        profileMenuItems.removeAll()
        for profile in TapticEngine.Profile.allCases where profile != .custom {
            let item = NSMenuItem(title: profile.rawValue, action: #selector(selectProfile(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = profile.rawValue
            profileMenuItems[profile] = item
            menu.addItem(item)
        }

        let strengthParent = NSMenuItem(title: "Strength", action: nil, keyEquivalent: "")
        let strengthSubmenu = NSMenu()
        strengthSubmenu.autoenablesItems = false
        strengthMenuItems.removeAll()
        for strength in TapticEngine.Strength.allCases {
            let item = NSMenuItem(title: strength.title, action: #selector(selectStrength(_:)), keyEquivalent: "")
            item.target = self
            item.tag = strength.rawValue
            strengthMenuItems[strength] = item
            strengthSubmenu.addItem(item)
        }
        strengthParent.submenu = strengthSubmenu
        menu.addItem(.separator())
        menu.addItem(strengthParent)
        strengthParentMenuItem = strengthParent

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let permission = NSMenuItem(
            title: "Grant Accessibility Permission…",
            action: #selector(requestAccessibilityPermission),
            keyEquivalent: ""
        )
        permission.target = self
        menu.addItem(permission)
        permissionMenuItem = permission

        let quitItem = NSMenuItem(title: "Quit TapticKeys", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusMenu = menu
    }

    // MARK: - Cross-Process IPC with Settings Helper

    private func setupIPCObservers() {
        ipcObservers = [
            TapticIPC.observe(TapticIPC.NotificationName.configChanged) { [weak self] sender in
                guard sender != "main", let self, self.monitor.isRunning else { return }
                let config = TapticPreferences.loadConfig()
                self.monitor.apply(config)
                self.directLeftClickAction = config.directLeftClickAction
                self.directRightClickAction = config.directRightClickAction
                if self.menuBarMode != config.menuBarMode {
                    self.menuBarMode = config.menuBarMode
                    self.applyMenuBarMode()
                }
                self.refreshUI(notifyHelper: false)
            },
            TapticIPC.observe(TapticIPC.NotificationName.requestPermission) { [weak self] _ in
                self?.requestAccessibilityPermission()
            },
            TapticIPC.observe(TapticIPC.NotificationName.setLaunchAtLogin) { [weak self] payload in
                guard let self, self.monitor.isRunning else { return }
                let shouldEnable = (payload == "true")
                do {
                    if shouldEnable {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    // Revert UI state on failure via publishRuntimeStatus.
                }
                self.publishRuntimeStatus(force: true)
            },
            TapticIPC.observe(TapticIPC.NotificationName.testPulse) { [weak self] payload in
                guard let self, let payload, let kind = TapticIPC.PulseKind(rawValue: payload) else { return }
                switch kind {
                case .keyDown:
                    self.engine.trigger(resolvedPulse: self.monitor.resolvedKeyDownPulse)
                case .heavyKey:
                    self.engine.trigger(resolvedPulse: self.monitor.resolvedHeavyKeyPulse)
                case .keyUp:
                    self.engine.trigger(resolvedPulse: self.monitor.resolvedKeyUpPulse)
                }
            },
            TapticIPC.observe(TapticIPC.NotificationName.quitApp) { [weak self] _ in
                self?.quitApp()
            }
        ]
    }

    private func currentConfig() -> TapticPreferences.Config {
        var config = monitor.currentConfig()
        config.menuBarMode = menuBarMode
        config.directLeftClickAction = directLeftClickAction
        config.directRightClickAction = directRightClickAction
        return config
    }

    private func publishRuntimeStatus(force: Bool = false) {
        let status = TapticPreferences.RuntimeStatus(
            hasPermission: monitor.isRunning,
            hasActuator: engine.isAvailable,
            launchAtLogin: SMAppService.mainApp.status == .enabled
        )
        guard force || status != lastPublishedStatus else { return }
        lastPublishedStatus = status
        TapticPreferences.saveRuntimeStatus(status)
        if settingsProcess?.isRunning == true {
            TapticIPC.post(TapticIPC.NotificationName.statusChanged)
        }
    }

    // MARK: - Monitoring & UI State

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

    private func updateStatusMenuState() {
        let hasPermission = monitor.isRunning
        let hasActuator = engine.isAvailable

        if !hasPermission {
            statusMenuItem?.title = "Status: Waiting for Accessibility Permission"
        } else if !hasActuator {
            statusMenuItem?.title = "Status: No Force Touch Trackpad Detected"
        } else if monitor.isEnabled {
            statusMenuItem?.title = "Status: Active"
        } else {
            statusMenuItem?.title = "Status: Paused"
        }

        enabledMenuItem?.state = monitor.isEnabled ? .on : .off
        enabledMenuItem?.isEnabled = hasPermission
        keyUpMenuItem?.state = monitor.triggerOnKeyUp ? .on : .off
        keyUpMenuItem?.isEnabled = hasPermission
        strengthParentMenuItem?.isEnabled = hasPermission
        permissionMenuItem?.isHidden = hasPermission

        for (profile, item) in profileMenuItems {
            item.state = (profile == monitor.profile) ? .on : .off
            item.isEnabled = hasPermission
        }
        for (strength, item) in strengthMenuItems {
            item.state = (strength == monitor.strength) ? .on : .off
            item.isEnabled = hasPermission
        }
    }

    private func directModeTooltip(isActive: Bool) -> String {
        let state = isActive ? "Active" : "Paused"
        var hints: [String] = []
        if let left = directLeftClickAction.tooltipLabel(isEnabled: monitor.isEnabled) {
            hints.append("Left-click: \(left)")
        }
        if let right = directRightClickAction.tooltipLabel(isEnabled: monitor.isEnabled) {
            hints.append("Right-click: \(right)")
        }
        guard !hints.isEmpty else {
            return "TapticKeys (\(state))"
        }
        return "TapticKeys (\(state)) — \(hints.joined(separator: ", "))"
    }

    private func refreshUI(notifyHelper: Bool = true) {
        let hasPermission = monitor.isRunning
        let hasActuator = engine.isAvailable

        updateStatusMenuState()

        if let button = statusItem?.button {
            let isActive = hasPermission && hasActuator && monitor.isEnabled
            let image = MenuBarIcon.image(showWaves: isActive)
            if button.image !== image {
                button.image = image
            }
            button.appearsDisabled = !isActive
            let newTooltip = (menuBarMode == .directClick) ? directModeTooltip(isActive: isActive) : nil
            if button.toolTip != newTooltip {
                button.toolTip = newTooltip
            }
        }

        publishRuntimeStatus()
        if notifyHelper, settingsProcess?.isRunning == true {
            TapticIPC.post(TapticIPC.NotificationName.configChanged, object: "main")
        }
    }

    // MARK: - Actions

    @objc private func handleDirectStatusBarClick() {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)
        let action = isRightClick ? directRightClickAction : directLeftClickAction
        performDirectClickAction(action)
    }

    private func performDirectClickAction(_ action: TapticPreferences.DirectClickAction) {
        switch action {
        case .openSettings:
            openSettings()
        case .toggleEnabled:
            toggleEnabled()
        case .openMenu:
            showTransientStatusMenu()
        case .none:
            break
        }
    }

    private func showTransientStatusMenu() {
        guard let item = statusItem, let button = item.button else { return }
        if statusMenu == nil {
            buildStatusMenu()
        }
        updateStatusMenuState()
        statusMenu?.delegate = self
        item.menu = statusMenu
        button.performClick(nil)
    }

    @objc private func openSettings() {
        publishRuntimeStatus(force: true)

        if let running = settingsProcess, running.isRunning {
            TapticIPC.post(TapticIPC.NotificationName.focusSettings)
            return
        }

        let helperURL = Bundle.main.bundleURL
            .appending(path: "Contents/Helpers/TapticKeysSettings.app/Contents/MacOS/TapticKeysSettings")

        guard FileManager.default.isExecutableFile(atPath: helperURL.path) else { return }

        let process = Process()
        process.executableURL = helperURL
        process.arguments = ["--app-bundle", Bundle.main.bundlePath]
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.settingsProcess = nil
                self?.monitor.onDebugEvent = nil
            }
        }

        do {
            try process.run()
            settingsProcess = process
            monitor.onDebugEvent = { text in
                TapticIPC.post(TapticIPC.NotificationName.debugKeyEvent, object: text)
            }
        } catch {
            settingsProcess = nil
            monitor.onDebugEvent = nil
        }
    }

    private func updateMonitorConfig(previewKeyDown: Bool = false, _ mutate: () -> Void) {
        guard monitor.isRunning else { return }
        mutate()
        TapticPreferences.saveConfig(currentConfig())
        if previewKeyDown {
            engine.trigger(resolvedPulse: monitor.resolvedKeyDownPulse)
        }
        refreshUI()
    }

    @objc private func toggleEnabled() {
        updateMonitorConfig {
            monitor.isEnabled.toggle()
            if monitor.isEnabled {
                engine.trigger(resolvedPulse: monitor.resolvedKeyDownPulse)
            }
        }
    }

    @objc private func toggleKeyUp() {
        updateMonitorConfig {
            monitor.triggerOnKeyUp.toggle()
        }
    }

    @objc private func selectProfile(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let profile = TapticEngine.Profile(rawValue: raw) else { return }
        updateMonitorConfig(previewKeyDown: true) {
            monitor.profile = profile
        }
    }

    @objc private func selectStrength(_ sender: NSMenuItem) {
        guard let strength = TapticEngine.Strength(rawValue: sender.tag) else { return }
        updateMonitorConfig(previewKeyDown: true) {
            monitor.strength = strength
        }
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
