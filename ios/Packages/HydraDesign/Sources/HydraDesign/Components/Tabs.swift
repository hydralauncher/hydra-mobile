import SwiftUI

/// One tab of a `HydraTabRow`. `count` adds a badge; `systemImage` trails the label on the
/// selected tab only (a sort direction arrow), turned by `iconRotation`.
public struct HydraTab: Hashable, Sendable {
    public var label: String
    public var count: Int?
    public var systemImage: String?
    public var iconRotation: Angle
    /// Overrides the spoken label, e.g. to add the sort direction.
    public var accessibilityLabel: String?

    public init(
        _ label: String,
        count: Int? = nil,
        systemImage: String? = nil,
        iconRotation: Angle = .zero,
        accessibilityLabel: String? = nil
    ) {
        self.label = label
        self.count = count
        self.systemImage = systemImage
        self.iconRotation = iconRotation
        self.accessibilityLabel = accessibilityLabel
    }

    /// What VoiceOver reads for the tab: "Unlocked 12".
    public var spokenLabel: String {
        if let accessibilityLabel { return accessibilityLabel }
        guard let count else { return label }
        return "\(label) \(count.formatted(.number))"
    }
}

/// Android's `HydraTabRow`, shaped for iOS:
///
/// - When the tabs fit side by side, none carries an icon or a count, and the text is at its default
///   size or smaller, it's the system segmented control ("Controls" artboard: "Rankings · By game ·
///   Your stats").
/// - Otherwise (`scrollable`, long labels, a count, a sort arrow, or larger text) it's a horizontally
///   scrolling row of capsule tabs: content, not glass. Re-tapping the selected capsule calls
///   `onSelect` again, which sort tabs use to flip direction, as on Android.
///
/// The segmented control's titles keep one size whatever the text size, while Android's tab labels
/// (`titleSmall`, in sp) grow with it; the capsules' labels grow too, so larger text gets them.
public struct HydraTabRow: View {
    private let tabs: [HydraTab]
    private let selectedIndex: Int
    private let scrollable: Bool
    private let fitContent: Bool
    private let onSelect: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(tabs: [HydraTab], selectedIndex: Int, scrollable: Bool = false, fitContent: Bool = false, onSelect: @escaping (Int) -> Void) {
        self.tabs = tabs
        self.selectedIndex = selectedIndex
        self.scrollable = scrollable
        self.fitContent = fitContent
        self.onSelect = onSelect
    }

    public var body: some View {
        if fitContent {
            FittedTabRow(tabs: tabs, selectedIndex: selectedIndex) { select($0) }
        } else if HydraTabRowLayout.prefersSegmented(tabs, scrollable: scrollable, typeSize: typeSize) {
            ViewThatFits(in: .horizontal) {
                segmented
                CapsuleTabRow(tabs: tabs, selectedIndex: selectedIndex) { select($0) }
            }
        } else {
            CapsuleTabRow(tabs: tabs, selectedIndex: selectedIndex) { select($0) }
        }
    }

    /// Taps on every press: picking the open tab again can act too, like flipping a sort direction.
    private func select(_ index: Int) {
        HydraHaptics.tap()
        onSelect(index)
    }

