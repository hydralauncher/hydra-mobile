import SwiftUI
import UIKit

/// Where a page's scroll stands against the glass top bar floating over its hero (Android's
/// `HeroBarState`). Its fractions follow the scroll rather than flipping at a threshold, so a
/// title rises with the finger.
///
/// Track it on the scroll view, then read it in the hero and the toolbar:
///
/// ```swift
/// @State private var bar = HeroBarState()
/// ScrollView { hero.heroScrollFade(scrolled: bar.scrolled, fadeDistance: 220); … }
///     .trackHeroBar($bar)
///     .toolbar { ToolbarItem(placement: .principal) { Text(title).opacity(bar.title(top: headingTop)) } }
/// ```
///
/// iOS bars never fill on scroll (they stay glass, over a soft scroll edge), so Android's `fill`
/// only matters for things that should still react to the hero leaving, not for the bar itself.
public struct HeroBarState: Equatable, Sendable {
    /// Scroll over which a bar fills in before the hero's bottom edge reaches it.
    public static let barFillDistance: CGFloat = 48
    /// Scroll over which a title fades in as the page's own heading slides under the bar.
    public static let titleFadeDistance: CGFloat = 24
    /// Pull down over which a hero's logo and text fade out, leaving the artwork.
    public static let pullFadeDistance: CGFloat = 140

    /// How far the content has scrolled up from rest, in points.
    public var scrolled: CGFloat
    /// The bar's bottom edge in content coordinates at rest: 0 when the content starts below the
    /// bar (the default), the bar's height when the hero runs under it.
    public var barBottom: CGFloat

    public init(scrolled: CGFloat = 0, barBottom: CGFloat = 0) {
        self.scrolled = scrolled
        self.barBottom = barBottom
    }

    /// How far something `top` down the content has slid under the bar: 0 until its top edge
    /// meets the bar, 1 once it has gone `length` further.
    public func slidUnder(top: CGFloat, length: CGFloat) -> CGFloat {
        guard length > 0 else { return scrolled >= top - barBottom ? 1 : 0 }
        return min(max((scrolled - (top - barBottom)) / length, 0), 1)
    }

    /// 0…1 as the bottom of a hero `heroHeight` tall nears the bar.
    public func fill(heroHeight: CGFloat) -> CGFloat {
        slidUnder(top: heroHeight - Self.barFillDistance, length: Self.barFillDistance)
    }

    /// How far the page is pulled down past its top, in points: the space `heroStretch` fills.
    public var pull: CGFloat { max(-scrolled, 0) }

    /// 0…1 as the page is pulled down: what's on a `heroStretch` hero fades out with it.
    public var pulled: CGFloat { min(pull / Self.pullFadeDistance, 1) }

    /// The bar title's opacity: it fades in as the page's own heading, `top` down the content, slides under.
    public func title(top: CGFloat) -> CGFloat {
        slidUnder(top: top, length: Self.titleFadeDistance)
    }
}

extension View {
    /// Keeps `state` in step with this scroll view. `barBottom`: see `HeroBarState.barBottom`.
    ///
    /// `restInset` is the scroll view's top inset at rest, for pages with `.refreshable`: while one
    /// refreshes, its inset also makes room for the spinner, and the page is that far pulled down.
    public func trackHeroBar(_ state: Binding<HeroBarState>, barBottom: CGFloat = 0, restInset: CGFloat = 0) -> some View {
        onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + (restInset > 0 ? restInset : geometry.contentInsets.top)
        } action: { _, scrolled in
            state.wrappedValue = HeroBarState(scrolled: scrolled, barBottom: barBottom)
        }
    }

    /// Spotify-style hero artwork: it stays in place while the page scrolls over it and slowly
    /// fades into `color`, fully covered once the page has scrolled `fadeDistance` (usually where
    /// the hero slides under the bar). It's clipped to its own bounds, so what's left of it
    /// shrinks from the bottom; only the top is open, for `heroStretch`.
    ///
    /// `scrolled` is how far the hero has scrolled up (`HeroBarState.scrolled`). `parallax` is how
    /// much of that scroll the artwork cancels: 1 pins it, 0.5 moves it at half the page's speed.
    /// Reduce Motion drops the parallax and keeps the fade.
    public func heroScrollFade(scrolled: CGFloat, fadeDistance: CGFloat, color: Color = HydraColors.background, parallax: CGFloat = 1) -> some View {
        modifier(HeroScrollFade(scrolled: scrolled, fadeDistance: fadeDistance, color: color, parallax: parallax))
    }

    /// Spotify-style pull: dragging the page down past its top zooms the artwork from its bottom
    /// edge, so it keeps filling the screen up to the top instead of leaving a gap. `pull` is
    /// `HeroBarState.pull`. It's only a transform: the artwork isn't laid out again.
    ///
    /// For artwork that starts at the top of the screen, under the bar. Clip its container with
    /// `heroClipped()`, not `clipped()`, and add `heroRefreshSpinner` on pages with `.refreshable`.
    public func heroStretch(pull: CGFloat) -> some View {
        visualEffect { content, geometry in
            content.scaleEffect(HeroScrollMath.stretch(pull: pull, height: geometry.size.height), anchor: .bottom)
        }
    }

    /// Draws the page's pull-to-refresh spinner over its `heroStretch` hero: UIKit keeps it behind
    /// the content, where the artwork would cover it. Goes on the hero, inside the scroll view.
    public func heroRefreshSpinner(pull: CGFloat) -> some View {
        background { RefreshSpinnerRaiser(pull: pull).accessibilityHidden(true) }
    }

    /// `clipped()` with the top left open, where a pulled hero stretches.
    public func heroClipped() -> some View {
        clipShape(HeroClip())
    }
}

