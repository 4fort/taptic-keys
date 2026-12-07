import AppKit
import SwiftUI

/// App metadata and version summary pane.
struct AboutSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    private var appIcon: NSImage {
        NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsSection {
                HStack(spacing: 16) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("TapticKeys")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.primary)

                            Text("v\(appVersion)")
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.07), in: Capsule())
                        }

                        Text("Lightweight macOS menu-bar utility that brings Force Touch Taptic Engine feedback to every keystroke.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()
                }
                .padding(.horizontal, SettingsStyle.rowHorizontalPadding)
                .padding(.vertical, 16)
            }

            SettingsSection("Engine") {
                SettingsRow("Event Capture", subtitle: "Passive listen-only CGEventTap with zero typing delay") {
                    Text("AppKit")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                SettingsDivider()

                SettingsRow("Haptic Driver", subtitle: "Direct Force Touch actuator pulses via MultitouchSupport") {
                    Text(viewModel.hasActuator ? "Ready" : "Unavailable")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(viewModel.hasActuator ? .green : .secondary)
                }
            }
        }
    }
}
