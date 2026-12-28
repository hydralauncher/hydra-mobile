import SwiftUI

// Android's Layout.kt. `HydraTopAppBar` has no component here: iOS top bars are
// `.navigationTitle` + `.navigationSubtitle` + `.toolbar`, glass by default, and never fill on
// scroll (`.scrollEdgeEffectStyle(.soft, for: .top)`). `HydraTitleView` covers the overline and
// leading-avatar variants. `NetworkImage` became `RemoteImage`; `HydraBottomSheet` became `hydraSheet`.

// MARK: - Headers

/// Section title row with an optional count and trailing action, at least 48 pt tall.
public struct SectionHeader<Action: View>: View {
    private let title: String
    private let count: String?
    private let detail: String?
    private let action: Action?

    public init(_ title: String, count: String? = nil, detail: String? = nil, @ViewBuilder action: () -> Action) {
        self.title = title
        self.count = count
        self.detail = detail
        self.action = action()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            HStack(spacing: 8) {
                Text(title)
                    .font(HydraFont.titleMedium)
                    .foregroundStyle(HydraColors.muted)
                if let count { CountBadge(count, fill: HydraColors.indicator, ink: HydraColors.body) }
                if let detail {
                    Text(detail)
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            action
        }
        .frame(minHeight: 48)
        .padding(.leading, 16)
        .padding(.trailing, Action.self == EmptyView.self ? 16 : 8)
    }
}

extension SectionHeader where Action == EmptyView {
    public init(_ title: String, count: String? = nil, detail: String? = nil) {
        self.title = title
        self.count = count
        self.detail = detail
        action = nil
    }
}

/// Uppercase overline ("ONLINE · 3").
public struct Overline: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .textCase(.uppercase)
            .font(HydraFont.overline)
            .tracking(HydraFont.Tracking.overline)
            .foregroundStyle(HydraColors.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Expandable list header: the whole row toggles, the chevron shows the state, `leading` holds a
/// status dot and `badge` a count.
public struct ExpandableSectionHeader<Leading: View, Badge: View>: View {
    private let title: String
    private let isExpanded: Bool
    private let onToggle: () -> Void
    private let leading: Leading
    private let badge: Badge

    public init(
        _ title: String,
        isExpanded: Bool,
        onToggle: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder badge: () -> Badge = { EmptyView() }
    ) {
        self.title = title
        self.isExpanded = isExpanded
        self.onToggle = onToggle
        self.leading = leading()
        self.badge = badge()
    }

    public var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                leading
                Text(title)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                badge
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.secondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .hydraAnimation(HydraMotion.quick, value: isExpanded)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(HydraRowButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint(isExpanded ? String(localized: "Collapse", bundle: #bundle) : String(localized: "Expand", bundle: #bundle))
    }
}

/// Status dot used next to section titles.
public struct StatusDot: View {
    private let color: Color
    @ScaledMetric private var side: CGFloat = 8

    public init(_ color: Color) {
        self.color = color
    }

    public var body: some View {
        Circle().fill(color).frame(width: side, height: side).accessibilityHidden(true)
    }
}

// MARK: - Cards

/// Bordered card on `surfaceLow`. With `action` the whole card is one button; `accessibilityHint`
/// says what a tap does ("Open review"), Android's `onClickLabel`.
public struct HydraCard<Content: View>: View {
    private let padding: EdgeInsets
    private let action: (() -> Void)?
    private let accessibilityHint: String?
    private let content: Content

    public init(
        padding: EdgeInsets = EdgeInsets(),
        action: (() -> Void)? = nil,
        accessibilityHint: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.action = action
        self.accessibilityHint = accessibilityHint
        self.content = content()
    }

    public init(
        padding: CGFloat,
        action: (() -> Void)? = nil,
        accessibilityHint: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(padding: EdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding), action: action, accessibilityHint: accessibilityHint, content: content)
    }

    public var body: some View {
        if let action {
            Button(action: action) { surface }
                .buttonStyle(HydraCardButtonStyle())
                .accessibilityHint(accessibilityHint.map { Text($0) } ?? Text(verbatim: ""))
        } else {
            surface
        }
    }

    private var surface: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .background(HydraColors.surfaceLow, in: .hydraRounded(HydraRadius.card))
            .overlay(RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous).strokeBorder(HydraColors.border, lineWidth: 1))
            .clipShape(.hydraRounded(HydraRadius.card))
            .contentShape(.hydraRounded(HydraRadius.card))
    }
}

/// Cards and rows highlight like grouped list rows while pressed.
struct HydraCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous).fill(HydraColors.indicator)
                }
            }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Full-width rows (sheet actions, expandable headers) highlight while pressed.
