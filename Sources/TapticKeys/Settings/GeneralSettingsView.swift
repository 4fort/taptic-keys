import AppKit
import SwiftUI

/// General status banner and core behavior toggles.
struct GeneralSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    private var statusInfo: (title: String, subtitle: String, color: Color) {
        if !viewModel.hasPermission {
            return (
                "Accessibility Permission Required",
                "Grant permission in System Settings so TapticKeys can observe keystrokes.",
                .orange
            )
        }
        if !viewModel.hasActuator {
            return (
                "No Force Touch Trackpad Detected",
                "Connect a MacBook Force Touch trackpad or Magic Trackpad.",
                .red
            )
        }
        if viewModel.isEnabled {
            return (
                "TapticKeys is Active",
                "Listening passively with zero typing delay using \(viewModel.profile.rawValue).",
                .green
            )
        }
        return (
            "TapticKeys is Paused",
            "Toggle Enable Taptic Feedback below to resume keystroke haptics.",
            .secondary
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Top hero status card (always interactive so the user can grant permission).
            SettingsSection {
                HStack(spacing: 14) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath))
                            .resizable()
                            .frame(width: 44, height: 44)
                            .accessibilityHidden(true)

                        Circle()
                            .fill(statusInfo.color)
                            .frame(width: 11, height: 11)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 2)
                            )
                            .offset(x: 2, y: 2)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(statusInfo.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)

                        Text(statusInfo.subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 12)

                    if !viewModel.hasPermission {
                        SettingsPillButton("Grant Permission…", systemImage: "lock.open") {
                            viewModel.requestAccessibilityPermission()
                        }
                    } else {
                        SettingsPillButton("Test Pulse", systemImage: "waveform") {
                            viewModel.testKeyDown()
                        }
                    }
                }
                .padding(.horizontal, SettingsStyle.rowHorizontalPadding)
                .padding(.vertical, 14)
            }

            SettingsSection("Startup & Feedback") {
                SettingsRow("Enable Taptic Feedback", subtitle: "Trigger trackpad haptics on every keystroke") {
                    Toggle("Enable Taptic Feedback", isOn: $viewModel.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                SettingsDivider()

                SettingsRow("Open at Login", subtitle: "Start TapticKeys automatically when you sign in") {
                    Toggle("Open at Login", isOn: $viewModel.launchAtLogin)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
            .requiresAccessibilityPermission(viewModel.hasPermission)
        }
    }
}
