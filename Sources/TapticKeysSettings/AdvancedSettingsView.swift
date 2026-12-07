import SwiftUI
import TapticKeysCore

/// Raw hardware actuation ID tuning and live system/event diagnostics.
struct AdvancedSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !viewModel.hasPermission {
                PermissionRequiredBanner {
                    viewModel.requestAccessibilityPermission()
                }
            }

            SettingsSection("Hardware Actuation IDs") {
                ActuationIDRow(
                    title: "Key Down Pulse",
                    subtitle: "Raw MultitouchSupport ID for standard keys",
                    actuationID: $viewModel.keyDownActuationID
                ) {
                    viewModel.testPulse(.keyDown)
                }

                SettingsDivider()

                ActuationIDRow(
                    title: "Heavy Key Pulse",
                    subtitle: "Raw ID for Space, Return, Tab, Delete, Escape, and modifiers",
                    actuationID: $viewModel.heavyKeyActuationID
                ) {
                    viewModel.testPulse(.heavyKey)
                }
                .disabled(!viewModel.useDistinctHeavyKeys)
                .opacity(viewModel.useDistinctHeavyKeys ? 1.0 : 0.45)

                SettingsDivider()

                ActuationIDRow(
                    title: "Key Up Pulse",
                    subtitle: "Raw ID fired when lifting a key (requires Trigger on Key Up)",
                    actuationID: $viewModel.keyUpActuationID
                ) {
                    viewModel.testPulse(.keyUp)
                }
                .disabled(!viewModel.triggerOnKeyUp)
                .opacity(viewModel.triggerOnKeyUp ? 1.0 : 0.45)
            }
            .requiresAccessibilityPermission(viewModel.hasPermission)

            SettingsSection("Diagnostics") {
                SettingsRow("Last Key Event", subtitle: "Live CGEventTap readout while this window is open") {
                    LastKeyEventBadge(diagnostics: viewModel.diagnostics)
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
