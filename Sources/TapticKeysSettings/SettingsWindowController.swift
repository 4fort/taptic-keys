import AppKit
import SwiftUI

/// Window host for the standalone on-demand `TapticKeysSettings` helper executable.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let viewModel: SettingsViewModel
    private let onClose: () -> Void

    init(appBundlePath: String, appIcon: NSImage, onClose: @escaping () -> Void) {
        self.onClose = onClose
        self.viewModel = SettingsViewModel(appBundlePath: appBundlePath, appIcon: appIcon)

        let hostingController = NSHostingController(rootView: SettingsView(viewModel: viewModel))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "TapticKeys Settings"
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .automatic
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 820, height: 480)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.contentViewController = hostingController
        window.setContentSize(NSSize(width: 900, height: 540))
        window.center()

        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Presents and focuses the Settings window on the active Space.
    func show() {
        viewModel.refresh()
        Task { @MainActor [weak self] in
            guard let self else { return }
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

    func windowWillClose(_ notification: Notification) {
        // Exit the helper process completely so macOS immediately reclaims 100% of SwiftUI memory.
        Task { @MainActor [onClose] in
            onClose()
        }
    }
}
