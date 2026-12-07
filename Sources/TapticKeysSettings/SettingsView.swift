import AppKit
import SwiftUI
import TapticKeysCore

/// Raycast-inspired frameless Settings shell with translucent sidebar, search, and Liquid Glass history pill.
struct SettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var viewModel: SettingsViewModel

    @State private var selectedCategory: SettingsCategory = .general
    @State private var history: [SettingsCategory] = [.general]
    @State private var historyIndex: Int = 0
    @State private var searchQuery: String = ""

    private var filteredPrimaryCategories: [SettingsCategory] {
        [SettingsCategory.general, .feel, .menuBar, .advanced].filter { $0.matches(query: searchQuery) }
    }

    private var filteredSecondaryCategories: [SettingsCategory] {
        [SettingsCategory.about].filter { $0.matches(query: searchQuery) }
    }

    private var canGoBack: Bool { historyIndex > 0 }
    private var canGoForward: Bool { historyIndex < history.count - 1 }

    private var detailBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.085, green: 0.087, blue: 0.095)
            : Color(nsColor: .windowBackgroundColor)
    }

    private var statusSummary: (text: String, color: Color) {
        if !viewModel.hasPermission {
            return ("Permission Required", .orange)
        }
        if !viewModel.hasActuator {
            return ("No Trackpad", .red)
        }
        return viewModel.isEnabled ? ("Active · \(viewModel.profile.rawValue)", .green) : ("Paused", .secondary)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: SettingsStyle.sidebarWidth)
                .background(SidebarMaterialBackground().ignoresSafeArea())

            Rectangle()
                .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.09))
                .frame(width: 1)
                .ignoresSafeArea()

            detailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(detailBackground.ignoresSafeArea())
        }
        .frame(minWidth: 760, minHeight: 480)
        .onChange(of: searchQuery) { newValue in
            guard !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let allMatches = filteredPrimaryCategories + filteredSecondaryCategories
            if let first = allMatches.first, !allMatches.contains(selectedCategory) {
                navigate(to: first)
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Leave breathing room for unified-toolbar traffic lights in the transparent titlebar.
            Spacer().frame(height: 44)

            searchField
                .padding(.horizontal, 12)

            appStatusHeader
                .padding(.horizontal, 14)
                .padding(.vertical, 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(filteredPrimaryCategories) { category in
                        sidebarRow(for: category)
                    }

                    if !filteredPrimaryCategories.isEmpty && !filteredSecondaryCategories.isEmpty {
                        Rectangle()
                            .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.07))
                            .frame(height: 1)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                    }

                    ForEach(filteredSecondaryCategories) { category in
                        sidebarRow(for: category)
                    }

                    if filteredPrimaryCategories.isEmpty && filteredSecondaryCategories.isEmpty {
                        Text("No matching settings")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }

            Rectangle()
                .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.07))
                .frame(height: 1)
                .padding(.horizontal, 12)

            Button {
                viewModel.quitApp()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "power")
                        .font(.system(size: 12, weight: .medium))
                    Text("Quit TapticKeys")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
        }
        .ignoresSafeArea(.container, edges: .top)
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)

            TextField("Search settings…", text: $searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.06),
            in: Capsule()
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.08),
                    lineWidth: 0.75
                )
        )
    }

    private var appStatusHeader: some View {
        HStack(spacing: 10) {
            Image(nsImage: viewModel.appIcon)
                .resizable()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("TapticKeys")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusSummary.color)
                        .frame(width: 6, height: 6)
                    Text(statusSummary.text)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private func sidebarRow(for category: SettingsCategory) -> some View {
        let isSelected = (category == selectedCategory)
        return Button {
            navigate(to: category)
        } label: {
            HStack(spacing: 10) {
                SidebarIconBadge(symbolName: category.symbolName, colors: category.badgeColors)

                Text(category.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)

                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                isSelected
                    ? (colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.08))
                    : Color.clear,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Detail Pane

    private var detailPane: some View {
        VStack(spacing: 0) {
            // Top bar with Raycast-style back/forward Liquid Glass navigation pill.
            HStack(spacing: 12) {
                historyPill

                Text(selectedCategory.rawValue)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer()
            }
            .padding(.horizontal, SettingsStyle.contentHorizontalPadding)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 20) {
                    switch selectedCategory {
                    case .general:
                        GeneralSettingsView(viewModel: viewModel)
                    case .feel:
                        FeelSettingsView(viewModel: viewModel)
                    case .menuBar:
                        MenuBarSettingsView(viewModel: viewModel)
                    case .advanced:
                        AdvancedSettingsView(viewModel: viewModel)
                    case .about:
                        AboutSettingsView(viewModel: viewModel)
                    }
                }
                .padding(.horizontal, SettingsStyle.contentHorizontalPadding)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
    }

    private var historyPill: some View {
        HStack(spacing: 0) {
            Button {
                goBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(canGoBack ? .primary : .tertiary)
                    .frame(width: 28, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canGoBack)
            .accessibilityLabel("Back")

            Rectangle()
                .fill(Color.primary.opacity(0.12))
                .frame(width: 0.75, height: 14)

            Button {
                goForward()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(canGoForward ? .primary : .tertiary)
                    .frame(width: 28, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canGoForward)
            .accessibilityLabel("Forward")
        }
        .padding(.horizontal, 2)
        .adaptiveGlass(in: Capsule(), interactive: true)
    }

    // MARK: - Navigation History

    private func navigate(to category: SettingsCategory) {
        guard category != selectedCategory else { return }
        if historyIndex < history.count - 1 {
            history.removeSubrange((historyIndex + 1)...)
        }
        history.append(category)
        historyIndex = history.count - 1
        selectedCategory = category
    }

    private func goBack() {
        guard canGoBack else { return }
        historyIndex -= 1
        selectedCategory = history[historyIndex]
    }

    private func goForward() {
        guard canGoForward else { return }
        historyIndex += 1
        selectedCategory = history[historyIndex]
    }
}
