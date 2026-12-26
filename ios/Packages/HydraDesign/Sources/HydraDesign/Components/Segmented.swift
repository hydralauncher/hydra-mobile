import SwiftUI

/// Android's `HydraSegmented`: the system segmented control, with an optional small title above
/// it ("Period", "Scope"). Segments show an SF Symbol and the label when `systemImage` returns one.
///
/// Android's `equalWidths: false` has no system equivalent; iOS sizes segments itself.
public struct HydraSegmented<Option: Hashable>: View {
    private let options: [Option]
    @Binding private var selection: Option
    private let title: String?
    private let label: (Option) -> String
    private let systemImage: (Option) -> String?

    public init(
        _ options: [Option],
        selection: Binding<Option>,
        title: String? = nil,
        label: @escaping (Option) -> String,
        systemImage: @escaping (Option) -> String? = { _ in nil }
    ) {
        self.options = options
        _selection = selection
        self.title = title
        self.label = label
        self.systemImage = systemImage
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title {
                Text(title)
                    .font(HydraFont.labelSmall)
                    .foregroundStyle(HydraColors.body)
                    .accessibilityHidden(true)
            }
            // A segment that changes the selection taps back.
            Picker(title ?? "", selection: Binding(get: { selection }, set: { next in
                if next != selection { HydraHaptics.tap() }
                selection = next
            })) {
                ForEach(options, id: \.self) { option in
                    if let image = systemImage(option) {
                        Label(label(option), systemImage: image).tag(option)
                    } else {
                        Text(label(option)).tag(option)
                    }
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }
}

extension HydraSegmented where Option: CaseIterable, Option.AllCases == [Option] {
    /// Every case of `Option`, in declaration order.
    public init(
        selection: Binding<Option>,
        title: String? = nil,
        label: @escaping (Option) -> String,
        systemImage: @escaping (Option) -> String? = { _ in nil }
    ) {
        self.init(Option.allCases, selection: selection, title: title, label: label, systemImage: systemImage)
    }
}

// MARK: - Side by side or stacked

/// Android's `SideBySideOrStacked`: children share one row in equal widths when every child's
/// ideal width fits its share, otherwise they stack full width ("Global · Friends" beside
/// "Week · All time" on wide phones, one above the other on narrow ones or at large text sizes).
public struct SideBySideOrStacked: Layout {
    public var spacing: CGFloat

    public init(spacing: CGFloat = 12) {
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width } + gaps(subviews)
        let arrangement = arrange(width: width, subviews: subviews)
        return CGSize(width: width, height: arrangement.height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arrangement = arrange(width: bounds.width, subviews: subviews)
        var x = bounds.minX
        var y = bounds.minY
        for (subview, height) in zip(subviews, arrangement.heights) {
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: arrangement.childWidth, height: height))
            if arrangement.sideBySide { x += arrangement.childWidth + spacing } else { y += height + spacing }
        }
    }

    private func gaps(_ subviews: Subviews) -> CGFloat {
        spacing * CGFloat(max(subviews.count - 1, 0))
    }

    private struct Arrangement {
        var sideBySide: Bool
        var childWidth: CGFloat
        var heights: [CGFloat]
        var height: CGFloat
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> Arrangement {
        let ideals = subviews.map { $0.sizeThatFits(.unspecified).width }
        let sideBySide = SideBySideOrStackedMath.fitsSideBySide(idealWidths: ideals, available: width, spacing: spacing)
        let childWidth = sideBySide ? SideBySideOrStackedMath.share(available: width, count: subviews.count, spacing: spacing) : width
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: childWidth, height: nil)).height }
        let height = sideBySide ? heights.max() ?? 0 : heights.reduce(0, +) + gaps(subviews)
        return Arrangement(sideBySide: sideBySide, childWidth: childWidth, heights: heights, height: height)
    }
}

/// The arithmetic behind `SideBySideOrStacked`.
public enum SideBySideOrStackedMath {
    /// Each child's width when `count` children share `available` with `spacing` between them.
    public static func share(available: CGFloat, count: Int, spacing: CGFloat) -> CGFloat {
        guard count > 0 else { return available }
        return max(available - spacing * CGFloat(count - 1), 0) / CGFloat(count)
    }

    public static func fitsSideBySide(idealWidths: [CGFloat], available: CGFloat, spacing: CGFloat) -> Bool {
        let share = share(available: available, count: idealWidths.count, spacing: spacing)
        return idealWidths.allSatisfy { $0 <= share }
    }
}

private enum PreviewPeriod: String, CaseIterable { case week = "Week", allTime = "All time" }
private enum PreviewScope: String, CaseIterable { case global = "Global", friends = "Friends" }

#Preview("Segmented") {
    @Previewable @State var period = PreviewPeriod.week
    @Previewable @State var scope = PreviewScope.global
    VStack(spacing: 24) {
        SideBySideOrStacked(spacing: 8) {
            HydraSegmented(selection: $scope, label: \.rawValue)
            HydraSegmented(selection: $period, label: \.rawValue)
        }
        HydraSegmented(selection: $period, title: "Period", label: \.rawValue)
        HydraSegmented(selection: $scope, label: \.rawValue) { $0 == .global ? "globe" : "person.2" }
    }
    .hydraPreviewBackground()
}
