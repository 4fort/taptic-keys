import AppKit
import SwiftUI

/// Lightweight AppKit window host for the lazy SwiftUI Settings UI.
/// Released completely when closed to keep idle memory footprint minimal.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let viewModel: SettingsViewModel
    private let onClose: () -> Void

    init(
        engine: TapticEngine,
        monitor: KeyEventMonitor,
        onConfigChanged: @escaping () -> Void,
        onRequestPermission: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.onClose = onClose
        self.viewModel = SettingsViewModel(
            engine: engine,
            monitor: monitor,
            onConfigChanged: onConfigChanged,
            onRequestPermission: onRequestPermission
        )

        let hostingController = NSHostingController(rootView: SettingsView(viewModel: viewModel))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "TapticKeys Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        let toolbar = NSToolbar(identifier: "TapticKeysSettingsToolbar")
        toolbar.showsBaselineSeparator = false
        window.toolbar = toolbar
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 700, height: 480)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.contentViewController = hostingController
        window.center()

        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Presents the Settings window on the active Space while staying an `.accessory` app
    /// so tiling window managers (such as OmniWM) float it automatically like Raycast Settings.
    func show() {
        viewModel.refresh()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.window?.center()
            if #available(macOS 14.0, *) {
                NSApp.activate()
            } else {
                NSApp.activate(ignoringOtherApps: true)
            }
            self.showWindow(nil)
            self.window?.makeKeyAndOrderFront(nil)
            self.window?.orderFrontRegardless()
        }
    }

    /// Synchronizes the open SwiftUI Settings view with changes made from the menu bar.
    func refresh() {
        viewModel.refresh()
    }

    func windowWillClose(_ notification: Notification) {
        // Release the SwiftUI hosting hierarchy and window backing store on the next run-loop tick.
        DispatchQueue.main.async { [onClose] in
            onClose()
        }
    }
}
