import SwiftUI
import TapticKeysCore

/// Setting row pairing a raw hardware actuation ID menu with an inline Test button.
struct ActuationIDRow: View {
    let title: String
    let subtitle: String
    @Binding var actuationID: Int32
    let onTest: () -> Void

    var body: some View {
        SettingsRow(title, subtitle: subtitle) {
            HStack(spacing: 8) {
                SettingsInlineMenu(
                    options: TapticEngine.supportedActuationIDs,
                    selection: actuationID,
                    label: { "ID \($0)" },
                    onSelect: { actuationID = $0 }
                )
                SettingsPillButton("Test", action: onTest)
            }
        }
    }
}