    private var segmented: some View {
        Picker("", selection: Binding(get: { selectedIndex }, set: { select($0) })) {
            ForEach(tabs.indices, id: \.self) { index in
                Text(tabs[index].label)
                    .accessibilityLabel(tabs[index].spokenLabel)
                    .tag(index)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

/// Which shape a `HydraTabRow` takes.
public enum HydraTabRowLayout {
    /// Segmented unless the row must scroll, a tab trails an icon (segments can't show both, and
    /// can't report a re-tap) or a tab has a count (segments can't draw its badge).
    public static func prefersSegmented(_ tabs: [HydraTab], scrollable: Bool) -> Bool {
        !scrollable && !tabs.isEmpty && tabs.allSatisfy { $0.systemImage == nil && $0.count == nil }
    }

    /// `prefersSegmented(_:scrollable:)` at a text size: the segmented control's titles don't grow,
    /// so at the accessibility sizes the capsules, whose labels do, take over. Up to the largest
    /// standard size the fixed titles still read well, and the native control stays.
    public static func prefersSegmented(_ tabs: [HydraTab], scrollable: Bool, typeSize: DynamicTypeSize) -> Bool {
        typeSize <= segmentedLargestSize && prefersSegmented(tabs, scrollable: scrollable)
    }

    /// The largest standard text size: the largest the segmented control is used at.
    public static let segmentedLargestSize = DynamicTypeSize.xxxLarge
}

private struct CapsuleTabRow: View {
    let tabs: [HydraTab]
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(tabs.indices, id: \.self) { index in
                        CapsuleTab(tab: tabs[index], isSelected: index == selectedIndex, pillID: index, selection: selection) {
                            onSelect(index)
                        }
                        .id(index)
                    }
                }
                .background {
                    Capsule()
                        .fill(HydraColors.muted)
                        .matchedGeometryEffect(id: selectedIndex, in: selection, isSource: false)
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .scrollEdgeEffectHidden(true, for: .top)
            .onAppear { proxy.scrollTo(selectedIndex, anchor: .center) }
            .onChange(of: selectedIndex) { _, index in
                withAnimation(HydraMotion.animation(HydraMotion.quick, reduceMotion: reduceMotion)) {
                    proxy.scrollTo(index, anchor: .center)
                }
            }
        }
        .animation(HydraMotion.animation(HydraMotion.quick, reduceMotion: reduceMotion), value: selectedIndex)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

private struct FittedTabRow: View {
    let tabs: [HydraTab]
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    @ScaledMetric private var height: CGFloat = 48
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(tabs.indices, id: \.self) { index in
                            FittedTab(tab: tabs[index], isSelected: index == selectedIndex) { onSelect(index) }
                                .id(index)
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: height)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onChange(of: selectedIndex) { _, index in
                    withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                        proxy.scrollTo(index, anchor: .center)
                    }
                }
            }
            HydraDivider(color: HydraColors.border)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

private struct FittedTab: View {
    let tab: HydraTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let ink = isSelected ? HydraColors.muted : HydraColors.secondary
        Button(action: action) {
            HStack(spacing: 6) {
                Text(tab.label)
                    .font(HydraFont.titleSmall.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                if let count = tab.count {
                    CountBadge(count, fill: HydraColors.badgeFill, ink: ink)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if isSelected { Rectangle().fill(HydraColors.muted).frame(height: 2) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.spokenLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CapsuleTab: View {
    let tab: HydraTab
    let isSelected: Bool
    let pillID: Int
    let selection: Namespace.ID
    let action: () -> Void

    @ScaledMetric private var height: CGFloat = 36
    @ScaledMetric private var hitHeight: CGFloat = 44

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(tab.label)
                    .font(HydraFont.titleSmall.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                if let count = tab.count {
                    CountBadge(
                        count,
                        fill: isSelected ? HydraColors.background.opacity(0.12) : HydraColors.badgeFill,
                        ink: isSelected ? HydraColors.background : HydraColors.secondary
                    )
                }
                if isSelected, let systemImage = tab.systemImage {
                    Image(systemName: systemImage)
                        .imageScale(.small)
                        .rotationEffect(tab.iconRotation)
                        .hydraAnimation(HydraMotion.quick, value: tab.iconRotation)
                }
            }
            .foregroundStyle(isSelected ? HydraColors.background : HydraColors.body)
            .padding(.horizontal, 14)
            .frame(minHeight: height)
            .background {
                Capsule()
                    .strokeBorder(HydraColors.border, lineWidth: 1)
                    .opacity(isSelected ? 0 : 1)
            }
            .matchedGeometryEffect(id: pillID, in: selection)
            .frame(minHeight: hitHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.spokenLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("Tabs") {
    @Previewable @State var filter = 0
    @Previewable @State var sort = 1
    @Previewable @State var ascending = false
    VStack(spacing: 24) {
        HydraTabRow(
            tabs: [HydraTab("All", count: 64), HydraTab("Unlocked", count: 12), HydraTab("Locked", count: 52)],
            selectedIndex: filter
        ) { filter = $0 }
        HydraTabRow(
            tabs: [
                HydraTab("Most voted"),
                HydraTab("Newest", systemImage: "arrow.down", iconRotation: .degrees(ascending ? 180 : 0)),
                HydraTab("Highest score", systemImage: "arrow.down"),
            ],
            selectedIndex: sort
        ) { index in
            if index == sort { ascending.toggle() } else { sort = index }
        }
        HydraTabRow(
            tabs: [HydraTab("Library"), HydraTab("Reviews", count: 8), HydraTab("Gallery", count: 31)],
            selectedIndex: 0,
            scrollable: true
        ) { _ in }
        HydraTabRow(
            tabs: [HydraTab("Library"), HydraTab("Reviews", count: 16), HydraTab("Gallery", count: 110)],
            selectedIndex: 2,
            fitContent: true
        ) { _ in }
    }
    .hydraPreviewBackground()
}
