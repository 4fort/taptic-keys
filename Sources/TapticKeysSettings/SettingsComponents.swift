import SwiftUI

/// Shared visual constants matching Raycast's crisp dark/light macOS Settings aesthetic.
enum SettingsStyle {
    static let sidebarWidth: CGFloat = 216
    static let cardCornerRadius: CGFloat = 12
    static let controlCornerRadius: CGFloat = 8
    static let rowHorizontalPadding: CGFloat = 16
    static let rowVerticalPadding: CGFloat = 13
    static let contentHorizontalPadding: CGFloat = 24
}

/// Applies macOS 26+ Liquid Glass when available, falling back to crisp translucent material on macOS 13–15.
struct AdaptiveGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let isInteractive: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            if isInteractive {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )
        }
    }
}

extension View {
    /// Applies Liquid Glass on macOS 26+ or a backwards-compatible material + hairline border on macOS 13–15.
    func adaptiveGlass<S: InsettableShape>(in shape: S, interactive: Bool = false) -> some View {
        modifier(AdaptiveGlassModifier(shape: shape, isInteractive: interactive))
    }

    /// Disables and visually dims a settings block when Accessibility permission has not been granted.
    func requiresAccessibilityPermission(_ hasPermission: Bool) -> some View {
        self
            .disabled(!hasPermission)
            .opacity(hasPermission ? 1.0 : 0.45)
    }
}

/// Compact banner shown on locked tabs when Accessibility permission is missing.
struct PermissionRequiredBanner: View {
    let onGrantPermission: () -> Void

    var body: some View {
        SettingsSection {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.orange)
                    .frame(width: 28, height: 28)
                    .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Accessibility Permission Required")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)

                    Text("Grant permission in System Settings to unlock TapticKeys controls.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                SettingsPillButton("Grant Permission…", systemImage: "lock.open", action: onGrantPermission)
            }
            .padding(.horizontal, SettingsStyle.rowHorizontalPadding)
            .padding(.vertical, 12)
        }
    }
}

/// Native macOS translucent sidebar material view (`NSVisualEffectView`) compatible back to macOS 13.
struct SidebarMaterialBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Rounded square icon badge used next to sidebar rows, modeled after Raycast Settings.
struct SidebarIconBadge: View {
    let symbolName: String
    let colors: [Color]

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(
                LinearGradient(
                    colors: colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 22, height: 22)
            .overlay(
                Image(systemName: symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
            )
    }
}

/// Raycast-style grouped section container with optional title and subtle elevated card surface.
struct SettingsSection<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String?
    @ViewBuilder let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    private var cardFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.045)
            : Color(nsColor: .controlBackgroundColor)
    }

    private var cardBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.08)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }

            VStack(spacing: 0) {
                content
            }
            .background(cardFill, in: RoundedRectangle(cornerRadius: SettingsStyle.cardCornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: SettingsStyle.cardCornerRadius)
                    .strokeBorder(cardBorder, lineWidth: 0.75)
            )
        }
    }
}

/// Hairline divider placed between rows inside a `SettingsSection` or sidebar groups.
struct SettingsDivider: View {
    @Environment(\.colorScheme) private var colorScheme
    let inset: CGFloat

    init(inset: CGFloat = SettingsStyle.rowHorizontalPadding) {
        self.inset = inset
    }

    var body: some View {
        Rectangle()
            .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.07))
            .frame(height: 0.75)
            .padding(.horizontal, inset)
    }
}

/// Standard spacious horizontal setting row with title, optional subtitle, and trailing control.
struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder let control: Control

    init(_ title: String, subtitle: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.subtitle = subtitle
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.primary)

                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 12)

            control
        }
        .padding(.horizontal, SettingsStyle.rowHorizontalPadding)
        .padding(.vertical, SettingsStyle.rowVerticalPadding)
    }
}

/// Standard setting row paired with a compact trailing switch toggle.
struct SettingsToggleRow: View {
    let title: String
    let subtitle: String?
    @Binding var isOn: Bool

    init(_ title: String, subtitle: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.subtitle = subtitle
        self._isOn = isOn
    }

    var body: some View {
        SettingsRow(title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

/// Subtle informational footnote displayed beneath a `SettingsSection`.
struct SettingsFootnote: View {
    let text: String
    let systemImage: String

    init(_ text: String, systemImage: String = "info.circle") {
        self.text = text
        self.systemImage = systemImage
    }

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }
}

/// Raycast-style subtle rounded button for inline settings actions (`Test`, `Grant Permission…`, etc.).
struct SettingsPillButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let systemImage: String?
    let action: () -> Void

    init(_ title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11.5, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.06),
                in: RoundedRectangle(cornerRadius: SettingsStyle.controlCornerRadius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SettingsStyle.controlCornerRadius)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.09),
                        lineWidth: 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

/// Raycast-style inline dropdown menu showing the selected label and a sleek chevron (`Pebble ⌄`).
struct SettingsInlineMenu<T: Hashable>: View {
    let options: [T]
    let selection: T
    let label: (T) -> String
    let icon: ((T) -> String)?
    let onSelect: (T) -> Void

    init(
        options: [T],
        selection: T,
        label: @escaping (T) -> String,
        icon: ((T) -> String)? = nil,
        onSelect: @escaping (T) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.label = label
        self.icon = icon
        self.onSelect = onSelect
    }

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    onSelect(option)
                } label: {
                    if option == selection {
                        Label(label(option), systemImage: "checkmark")
                    } else {
                        Text(label(option))
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon(selection))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Text(label(selection))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}

/// Raycast-style horizontal pill selector (similar to Raycast's `Aa  Aa  Aa` Interface Size control).
struct SettingsOptionStrip<T: Hashable>: View {
    @Environment(\.colorScheme) private var colorScheme
    let options: [T]
    @Binding var selection: T
    let title: (T) -> String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let isSelected = (option == selection)
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            isSelected
                                ? (colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.09))
                                : Color.clear,
                            in: RoundedRectangle(cornerRadius: 7)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.04),
            in: RoundedRectangle(cornerRadius: 9)
        )
    }
}
