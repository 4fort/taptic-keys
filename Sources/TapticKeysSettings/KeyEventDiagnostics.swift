import Combine
import Foundation

/// Isolated observable store for high-frequency live keystroke diagnostics so keystrokes
/// only re-render the diagnostic badge rather than the entire Settings hierarchy.
@MainActor
final class KeyEventDiagnostics: ObservableObject {
    @Published private(set) var lastKeyEvent: String = "—"

    /// Updates the displayed keystroke readout when the event text changes.
    func update(_ text: String) {
        if lastKeyEvent != text {
            lastKeyEvent = text
        }
    }
}
