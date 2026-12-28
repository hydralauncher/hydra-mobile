import SwiftUI
import HydraDesign
import HydraData

// Android's SortFilter.kt: the Sort & filter toolbar button and the sheet's building blocks.

/// Opens the Sort & filter sheet; a dot says a filter narrows the list. Place it in a
/// `ToolbarItem`, which gives it the bar's glass.
public struct SortFilterAction: View {
    private let active: Bool
    private let onClick: @MainActor () -> Void

    public init(active: Bool, onClick: @escaping @MainActor () -> Void) {
        self.active = active
        self.onClick = onClick
    }

    public var body: some View {
        Button(action: onClick) {
            Label {
                Text("Sort & filter", bundle: #bundle)
            } icon: {
                HydraIconImage(.sliders)
                    .overlay(alignment: .topTrailing) {
                        if active {
                            Circle()
                                .fill(HydraColors.muted)
                                .frame(width: 10, height: 10)
                                .overlay(Circle().strokeBorder(HydraColors.background, lineWidth: 2))
                                .offset(x: 5, y: -4)
                                .accessibilityHidden(true)
                        }
                    }
            }
        }
        .hydraIconButton(.plain)
        .accessibilityValue(active ? Text("Filters on", bundle: #bundle) : Text(verbatim: ""))
    }
}

/// A sheet's title row: title, an optional one-line subtitle, and a trailing control.
public struct SheetTitle<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let trailing: Trailing

    public init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(HydraFont.sheetTitle)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .frame(minHeight: 48)
        .padding(.leading, 24)
        .padding(.trailing, 16)
        .padding(.bottom, 12)
    }
}

/// A titled group of chips in a sort or filter sheet, with an optional action beside the title
/// and a footer under the chips: `SheetSection("Sort by") { chips } action: { … } footer: { … }`.
public struct SheetSection<Action: View, Footer: View, Chips: View>: View {
    private let title: String
    private let action: Action
    private let footer: Footer
    private let chips: Chips

    public init(
        _ title: String,
        @ViewBuilder chips: () -> Chips,
        @ViewBuilder action: () -> Action = { EmptyView() },
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self.title = title
        self.action = action()
        self.footer = footer()
        self.chips = chips()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                Overline(title).frame(maxWidth: .infinity, alignment: .leading)
                action
            }
            .frame(minHeight: 24)
            // Chips carry a 4 pt hit margin above and below, so lines sit 8 pt apart.
            FlowLayout(spacing: 8, lineSpacing: 0) { chips }
            footer
        }
    }
}

/// How a `SheetChip` reads to VoiceOver: one of a set (radio button) or on/off (checkbox).
public enum SheetChipRole: Sendable {
    case radioButton, checkbox
}

/// The sheet's option chip: white when selected, outlined otherwise, the same size either way.
/// `onLongClick` opens an option's own actions (a collection's, say).
public struct SheetChip: View {
    private let label: String
    private let selected: Bool
    private let onClick: @MainActor () -> Void
    private let spokenLabel: String?
    private let icon: HydraIcon?
    private let role: SheetChipRole
    private let onLongClick: (@MainActor () -> Void)?
    private let onLongClickLabel: String?

    public init(
        _ label: String,
        selected: Bool,
        onClick: @escaping @MainActor () -> Void,
        spokenLabel: String? = nil,
        icon: HydraIcon? = nil,
        role: SheetChipRole = .radioButton,
        onLongClick: (@MainActor () -> Void)? = nil,
        onLongClickLabel: String? = nil
    ) {
        self.label = label
        self.selected = selected
        self.onClick = onClick
        self.spokenLabel = spokenLabel
        self.icon = icon
        self.role = role
        self.onLongClick = onLongClick
        self.onLongClickLabel = onLongClickLabel
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        let content = selected ? HydraColors.background : HydraColors.body
        HStack(spacing: 6) {
            if let icon {
                HydraIconImage(icon, size: 16)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(selected ? content : HydraColors.secondary)
            }
            Text(label)
                .font(HydraFont.bodySmall.weight(.medium))
                .foregroundStyle(content)
                .lineLimit(1)
        }
        .padding(.leading, icon != nil ? 10 : 14)
        .padding(.trailing, 14)
        .frame(minHeight: 36)
        .background(selected ? HydraColors.muted : .clear, in: shape)
        .overlay(shape.strokeBorder(selected ? HydraColors.muted : HydraColors.borderStrong, lineWidth: 1))
        .padding(.vertical, 4)
        .combinedClickable(shape: shape, highlightInsets: EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0), onClick: { click() }, onLongClick: onLongClick, onLongClickLabel: onLongClickLabel)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel ?? label)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityAddTraits(role == .checkbox ? [.isToggle] : [])
        .hydraAnimation(HydraMotion.quick, value: selected)
    }

    private func click() {
        HydraHaptics.toggle(on: !selected)
        onClick()
    }
}

#Preview("Sort & filter") {
    @Previewable @State var sort = "Recently played"
    @Previewable @State var favorites = true
    let sorts = ["Recently played", "Playtime", "Name", "Achievements"]
    NavigationStack {
        VStack(alignment: .leading, spacing: 20) {
            SheetTitle("Sort & filter", subtitle: "4 games") {
                Button("Reset") {}.hydraButton(.text)
            }
            SheetSection("Sort by") {
                ForEach(sorts, id: \.self) { option in
                    SheetChip(option, selected: sort == option) { sort = option }
                }
            }
            .padding(.horizontal, 24)
            SheetSection("Show") {
                SheetChip("Favorites first", selected: favorites, onClick: { favorites.toggle() }, icon: .heart, role: .checkbox)
                SheetChip(FakeData.collections[0].name, selected: false, onClick: {}, icon: .folder, onLongClick: {}, onLongClickLabel: "Collection options")
            } footer: {
                Text("Long-press a collection for its options.").font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
            }
            .padding(.horizontal, 24)
            Spacer()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { SortFilterAction(active: true) {} }
        }
        .hydraUIPreview(padding: 0)
    }
}