/// The bounds, and everything above them.
private struct HeroClip: Shape {
    /// Taller than any screen a pull could uncover.
    private static let above: CGFloat = 4000

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY - Self.above, width: rect.width, height: rect.height + Self.above))
    }
}

/// Keeps the refresh control of the scroll view it's in above the content, on a dark disc that
/// fades in with the pull: the spinner alone disappears on bright artwork.
private struct RefreshSpinnerRaiser: UIViewRepresentable {
    let pull: CGFloat

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.raise(pull: pull)
    }

    final class Probe: UIView {
        /// The room UIKit makes for the spinner, which sits in the middle of it.
        private static let spinnerRoom: CGFloat = 60
        private static let discSize: CGFloat = 40
        private static let discOpacity: CGFloat = 0.6

        private let disc = UIView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            disc.backgroundColor = UIColor(HydraColors.background).withAlphaComponent(Self.discOpacity)
            disc.layer.cornerRadius = Self.discSize / 2
            disc.isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            raise(pull: 0)
        }

        /// Looks the control up every time, in case SwiftUI replaced it.
        func raise(pull: CGFloat) {
            var view = superview
            while let current = view, !(current is UIScrollView) { view = current.superview }
            guard let control = (view as? UIScrollView)?.refreshControl else { return }
            control.layer.zPosition = 1
            control.tintColor = UIColor(HydraColors.muted)
            if disc.superview !== control { control.insertSubview(disc, at: 0) }
            disc.frame = CGRect(
                x: (control.bounds.width - Self.discSize) / 2, y: (Self.spinnerRoom - Self.discSize) / 2,
                width: Self.discSize, height: Self.discSize
            )
            disc.alpha = min(max(pull / Self.spinnerRoom, 0), 1)
        }
    }
}

/// The math behind `heroScrollFade` and `heroStretch`.
public enum HeroScrollMath {
    /// The scale, from the bottom edge, at which a hero `height` tall also covers `pull` above it.
    public static func stretch(pull: CGFloat, height: CGFloat) -> CGFloat {
        height > 0 ? 1 + max(pull, 0) / height : 1
    }

    /// How far to push the artwork down, and how much `color` covers it.
    public static func effect(scrolled: CGFloat, height: CGFloat, fadeDistance: CGFloat, parallax: CGFloat) -> (shift: CGFloat, fade: CGFloat) {
        let offset = min(max(scrolled, 0), max(height, 0))
        let fade = fadeDistance > 0 ? min(max(offset / fadeDistance, 0), 1) : (offset > 0 ? 1 : 0)
        return (offset * parallax, fade)
    }
}

private struct HeroScrollFade: ViewModifier {
    let scrolled: CGFloat
    let fadeDistance: CGFloat
    let color: Color
    let parallax: CGFloat

    @State private var height: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let effect = HeroScrollMath.effect(scrolled: scrolled, height: height, fadeDistance: fadeDistance, parallax: reduceMotion ? 0 : parallax)
        content
            .overlay { if effect.fade > 0 { color.opacity(effect.fade) } }
            .offset(y: effect.shift)
            .heroClipped()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
    }
}

#Preview("Hero scroll") {
    @Previewable @State var bar = HeroBarState()
    NavigationStack {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PreviewArt(top: Color(hex: 0x3F6F63), bottom: Color(hex: 0x0D2A33))
                    .frame(height: 320)
                    .heroStretch(pull: bar.pull)
                    .heroScrollFade(scrolled: bar.scrolled, fadeDistance: 240, parallax: 0.5)
                Text("Hollow Knight: Silksong")
                    .font(HydraFont.headline)
                    .padding(.horizontal, 16)
                ForEach(0..<20) { index in
                    Text("Row \(index)").padding(.horizontal, 16).foregroundStyle(HydraColors.body)
                }
            }
        }
        .trackHeroBar($bar)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(HydraColors.background)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Hollow Knight: Silksong").font(HydraFont.titleMedium).opacity(bar.title(top: 336))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
    .preferredColorScheme(.dark)
}