struct HydraRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? HydraColors.indicator : .clear)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// One cell of a `StatsCard`.
public struct StatItem: Hashable, Sendable {
    public var label: String
    public var value: String
    public var systemImage: String?

    public init(label: String, value: String, systemImage: String? = nil) {
        self.label = label
        self.value = value
        self.systemImage = systemImage
    }
}

/// Three-up stats card (Games · Playtime · Friends, Downloads · Players · Rating). With
/// `onItemTap` each cell is a button.
public struct StatsCard: View {
    private let items: [StatItem]
    private let onItemTap: ((Int) -> Void)?

    public init(_ items: [StatItem], onItemTap: ((Int) -> Void)? = nil) {
        self.items = items
        self.onItemTap = onItemTap
    }

    public var body: some View {
        HydraCard {
            HStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { index in
                    if index > 0 { HydraVerticalDivider() }
                    cell(index)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func cell(_ index: Int) -> some View {
        let item = items[index]
        let content = VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let systemImage = item.systemImage {
                    Image(systemName: systemImage).imageScale(.small).foregroundStyle(HydraColors.secondary)
                }
                Text(item.label)
                    .font(.caption)
                    .foregroundStyle(HydraColors.secondary)
                    .lineLimit(1)
            }
            Text(item.value)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)

        if let onItemTap {
            Button { onItemTap(index) } label: { content }
                .buttonStyle(HydraRowButtonStyle())
        } else {
            content
        }
    }
}

// MARK: - Dividers

public struct HydraDivider: View {
    private let color: Color

    public init(color: Color = HydraColors.divider) {
        self.color = color
    }

    public var body: some View {
        Rectangle().fill(color).frame(height: 1).frame(maxWidth: .infinity).accessibilityHidden(true)
    }
}

public struct HydraVerticalDivider: View {
    private let color: Color

    public init(color: Color = HydraColors.divider) {
        self.color = color
    }

    public var body: some View {
        Rectangle().fill(color).frame(width: 1).frame(maxHeight: .infinity).accessibilityHidden(true)
    }
}

// MARK: - Progress

/// Thin progress track (achievements, HowLongToBeat): a `ProgressView`, so VoiceOver reads the
/// percentage, drawn as Hydra's capsule bar.
public struct HydraProgressBar: View {
    private let progress: Double
    private let height: CGFloat
    private let color: Color
    private let trackColor: Color

    public init(_ progress: Double, height: CGFloat = 4, color: Color = HydraColors.muted, trackColor: Color = HydraColors.track) {
        self.progress = progress
        self.height = height
        self.color = color
        self.trackColor = trackColor
    }

    public var body: some View {
        ProgressView(value: min(max(progress, 0), 1))
            .progressViewStyle(HydraProgressStyle(height: height, color: color, trackColor: trackColor))
    }
}

/// The capsule bar behind `HydraProgressBar`, for any `ProgressView`.
public struct HydraProgressStyle: ProgressViewStyle {
    public var height: CGFloat
    public var color: Color
    public var trackColor: Color

    public init(height: CGFloat = 4, color: Color = HydraColors.muted, trackColor: Color = HydraColors.track) {
        self.height = height
        self.color = color
        self.trackColor = trackColor
    }

