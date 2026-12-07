import SwiftUI

/// Compact monospaced readout that subscribes exclusively to `KeyEventDiagnostics`.
struct LastKeyEventBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var diagnostics: KeyEventDiagnostics

    var body: some View {
        Text(diagnostics.lastKeyEvent)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                colorScheme == .dark ? Color.black.opacity(0.28) : Color.black.opacity(0.05),
                in: RoundedRectangle(cornerRadius: 6)
            )
    }
}
