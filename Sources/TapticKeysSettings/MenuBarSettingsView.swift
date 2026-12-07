import SwiftUI
import TapticKeysCore

/// Menu bar display mode and configurable left/right click actions for Direct mode.
struct MenuBarSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    private var hasDirectSettingsAccess: Bool {
        let accessActions: Set<TapticPreferences.DirectClickAction> = [.openSettings, .openMenu]
        return accessActions.contains(viewModel.directLeftClickAction)
            || accessActions.contains(viewModel.directRightClickAction)
    }

    private var hasDirectMenuAction: Bool {
        viewModel.directLeftClickAction == .openMenu || viewModel.directRightClickAction == .openMenu
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !viewModel.hasPermission {
                PermissionRequiredBanner {
                    viewModel.requestAccessibilityPermission()
                }
            }

            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    SettingsSection("Menu Bar Icon") {
                        SettingsRow("Display Mode", subtitle: viewModel.menuBarMode.subtitle) {
                            SettingsOptionStrip(
                                options: TapticPreferences.MenuBarMode.allCases,
                                selection: $viewModel.menuBarMode,
                                title: { $0.title }
                            )
                        }
                    }

                    if viewModel.menuBarMode == .dropdownMenu {
                        Label(
                            "Tip: Choosing Menu uses slightly more memory than Direct mode.",
                            systemImage: "info.circle"
                        )
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                    }
                }

                if viewModel.menuBarMode == .directClick {
                    VStack(alignment: .leading, spacing: 10) {
                        SettingsSection("Direct Click Actions") {
                            SettingsRow("Left Click", subtitle: "Action triggered when left-clicking the menu bar icon") {
                                SettingsInlineMenu(
                                    options: TapticPreferences.DirectClickAction.allCases,
                                    selection: viewModel.directLeftClickAction,
                                    label: { $0.title },
                                    icon: { $0.symbolName },
                                    onSelect: { viewModel.directLeftClickAction = $0 }
                                )
                            }

                            SettingsDivider()

                            SettingsRow("Right Click", subtitle: "Action triggered on right-click or Control-click") {
                                SettingsInlineMenu(
                                    options: TapticPreferences.DirectClickAction.allCases,
                                    selection: viewModel.directRightClickAction,
                                    label: { $0.title },
                                    icon: { $0.symbolName },
                                    onSelect: { viewModel.directRightClickAction = $0 }
                                )
                            }
                        }

                        if hasDirectMenuAction {
                            Label(
                                "Tip: Choosing Show Menu uses slightly more memory when displaying the dropdown menu.",
                                systemImage: "info.circle"
                            )
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                        }

                        if !hasDirectSettingsAccess {
                            Label(
                                "Tip: Re-launch TapticKeys from Spotlight or Raycast anytime to open Settings.",
                                systemImage: "info.circle"
                            )
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                        }
                    }
                } else if viewModel.menuBarMode == .hidden {
                    Label(
                        "TapticKeys keeps running in the background. Launch it from Spotlight, Raycast, or Finder whenever you want to open Settings.",
                        systemImage: "info.circle"
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                }
            }
            .animation(.easeInOut(duration: 0.18), value: viewModel.menuBarMode)
            .animation(.easeInOut(duration: 0.18), value: hasDirectMenuAction)
            .animation(.easeInOut(duration: 0.18), value: hasDirectSettingsAccess)
            .requiresAccessibilityPermission(viewModel.hasPermission)
        }
    }
}
