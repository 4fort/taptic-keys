import SwiftUI

/// Sidebar navigation categories displayed in the Settings window.
enum SettingsCategory: String, CaseIterable, Identifiable {
    case general = "General"
    case feel = "Feel & Presets"
    case menuBar = "Menu Bar"
    case advanced = "Advanced"
    case about = "About"

    var id: String { rawValue }

    /// SF Symbol icon name for the sidebar badge.
    var symbolName: String {
        switch self {
        case .general: return "gearshape.fill"
        case .feel: return "waveform"
        case .menuBar: return "menubar.rectangle"
        case .advanced: return "wrench.and.screwdriver.fill"
        case .about: return "info.circle.fill"
        }
    }

    /// Accent gradient colors for the Raycast-style rounded icon badge.
    var badgeColors: [Color] {
        switch self {
        case .general: return [Color.gray.opacity(0.65), Color.gray.opacity(0.45)]
        case .feel: return [Color.indigo, Color.blue]
        case .menuBar: return [Color.purple, Color.pink.opacity(0.85)]
        case .advanced: return [Color.orange, Color.red.opacity(0.85)]
        case .about: return [Color.teal, Color.cyan]
        }
    }

    /// Searchable keywords so the sidebar search bar filters categories accurately.
    var searchKeywords: [String] {
        switch self {
        case .general:
            return ["general", "status", "enable", "enabled", "accessibility", "permission", "login", "startup", "launch", "quit"]
        case .feel:
            return ["feel", "preset", "presets", "custom", "studio", "pad", "intensity", "thock", "clack", "strength", "soft", "medium", "firm", "max", "whisper", "pebble", "velvet", "spark", "obsidian", "anvil", "heavy", "key up", "release", "preview", "test"]
        case .menuBar:
            return ["menu bar", "menubar", "icon", "hidden", "direct", "dropdown", "menu", "left click", "right click", "click", "pause", "toggle", "settings", "action"]
        case .advanced:
            return ["advanced", "custom", "tuning", "actuation", "id", "diagnostics", "debug", "last key", "event tap", "actuator", "hardware"]
        case .about:
            return ["about", "version", "info"]
        }
    }

    /// Returns `true` when the category matches the user's sidebar search query.
    func matches(query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return rawValue.localizedStandardContains(trimmed)
            || searchKeywords.contains { $0.localizedStandardContains(trimmed) }
    }
}
