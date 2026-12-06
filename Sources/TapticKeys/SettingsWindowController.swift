import AppKit
import ServiceManagement

/// Lightweight, pure-AppKit configuration window allocated lazily when opened.
final class SettingsWindowController: NSWindowController {
    private let engine: TapticEngine
    private let monitor: KeyEventMonitor
    private let onConfigChanged: () -> Void
    private let onRequestPermission: () -> Void

    private var statusLabel: NSTextField!
    private var permissionButton: NSButton!
    private var enabledSwitch: NSSwitch!
    private var profilePopup: NSPopUpButton!
    private var keyDownPopup: NSPopUpButton!
    private var distinctHeavyCheckbox: NSButton!
    private var heavyKeyPopup: NSPopUpButton!
    private var keyUpCheckbox: NSButton!
    private var keyUpPopup: NSPopUpButton!
    private var launchAtLoginCheckbox: NSButton!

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

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: true
        )
        window.title = "TapticKeys Settings"
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        buildUI()
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        refresh()
        window?.center()
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func refresh() {
        let hasPermission = monitor.isRunning
        let hasActuator = engine.isAvailable

        if !hasPermission {
            statusLabel.stringValue = "Accessibility permission required"
            statusLabel.textColor = .systemOrange
            permissionButton.isHidden = false
        } else if !hasActuator {
            statusLabel.stringValue = "No Force Touch trackpad detected"
            statusLabel.textColor = .systemRed
            permissionButton.isHidden = true
        } else if monitor.isEnabled {
            statusLabel.stringValue = "Active — listening for keystrokes"
            statusLabel.textColor = .systemGreen
            permissionButton.isHidden = true
        } else {
            statusLabel.stringValue = "Paused"
            statusLabel.textColor = .secondaryLabelColor
            permissionButton.isHidden = true
        }

        enabledSwitch.state = monitor.isEnabled ? .on : .off
        profilePopup.selectItem(withTitle: monitor.profile.rawValue)

        selectActuationID(monitor.keyDownActuationID, in: keyDownPopup)
        distinctHeavyCheckbox.state = monitor.useDistinctHeavyKeys ? .on : .off
        selectActuationID(monitor.heavyKeyActuationID, in: heavyKeyPopup)
        heavyKeyPopup.isEnabled = monitor.useDistinctHeavyKeys

        keyUpCheckbox.state = monitor.triggerOnKeyUp ? .on : .off
        selectActuationID(monitor.keyUpActuationID, in: keyUpPopup)
        keyUpPopup.isEnabled = monitor.triggerOnKeyUp

        launchAtLoginCheckbox.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
    }

    private func buildUI() {
        guard let contentView = window?.contentView else { return }

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 14
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)

        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
            root.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            root.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            root.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -20)
        ])

        // Status row
        statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = .systemFont(ofSize: 12, weight: .medium)
        permissionButton = NSButton(title: "Grant Permission…", target: self, action: #selector(requestPermissionTapped))
        permissionButton.bezelStyle = .rounded
        permissionButton.controlSize = .small

        let statusRow = NSStackView(views: [statusLabel, NSView(), permissionButton])
        statusRow.orientation = .horizontal
        statusRow.alignment = .centerY
        root.addArrangedSubview(statusRow)
        statusRow.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

        root.addArrangedSubview(makeSeparator(widthAnchor: root.widthAnchor))

        // Enabled row
        let enabledLabel = NSTextField(labelWithString: "Enable Taptic Feedback")
        enabledLabel.font = .systemFont(ofSize: 13, weight: .medium)
        enabledSwitch = NSSwitch()
        enabledSwitch.target = self
        enabledSwitch.action = #selector(enabledToggled)
        let enabledRow = NSStackView(views: [enabledLabel, NSView(), enabledSwitch])
        enabledRow.orientation = .horizontal
        enabledRow.alignment = .centerY
        root.addArrangedSubview(enabledRow)
        enabledRow.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

        // Profile row
        profilePopup = NSPopUpButton()
        for profile in TapticEngine.Profile.allCases {
            profilePopup.addItem(withTitle: profile.rawValue)
        }
        profilePopup.target = self
        profilePopup.action = #selector(profileChanged)
        let profileRow = makeLabeledRow(title: "Feel Profile", control: profilePopup, root: root)
        root.addArrangedSubview(profileRow)

        // Standard key down row
        keyDownPopup = makeActuationPopup(action: #selector(keyDownChanged))
        let keyDownTest = makeTestButton(action: #selector(testKeyDown))
        root.addArrangedSubview(makeActuationRow(title: "Key Down Pulse", popup: keyDownPopup, testButton: keyDownTest, root: root))

        // Heavy keys row
        distinctHeavyCheckbox = NSButton(checkboxWithTitle: "Heavier Space / Return / Delete", target: self, action: #selector(distinctHeavyToggled))
        heavyKeyPopup = makeActuationPopup(action: #selector(heavyKeyChanged))
        let heavyKeyTest = makeTestButton(action: #selector(testHeavyKey))
        root.addArrangedSubview(makeActuationToggleRow(checkbox: distinctHeavyCheckbox, popup: heavyKeyPopup, testButton: heavyKeyTest, root: root))

        // Key up row
        keyUpCheckbox = NSButton(checkboxWithTitle: "Trigger on Key Up", target: self, action: #selector(keyUpToggled))
        keyUpPopup = makeActuationPopup(action: #selector(keyUpChanged))
        let keyUpTest = makeTestButton(action: #selector(testKeyUp))
        root.addArrangedSubview(makeActuationToggleRow(checkbox: keyUpCheckbox, popup: keyUpPopup, testButton: keyUpTest, root: root))

        root.addArrangedSubview(makeSeparator(widthAnchor: root.widthAnchor))

        // Launch at login
        launchAtLoginCheckbox = NSButton(checkboxWithTitle: "Launch TapticKeys at Login", target: self, action: #selector(launchAtLoginToggled))
        root.addArrangedSubview(launchAtLoginCheckbox)
    }

    private func makeSeparator(widthAnchor: NSLayoutDimension) -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        return box
    }

    private func makeLabeledRow(title: String, control: NSView, root: NSStackView) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        let row = NSStackView(views: [label, NSView(), control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        return row
    }

    private func makeActuationRow(title: String, popup: NSPopUpButton, testButton: NSButton, root: NSStackView) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        let row = NSStackView(views: [label, NSView(), popup, testButton])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        return row
    }

    private func makeActuationToggleRow(checkbox: NSButton, popup: NSPopUpButton, testButton: NSButton, root: NSStackView) -> NSStackView {
        let row = NSStackView(views: [checkbox, NSView(), popup, testButton])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        return row
    }

    private func makeActuationPopup(action: Selector) -> NSPopUpButton {
        let popup = NSPopUpButton()
        for id in TapticEngine.supportedActuationIDs {
            popup.addItem(withTitle: "ID \(id)")
            popup.lastItem?.tag = Int(id)
        }
        popup.target = self
        popup.action = action
        return popup
    }

    private func makeTestButton(action: Selector) -> NSButton {
        let button = NSButton(title: "Test", target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small
        return button
    }

    private func selectActuationID(_ id: Int32, in popup: NSPopUpButton) {
        if let idx = popup.itemArray.firstIndex(where: { $0.tag == Int(id) }) {
            popup.selectItem(at: idx)
        }
    }

    @objc private func requestPermissionTapped() {
        onRequestPermission()
        refresh()
    }

    @objc private func enabledToggled() {
        monitor.isEnabled = (enabledSwitch.state == .on)
        if monitor.isEnabled {
            engine.trigger(actuationID: monitor.keyDownActuationID)
        }
        onConfigChanged()
        refresh()
    }

    @objc private func profileChanged() {
        guard let title = profilePopup.selectedItem?.title,
              let profile = TapticEngine.Profile(rawValue: title) else { return }
        monitor.profile = profile
        engine.trigger(actuationID: monitor.keyDownActuationID)
        onConfigChanged()
        refresh()
    }

    @objc private func keyDownChanged() {
        guard let id = keyDownPopup.selectedItem?.tag else { return }
        monitor.keyDownActuationID = Int32(id)
        monitor.profile = .custom
        engine.trigger(actuationID: monitor.keyDownActuationID)
        onConfigChanged()
        refresh()
    }

    @objc private func distinctHeavyToggled() {
        monitor.useDistinctHeavyKeys = (distinctHeavyCheckbox.state == .on)
        onConfigChanged()
        refresh()
    }

    @objc private func heavyKeyChanged() {
        guard let id = heavyKeyPopup.selectedItem?.tag else { return }
        monitor.heavyKeyActuationID = Int32(id)
        monitor.profile = .custom
        engine.trigger(actuationID: monitor.heavyKeyActuationID)
        onConfigChanged()
        refresh()
    }

    @objc private func keyUpToggled() {
        monitor.triggerOnKeyUp = (keyUpCheckbox.state == .on)
        onConfigChanged()
        refresh()
    }

    @objc private func keyUpChanged() {
        guard let id = keyUpPopup.selectedItem?.tag else { return }
        monitor.keyUpActuationID = Int32(id)
        monitor.profile = .custom
        engine.trigger(actuationID: monitor.keyUpActuationID)
        onConfigChanged()
        refresh()
    }

    @objc private func testKeyDown() {
        engine.trigger(actuationID: monitor.keyDownActuationID)
    }

    @objc private func testHeavyKey() {
        engine.trigger(actuationID: monitor.heavyKeyActuationID)
    }

    @objc private func testKeyUp() {
        engine.trigger(actuationID: monitor.keyUpActuationID)
    }

    @objc private func launchAtLoginToggled() {
        let shouldEnable = (launchAtLoginCheckbox.state == .on)
        do {
            if shouldEnable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLoginCheckbox.state = shouldEnable ? .off : .on
        }
    }
}
