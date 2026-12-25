import SwiftUI

// MARK: - Custom iOS 26 Liquid Glass Icon Button (Shadow & Tone, Minimal Rim)

struct GlassIconButton: View {
    let systemImage: String
    let palette: AnimaPalette
    var active: Bool = false
    var accent: Color? = nil
    var size: CGFloat = 26
    var iconSize: CGFloat = 12
    var helpText: String = ""
    var disabled: Bool = false
    let action: () -> Void

    @State private var hovered: Bool = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: active ? .semibold : .medium))
                .foregroundStyle(
                    accent ?? (active ? palette.ink : (hovered ? palette.ink : palette.secondary))
                )
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(
                            active
                                ? palette.selected
                                : (hovered ? palette.hover : Color.clear)
                        )
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .onHover { hovered = $0 }
        .help(helpText)
    }
}

// MARK: - Custom iOS Liquid Glass Pill Button

struct GlassPillButton: View {
    var title: String? = nil
    var systemImage: String? = nil
    let palette: AnimaPalette
    var prominent: Bool = false
    var destructive: Bool = false
    var compact: Bool = false
    var disabled: Bool = false
    var loading: Bool = false
    var helpText: String = ""
    let action: () -> Void

    @State private var hovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if loading {
                    ProgressView().controlSize(.mini)
                } else if let icon = systemImage {
                    Image(systemName: icon)
                        .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                }
                if let title, !title.isEmpty {
                    Text(title)
                        .font(.system(size: compact ? 12.5 : 13.5, weight: prominent ? .semibold : .medium))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? 9 : 11)
            .padding(.vertical, compact ? 4.5 : 5.5)
            .background(background)
            .clipShape(Capsule())
            .shadow(
                color: Color.black.opacity(palette.isDark ? (prominent ? 0.32 : 0.16) : 0.08),
                radius: prominent ? 8 : 4,
                x: 0,
                y: 2
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled || loading)
        .opacity(disabled ? 0.4 : 1)
        .onHover { hovered = $0 }
        .help(helpText)
    }

    private var foreground: Color {
        if prominent { return palette.onSolid }
        if destructive { return palette.danger }
        return hovered ? palette.ink : palette.body
    }

    @ViewBuilder
    private var background: some View {
        if prominent {
            palette.solid.opacity(hovered ? 1.0 : 0.92)
        } else if destructive {
            palette.dangerSoft.opacity(hovered ? 1.0 : 0.85)
        } else {
            hovered ? palette.hover : palette.soft
        }
    }
}

// MARK: - Custom Liquid Glass Dropdown Picker

struct GlassOption<Value: Hashable>: Identifiable {
    let id: Value
    let label: String
    var subtitle: String? = nil
    var icon: String? = nil
}

struct GlassDropdown<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [GlassOption<Value>]
    let palette: AnimaPalette
    var icon: String? = nil
    var placeholder: String = "选择"
    var compact: Bool = false
    var maxWidth: CGFloat? = nil
    var popoverWidth: CGFloat = 210

    @State private var open: Bool = false
    @State private var hovered: Bool = false

    private var currentLabel: String {
        options.first(where: { $0.id == selection })?.label ?? placeholder
    }

    var body: some View {
        Button {
            open.toggle()
        } label: {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: compact ? 11.5 : 12.5))
                        .foregroundStyle(palette.secondary)
                }
                Text(currentLabel)
                    .font(.system(size: compact ? 12.5 : 13.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 2)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.muted)
            }
            .padding(.horizontal, compact ? 9 : 11)
            .padding(.vertical, compact ? 4.5 : 5.5)
            .frame(maxWidth: maxWidth)
            .background(hovered || open ? palette.hover : palette.soft)
            .clipShape(Capsule())
            .shadow(color: Color.black.opacity(palette.isDark ? 0.18 : 0.05), radius: 5, x: 0, y: 2)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .popover(isPresented: $open, arrowEdge: .bottom) {
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(options) { opt in
                        DropdownRowButton(
                            option: opt,
                            selected: opt.id == selection,
                            palette: palette
                        ) {
                            selection = opt.id
                            open = false
                        }
                    }
                }
                .padding(6)
            }
            .frame(width: popoverWidth)
            .frame(maxHeight: 280)
            .background(palette.isDark ? Color(red: 0.085, green: 0.095, blue: 0.13) : Color.white)
        }
    }
}

private struct DropdownRowButton<Value: Hashable>: View {
    let option: GlassOption<Value>
    let selected: Bool
    let palette: AnimaPalette
    let action: () -> Void

    @State private var hovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon = option.icon {
                    Image(systemName: icon)
                        .font(.system(size: 13))
                        .foregroundStyle(selected ? palette.solid : palette.secondary)
                        .frame(width: 14)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.label)
                        .font(.system(size: 13.5, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? palette.ink : palette.body)
                        .lineLimit(1)
                    if let sub = option.subtitle, !sub.isEmpty {
                        Text(sub)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.muted)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(palette.solid)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(selected ? palette.selected : (hovered ? palette.hover : Color.clear))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

// MARK: - Custom Liquid Glass Stepper

struct GlassStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let palette: AnimaPalette
    var suffix: String = ""

    var body: some View {
        HStack(spacing: 4) {
            Button {
                if value > range.lowerBound { value -= 1 }
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(value > range.lowerBound ? palette.secondary : palette.muted.opacity(0.4))
                    .frame(width: 18, height: 18)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            Text("\(value)\(suffix)")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.ink)
                .frame(minWidth: 20)

            Button {
                if value < range.upperBound { value += 1 }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(value < range.upperBound ? palette.secondary : palette.muted.opacity(0.4))
                    .frame(width: 18, height: 18)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2.5)
        .background(palette.soft)
        .clipShape(Capsule())
        .shadow(color: Color.black.opacity(palette.isDark ? 0.16 : 0.04), radius: 4, x: 0, y: 1.5)
    }
}

// MARK: - Custom Segmented Glass Switch (iOS 26 Floating Pill Style)

struct GlassSegmentedPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [GlassOption<Value>]
    let palette: AnimaPalette
    var showIcons: Bool = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { opt in
                let active = selection == opt.id
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        selection = opt.id
                    }
                } label: {
                    HStack(spacing: 4) {
                        if showIcons, let icon = opt.icon {
                            Image(systemName: icon)
                                .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                        }
                        Text(opt.label)
                            .font(.system(size: 13, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? palette.ink : palette.secondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 4.5)
                    .background(
                        Group {
                            if active {
                                Capsule()
                                    .fill(palette.isDark ? Color.white.opacity(0.14) : Color.white)
                                    .shadow(color: Color.black.opacity(palette.isDark ? 0.28 : 0.10), radius: 5, x: 0, y: 2)
                            }
                        }
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(palette.soft)
        .clipShape(Capsule())
        .shadow(color: Color.black.opacity(palette.isDark ? 0.22 : 0.05), radius: 8, x: 0, y: 2)
    }
}
