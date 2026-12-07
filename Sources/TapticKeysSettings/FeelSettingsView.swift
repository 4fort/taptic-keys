import SwiftUI
import TapticKeysCore

/// Tactile preset card grid, strength strip, everyday key behavior toggles, and live preview.
struct FeelSettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var viewModel: SettingsViewModel
    @State private var scratchpadText = ""

    private let presetProfiles: [TapticEngine.Profile] = [
        .whisper, .pebble, .velvet, .spark, .obsidian, .anvil
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !viewModel.hasPermission {
                PermissionRequiredBanner {
                    viewModel.requestAccessibilityPermission()
                }
            }

            VStack(alignment: .leading, spacing: 20) {
                // Single source of truth for preset selection: the Presets card grid.
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("Presets")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 4)

                        if viewModel.profile == .custom {
                            Text("Custom active")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                    }

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)
                        ],
                        spacing: 10
                    ) {
                        ForEach(presetProfiles, id: \.self) { profile in
                            presetTile(for: profile)
                        }
                    }
                }

                SettingsSection("Tactile Feel") {
                    SettingsRow("Strength", subtitle: "Adjusts tactile intensity across all presets") {
                        SettingsOptionStrip(
                            options: TapticEngine.Strength.allCases,
                            selection: $viewModel.strength,
                            title: { $0.title }
                        )
                    }

                    SettingsDivider()

                    SettingsRow("Distinct Heavy Keys", subtitle: "Space, Return, Tab, Delete, Escape, and modifiers") {
                        Toggle("Distinct Heavy Keys", isOn: $viewModel.useDistinctHeavyKeys)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    SettingsDivider()

                    SettingsRow("Trigger on Key Up", subtitle: "Adds a subtle release pulse when lifting a key") {
                        Toggle("Trigger on Key Up", isOn: $viewModel.triggerOnKeyUp)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }

                SettingsSection("Live Preview") {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Type here to feel \(viewModel.profile.rawValue) (\(viewModel.strength.title))…", text: $scratchpadText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                colorScheme == .dark ? Color.black.opacity(0.28) : Color.black.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
                            )

                        HStack(spacing: 8) {
                            SettingsPillButton("Test Standard Key", systemImage: "keyboard") {
                                viewModel.testKeyDown()
                            }

                            SettingsPillButton("Test Heavy Key", systemImage: "return") {
                                viewModel.testHeavyKey()
                            }

                            Spacer()

                            if !scratchpadText.isEmpty {
                                SettingsPillButton("Clear") {
                                    scratchpadText = ""
                                }
                            }
                        }
                    }
                    .padding(.horizontal, SettingsStyle.rowHorizontalPadding)
                    .padding(.vertical, 14)
                }
            }
            .requiresAccessibilityPermission(viewModel.hasPermission)
        }
    }

    private func presetTile(for profile: TapticEngine.Profile) -> some View {
        let isSelected = (viewModel.profile == profile)
        let cardFill: Color = {
            if isSelected {
                return colorScheme == .dark ? Color.white.opacity(0.11) : Color.accentColor.opacity(0.12)
            }
            return colorScheme == .dark ? Color.white.opacity(0.045) : Color(nsColor: .controlBackgroundColor)
        }()

        let borderColor: Color = {
            if isSelected {
                return Color.accentColor.opacity(0.75)
            }
            return colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
        }()

        return Button {
            viewModel.profile = profile
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(profile.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.accentColor)
                    } else {
                        pulseBadge(for: profile)
                    }
                }

                Text(shortTagline(for: profile))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 11))
            .overlay(
                RoundedRectangle(cornerRadius: 11)
                    .strokeBorder(borderColor, lineWidth: isSelected ? 1.25 : 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
    }

    private func pulseBadge(for profile: TapticEngine.Profile) -> some View {
        let isDouble = profile.keyDownPulse.secondaryID != nil
        return Text(isDouble ? "2×" : "1×")
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.07), in: Capsule())
    }

    private func shortTagline(for profile: TapticEngine.Profile) -> String {
        switch profile {
        case .whisper: return "Ultra-light quiet tap"
        case .pebble: return "Crisp everyday bump"
        case .velvet: return "Deep rounded thump"
        case .spark: return "Lively double-tap"
        case .obsidian: return "Heavy resonant thud"
        case .anvil: return "Bold double-snap"
        case .custom: return "Custom tuning"
        }
    }
}
