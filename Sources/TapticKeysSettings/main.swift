import AppKit
import Foundation
import TapticKeysCore

@MainActor
final class SettingsAppDelegate: NSObject, NSApplicationDelegate {
    private let appBundlePath: String
    private var windowController: SettingsWindowController?
    private var focusObserver: NSObjectProtocol?

    init(appBundlePath: String) {
        self.appBundlePath = appBundlePath
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.applicationIconImage = NSWorkspace.shared.icon(forFile: appBundlePath)
        setupMinimalEditMenu()

        let controller = SettingsWindowController(appBundlePath: appBundlePath) {
            NSApp.terminate(nil)
        }
        self.windowController = controller
        controller.show()

        focusObserver = DistributedNotificationCenter.default().addObserver(
            forName: TapticIPC.NotificationName.focusSettings,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.windowController?.show()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let focusObserver {
            DistributedNotificationCenter.default().removeObserver(focusObserver)
        }
        focusObserver = nil
    }

    /// Enables standard ⌘C / ⌘V / ⌘X / ⌘A / ⌘W shortcuts inside text fields while staying `.accessory`.
    private func setupMinimalEditMenu() {
        let mainMenu = NSMenu()

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}

func resolveAppBundlePath() -> String {
    let args = CommandLine.arguments
    if let flagIndex = args.firstIndex(of: "--app-bundle"), args.indices.contains(flagIndex + 1) {
        return args[flagIndex + 1]
    }
    // Helper bundle: TapticKeys.app/Contents/Helpers/TapticKeysSettings.app/Contents/MacOS/TapticKeysSettings
    // Legacy binary: TapticKeys.app/Contents/Helpers/TapticKeysSettings
    var candidate = URL(fileURLWithPath: args[0]).deletingLastPathComponent()
    var enclosingAppBundle: String?
    while candidate.path != "/" {
        if candidate.pathExtension == "app" {
            enclosingAppBundle = candidate.path
        }
        candidate = candidate.deletingLastPathComponent()
    }
    if let enclosingAppBundle {
        return enclosingAppBundle
    }
    return URL(fileURLWithPath: args[0])
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .path
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = SettingsAppDelegate(appBundlePath: resolveAppBundlePath())
    app.delegate = delegate
    // Stay `.accessory` so tiling window managers (such as OmniWM) float Settings automatically.
    app.setActivationPolicy(.accessory)
    app.run()
}
