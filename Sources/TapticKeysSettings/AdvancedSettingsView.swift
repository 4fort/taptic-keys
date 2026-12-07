import SwiftUI
import TapticKeysCore

/// Raw hardware actuation ID tuning and live system/event diagnostics.
struct AdvancedSettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !viewModel.hasPermission {
                PermissionRequiredBanner {
                    viewModel.requestAccessibilityPermission()
                }
            }

            SettingsSection("Hardware Actuation IDs") {
                SettingsRow("Key Down Pulse", subtitle: "Raw MultitouchSupport ID for standard keys") {
                    HStack(spacing: 8) {
                        SettingsInlineMenu(
                            options: TapticEngine.supportedActuationIDs,
                            selection: viewModel.keyDownActuationID,
                            label: { "ID \($0)" },
                            onSelect: { viewModel.keyDownActuationID = $0 }
                        )
                        SettingsPillButton("Test") {
                            viewModel.testKeyDown()
                        }
                    }
                }

                SettingsDivider()

                SettingsRow("Heavy Key Pulse", subtitle: "Raw ID for Space, Return, Tab, Delete, Escape, and modifiers") {
                    HStack(spacing: 8) {
                        SettingsInlineMenu(
                            options: TapticEngine.supportedActuationIDs,
                            selection: viewModel.heavyKeyActuationID,
                            label: { "ID \($0)" },
                            onSelect: { viewModel.heavyKeyActuationID = $0 }
                        )
                        SettingsPillButton("Test") {
                            viewModel.testHeavyKey()
                        }
                    }
                }
                .disabled(!viewModel.useDistinctHeavyKeys)
                .opacity(viewModel.useDistinctHeavyKeys ? 1.0 : 0.45)

                SettingsDivider()

                SettingsRow("Key Up Pulse", subtitle: "Raw ID fired when lifting a key (requires Trigger on Key Up)") {
                    HStack(spacing: 8) {
                        SettingsInlineMenu(
                            options: TapticEngine.supportedActuationIDs,
                            selection: viewModel.keyUpActuationID,
                            label: { "ID \($0)" },
                            onSelect: { viewModel.keyUpActuationID = $0 }
                        )
                        SettingsPillButton("Test") {
                            viewModel.testKeyUp()
                        }
                    }
                }
                .disabled(!viewModel.triggerOnKeyUp)
                .opacity(viewModel.triggerOnKeyUp ? 1.0 : 0.45)
            }
            .requiresAccessibilityPermission(viewModel.hasPermission)

            SettingsSection("Diagnostics") {
                SettingsRow("Last Key Event", subtitle: "Live CGEventTap readout while this window is open") {
                    Text(viewModel.lastKeyEvent)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            colorScheme == .dark ? Color.black.opacity(0.28) : Color.black.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                }

                SettingsDivider()

                SettingsRow("Trackpad Actuator", subtitle: "Force Touch hardware via MultitouchSupport") {
                    statusPill(
                        text: viewModel.hasActuator ? "Connected" : "Not Detected",
                        color: viewModel.hasActuator ? .green : .red
                    )
                }

                SettingsDivider()

                SettingsRow("Accessibility Permission", subtitle: "Required for passive global CGEventTap listening") {
                    statusPill(
                        text: viewModel.hasPermission ? "Granted" : "Required",
                        color: viewModel.hasPermission ? .green : .orange
                    )
                }
            }
        }
    }

    private func statusPill(text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(color.opacity(0.14), in: Capsule())
    }
}