    public func makeBody(configuration: Configuration) -> some View {
        let fraction = min(max(configuration.fractionCompleted ?? 0, 0), 1)
        Capsule()
            .fill(trackColor)
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Rectangle().fill(color).frame(width: proxy.size.width * fraction)
                }
            }
            .clipShape(Capsule())
    }
}

// MARK: - Empty state

/// Icon + title + message, optional action; used for empty and error states. Built on
/// `ContentUnavailableView` so it reads and scales like the system's.
public struct EmptyState<Actions: View>: View {
    private let icon: HydraIcon
    private let title: String
    private let message: String
    private let actions: Actions

    public init(icon: HydraIcon, title: String, message: String, @ViewBuilder actions: () -> Actions) {
        self.icon = icon
        self.title = title
        self.message = message
        self.actions = actions()
    }

    public var body: some View {
        ContentUnavailableView {
            Label {
                Text(title).font(HydraFont.titleMedium).foregroundStyle(HydraColors.muted)
            } icon: {
                HydraIconImage(icon, size: 32, relativeTo: .title).foregroundStyle(HydraColors.secondary)
            }
        } description: {
            Text(message).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
        } actions: {
            actions
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 24)
    }
}

extension EmptyState where Actions == EmptyView {
    public init(icon: HydraIcon, title: String, message: String) {
        self.init(icon: icon, title: title, message: message) { EmptyView() }
    }
}

// MARK: - Sheets

/// A 56 pt action row for sheets; `destructive` paints it in the error colour.
public struct SheetActionItem<Trailing: View>: View {
    private let systemImage: String
    private let label: String
    private let destructive: Bool
    private let action: () -> Void
    private let trailing: Trailing

    public init(
        _ label: String,
        systemImage: String,
        destructive: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.systemImage = systemImage
        self.label = label
        self.destructive = destructive
        self.action = action
        self.trailing = trailing()
    }

    public var body: some View {
        Button(role: destructive ? .destructive : nil, action: action) {
            HStack(spacing: 16) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .frame(width: 28)
                    .foregroundStyle(destructive ? HydraColors.errorText : HydraColors.body)
                Text(label)
                    .font(HydraFont.bodyLarge)
                    .foregroundStyle(destructive ? HydraColors.errorText : HydraColors.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .padding(.horizontal, 24)
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(HydraRowButtonStyle())
    }
}

extension View {
    /// Android's `HydraBottomSheet` (skip partially expanded): a system sheet, floating glass at
    /// medium and edge to edge at large ("Sheets" artboard), with the drag indicator.
    public func hydraSheet<SheetContent: View>(
        isPresented: Binding<Bool>,
        detents: Set<PresentationDetent> = [.medium, .large],
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> SheetContent
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content()
                .presentationDetents(detents)
                .presentationDragIndicator(.visible)
        }
    }

    public func fittedSheet() -> some View {
        fittedSheet(header: { EmptyView() })
    }

    public func fittedSheet<Header: View, Footer: View>(
        maxContentHeight: CGFloat = .infinity,
        @ViewBuilder header: () -> Header,
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) -> some View {
        modifier(FittedSheet(header: header(), footer: footer(), maxContent: maxContentHeight))
    }

    public func fittedSheetPage<Header: View>(
        onHeightChange: @escaping (CGFloat?) -> Void,
        @ViewBuilder header: () -> Header
    ) -> some View {
        modifier(FittedSheetPage(header: header(), footer: EmptyView(), maxContent: .infinity, onHeightChange: onHeightChange))
    }

    public func sheetHeight(_ height: CGFloat?) -> some View {
        presentationDetents(height.map { [.height($0)] } ?? [.medium])
            .presentationDragIndicator(.visible)
    }

    /// `hydraSheet` for an optional item.
    public func hydraSheet<Item: Identifiable, SheetContent: View>(
        item: Binding<Item?>,
        detents: Set<PresentationDetent> = [.medium, .large],
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> SheetContent
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { item in
            content(item)
                .presentationDetents(detents)
                .presentationDragIndicator(.visible)
        }
    }
}

public let sheetHandleArea: CGFloat = 48

struct FittedSheet<Header: View, Footer: View>: ViewModifier {
    let header: Header
    let footer: Footer
    let maxContent: CGFloat
    @State private var height: CGFloat?

