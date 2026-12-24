import SwiftUI

// MARK: - Chip

/// Android's `HydraChip`: a filter chip, white when selected, dark and bordered otherwise. Content,
/// not chrome, so it is never glass. Capsule-shaped on iOS.
///
/// Dropdown triggers ("Newest ▾") are chips too: put `HydraChipLabel` in a `Menu` label and give the
/// menu `.menuStyle(.button).buttonStyle(.hydraChip(isSelected:))`.
public struct HydraChip: View {
    private let label: HydraChipLabel
    private let isSelected: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        isSelected: Bool = false,
        systemImage: String? = nil,
        trailingSystemImage: String? = nil,
        count: Int? = nil,
        action: @escaping () -> Void
    ) {
        label = HydraChipLabel(title, isSelected: isSelected, systemImage: systemImage, trailingSystemImage: trailingSystemImage, count: count)
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button {
            HydraHaptics.toggle(on: !isSelected)
            action()
        } label: {
            label
        }
        .buttonStyle(.hydraChip(isSelected: isSelected))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The inside of a `HydraChip`: optional leading icon, title, count badge and trailing icon.
public struct HydraChipLabel: View {
    private let title: String
    private let isSelected: Bool
    private let systemImage: String?
    private let trailingSystemImage: String?
    private let count: Int?

    public init(_ title: String, isSelected: Bool = false, systemImage: String? = nil, trailingSystemImage: String? = nil, count: Int? = nil) {
        self.title = title
        self.isSelected = isSelected
        self.systemImage = systemImage
        self.trailingSystemImage = trailingSystemImage
        self.count = count
    }

    public var body: some View {
        let ink = isSelected ? HydraColors.background : HydraColors.muted
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage).imageScale(.small)
            }
            Text(title)
                .font(HydraFont.bodySmall.weight(isSelected ? .semibold : .medium))
                .lineLimit(1)
            if let count {
                CountBadge(count, fill: ink.opacity(0.12), ink: ink)
            }
            if let trailingSystemImage {
                Image(systemName: trailingSystemImage)
                    .imageScale(.small)
                    .foregroundStyle(isSelected ? HydraColors.background : HydraColors.secondary)
            }
        }
        .foregroundStyle(ink)
        .padding(.leading, systemImage == nil ? 14 : 12)
        .padding(.trailing, trailingSystemImage == nil ? 14 : 10)
    }
}

/// The chip's surface: `muted` fill when selected, `surfaceLow` with a hairline otherwise, 36 pt
/// tall (Dynamic Type grows it) inside a 44 pt hit area.
public struct HydraChipButtonStyle: ButtonStyle {
    let isSelected: Bool
    @ScaledMetric private var height: CGFloat = 36
    @ScaledMetric private var hitHeight: CGFloat = 44
    @Environment(\.isEnabled) private var isEnabled

    public init(isSelected: Bool) {
        self.isSelected = isSelected
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minHeight: height)
            .background {
                if isSelected {
                    Capsule().fill(HydraColors.muted)
                } else {
                    Capsule().fill(HydraColors.surfaceLow)
                        .strokeBorder(HydraColors.border, lineWidth: 1)
                }
            }
            .overlay {
                if configuration.isPressed { Capsule().fill(HydraColors.indicator) }
            }
            .opacity(isEnabled ? 1 : 0.5)
            .frame(minHeight: hitHeight)
            .contentShape(.rect)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == HydraChipButtonStyle {
    public static func hydraChip(isSelected: Bool = false) -> HydraChipButtonStyle {
        HydraChipButtonStyle(isSelected: isSelected)
    }
}

// MARK: - Tag

/// Small bordered label ("Action", "Metroidvania").
public struct HydraTag: View {
    private let text: String
    @ScaledMetric private var height: CGFloat = 20

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(HydraColors.body)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(minHeight: height)
            .overlay(RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous).strokeBorder(HydraColors.borderStrong, lineWidth: 1))
    }
}