    func body(content: Content) -> some View {
        content
            .modifier(FittedSheetPage(header: header, footer: footer, maxContent: maxContent) { height = $0 })
            .sheetHeight(height)
    }
}

private struct FittedSheetPage<Header: View, Footer: View>: ViewModifier {
    let header: Header
    let footer: Footer
    let onHeightChange: (CGFloat?) -> Void
    @State private var parts: FittedSheetParts

    init(header: Header, footer: Footer, maxContent: CGFloat, onHeightChange: @escaping (CGFloat?) -> Void) {
        self.header = header
        self.footer = footer
        self.onHeightChange = onHeightChange
        _parts = State(initialValue: FittedSheetParts(maxContent: maxContent))
    }

    func body(content: Content) -> some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { parts.content = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) { header }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, sheetHandleArea)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { parts.header = $0 }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) { footer }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { parts.footer = $0 }
        }
        .onChange(of: parts.height) { onHeightChange($1) }
    }
}

struct FittedSheetParts: Equatable {
    var maxContent: CGFloat = .infinity
    var header: CGFloat = 0
    var content: CGFloat?
    var footer: CGFloat = 0

    var height: CGFloat? {
        content.map { (header + min($0, maxContent) + footer).rounded(.up) }
    }
}

// MARK: - Top bar title

/// The title of `HydraTopAppBar` for the variants `.navigationTitle` can't draw: an overline
/// above the title, or a leading view (avatar) beside it. Place it in
/// `ToolbarItem(placement: .principal)`; plain titles and subtitles should stay
/// `.navigationTitle` / `.navigationSubtitle`.
public struct HydraTitleView<Leading: View>: View {
    private let title: String
    private let subtitle: String?
    private let overline: String?
    private let leading: Leading

    public init(_ title: String, subtitle: String? = nil, overline: String? = nil, @ViewBuilder leading: () -> Leading = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.overline = overline
        self.leading = leading()
    }

    public var body: some View {
        HStack(spacing: 10) {
            leading
            VStack(alignment: .leading, spacing: 0) {
                if let overline { Overline(overline).lineLimit(1) }
                Text(title)
                    .font(HydraFont.titleMedium)
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(HydraFont.labelMedium)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview("Layout") {
    @Previewable @State var expanded = true
    ScrollView {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Recently played", count: "12") {
                Button("See all", systemImage: "chevron.right") {}.labelStyle(.trailingIcon).hydraButton(.text)
            }
            Overline("Online · 3").padding(.horizontal, 16)
            ExpandableSectionHeader("Online", isExpanded: expanded, onToggle: { expanded.toggle() }) {
                StatusDot(HydraColors.success)
            } badge: {
                CountBadge(3, fill: HydraColors.badgeFill, ink: HydraColors.secondary)
            }
            StatsCard([
                StatItem(label: "Games", value: "934", systemImage: "gamecontroller"),
                StatItem(label: "Playtime", value: "1,204 h", systemImage: "clock"),
                StatItem(label: "Friends", value: "48", systemImage: "person.2"),
            ])
            .padding(.horizontal, 16)
            HydraCard(padding: 16, action: {}, accessibilityHint: "Open review") {
                Text("A tappable card").foregroundStyle(HydraColors.muted)
            }
            .padding(.horizontal, 16)
            HydraProgressBar(0.62).padding(.horizontal, 16)
            HydraDivider()
            EmptyState(icon: .wifiOff, title: "No connection", message: "You're offline. Try again once you're connected.") {
                Button("Retry") {}.hydraButton(.primary, size: .regular)
            }
            SheetActionItem("Share", systemImage: "square.and.arrow.up") {}
            SheetActionItem("Remove from library", systemImage: "trash", destructive: true) {}
            HydraTitleView("Hades II", subtitle: "Achievements", overline: "Supergiant Games")
                .padding(.horizontal, 16)
        }
    }
    .hydraPreviewBackground()
}