// MARK: - Overlay pill

/// Translucent pill drawn over imagery (playtime, counters, likes). Sits on content, so it's a
/// dark scrim rather than glass.
public struct OverlayPill: View {
    private let text: String
    private let systemImage: String?
    @ScaledMetric private var height: CGFloat = 22

    public init(_ text: String, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).imageScale(.small)
            }
            Text(text).font(HydraFont.labelSmall).monospacedDigit()
        }
        .foregroundStyle(HydraColors.muted)
        .padding(.horizontal, 6)
        .frame(minHeight: height)
        .background(HydraColors.overlayPill, in: .hydraRounded(HydraRadius.small))
        .overlay(RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous).strokeBorder(HydraColors.borderStrong, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Status badge

/// Rounded status badge: `tone` tints the background at 18% and the text at full.
public struct StatusBadge: View {
    private let text: String
    private let tone: Color
    private let textColor: Color?
    private let systemImage: String?
    @ScaledMetric private var height: CGFloat = 18

    public init(_ text: String, tone: Color, textColor: Color? = nil, systemImage: String? = nil) {
        self.text = text
        self.tone = tone
        self.textColor = textColor
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 3) {
            if let systemImage {
                Image(systemName: systemImage).font(.caption2.weight(.semibold)).imageScale(.small)
            }
            Text(text).font(HydraFont.labelSmall)
        }
        .foregroundStyle(textColor ?? tone)
        .padding(.horizontal, 6)
        .frame(minHeight: height)
        .background(tone.opacity(0.18), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Count badge

/// Numeric count badge (friend requests, tab counts). Shows `count` as given: clamp it to
/// `CountBadge.max` first where Android does.
public struct CountBadge: View {
    /// Android's `CountBadgeMax`.
    public static let max = 99

    static let textSize: CGFloat = 11
    static let side: CGFloat = 18

    private let text: Text
    private let fill: Color
    private let ink: Color
    @ScaledMetric(relativeTo: .caption2) private var scaledTextSize: CGFloat = 11

    public init(_ count: Int, fill: Color = HydraColors.error, ink: Color = .white) {
        text = Text(count, format: .number)
        self.fill = fill
        self.ink = ink
    }

    public init(_ count: String, fill: Color = HydraColors.error, ink: Color = .white) {
        text = Text(verbatim: count)
        self.fill = fill
        self.ink = ink
    }

    public var body: some View {
        text
            .font(.system(size: Self.cappedTextSize(scaledTextSize), weight: .bold))
            .monospacedDigit()
            .foregroundStyle(ink)
            .padding(.horizontal, 5)
            .frame(minWidth: Self.side, minHeight: Self.side)
            .background(fill, in: Capsule())
    }

    static func cappedTextSize(_ scaled: CGFloat) -> CGFloat {
        min(scaled, textSize * AdaptiveLayout.largeTextScale)
    }
}

#Preview("Chips & badges") {
    VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 8) {
            HydraChip("All", isSelected: true, count: 12) {}
            HydraChip("Installed", count: 3) {}
            HydraChip("Recomps", systemImage: "display") {}
        }
        Menu {
            Button("Newest") {}
            Button("Oldest") {}
        } label: {
            HydraChipLabel("Newest", trailingSystemImage: "chevron.down")
        }
        .menuStyle(.button)
        .buttonStyle(.hydraChip())
        HStack(spacing: 8) {
            HydraTag("Action")
            HydraTag("Metroidvania")
        }
        HStack(spacing: 8) {
            OverlayPill("32 h", systemImage: "clock")
            StatusBadge("Rare", tone: HydraColors.rare, systemImage: "star.fill")
            StatusBadge("Online", tone: HydraColors.success, textColor: HydraColors.successText)
            CountBadge(4)
            CountBadge(CountBadge.max)
        }
        .padding(8)
        .background(PreviewArt())
    }
    .hydraPreviewBackground()
}
