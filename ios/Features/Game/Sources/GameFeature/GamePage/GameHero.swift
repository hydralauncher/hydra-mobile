import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// The hero artwork under the transparent bar: it stays put and fades as the page scrolls over it,
/// zooms to fill the space when the page is pulled down, melts into the background at the bottom,
/// and carries the logo (which fades as it slides under the bar, and as a pull shows the artwork off).
struct GameHero<Bookmark: View>: View {
    let game: Game
    let bar: HeroBarState
    let onLogoError: @MainActor () -> Void
    @ViewBuilder let bookmark: Bookmark

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ZStack {
                ZStack {
                    RemoteImage(game.heroUrl, alignment: .gamePageArtwork, placeholderColor: HydraColors.surfaceLow)
                    // Keeps the status bar and the bar's buttons readable on bright artwork.
                    LinearGradient(stops: [.init(color: Color(hex: 0x151515, opacity: 0.55), location: 0), .init(color: .clear, location: 0.3)], startPoint: .top, endPoint: .bottom)
                }
                .heroStretch(pull: bar.pull)
                // Stays in the screen's corner at its own size.
                bookmark.offset(y: -bar.pull)
            }
            .heroScrollFade(scrolled: bar.scrolled, fadeDistance: GameLayout.heroCollapse)
            LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: HydraColors.background, location: 1)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            if let logoUrl = game.logoUrl {
                RemoteImage(logoUrl, accessibilityLabel: game.title, contentMode: .fit, alignment: .bottomLeading) {
                    Color.clear
                } failure: {
                    Color.clear.onAppear(perform: onLogoError)
                }
                .frame(width: 200, height: GameLayout.heroLogoHeight, alignment: .bottomLeading)
                .padding(.leading, 16)
                .padding(.bottom, 8)
                .opacity(1 - bar.slidUnder(top: GameLayout.heroLogoTop, length: GameLayout.heroLogoHeight))
                .opacity(1 - bar.pulled)
                .accessibilityAddTraits(.isHeader)
            }
        }
        .frame(height: GameLayout.heroHeight)
        .frame(maxWidth: .infinity)
        .heroClipped()
    }
}

/// Classics have box art, not wide artwork: a blurred cover fills the hero, with the cover, the
/// title and the console badge on top. Unlike `GameHero`'s logo, those stay through a pull down:
/// without them there's only blur to see.
struct ClassicsHero<Bookmark: View>: View {
    let game: Game
    let bar: HeroBarState
    /// While the cover viewer holds the art, so it's never in two places.
    var coverHidden = false
    var onCoverTap: (@MainActor () -> Void)?
    var onCoverFrame: (@MainActor (CGRect) -> Void)?
    @ViewBuilder let bookmark: Bookmark

    var body: some View {
        ZStack {
            ZStack {
                ZStack {
                    RemoteImage(game.coverUrl.isEmpty ? nil : game.coverUrl, placeholderColor: HydraColors.surfaceLow)
                        .scaleEffect(1.1)
                        .blur(radius: 24)
                    Color.black.opacity(0.48)
                }
                .heroStretch(pull: bar.pull)
                // Stays in the screen's corner at its own size.
                bookmark.offset(y: -bar.pull)
            }
            .heroScrollFade(scrolled: bar.scrolled, fadeDistance: GameLayout.heroCollapse)
            LinearGradient(stops: [.init(color: .clear, location: 0.6), .init(color: HydraColors.background, location: 1)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            HStack(spacing: 20) {
                if !game.coverUrl.isEmpty {
                    Button {
                        onCoverTap?()
                    } label: {
                        ClassicsArt(url: game.coverUrl)
                            .frame(width: 110, height: 132)
                            .contentShape(.rect)
                    }
                    .buttonStyle(CoverPressStyle())
                    .disabled(onCoverTap == nil)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onCoverFrame?($0) }
                    .opacity(coverHidden ? 0 : 1)
                    .accessibilityLabel(String(localized: "View the cover", bundle: #bundle))
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text(game.title)
                        .font(.title2.bold())
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    if let platform = classicsBadgeLabel(platform: game.platform) ?? game.platform,
                       !platform.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(platform)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(Color.black.opacity(0.24), in: .hydraRounded(HydraRadius.extraSmall))
                            .overlay(RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 16)
            .padding(.trailing, 64)
            .padding(.top, bar.barBottom)
            .padding(.bottom, 12)
            .opacity(1 - bar.slidUnder(top: GameLayout.heroLogoTop, length: GameLayout.heroLogoHeight))
        }
        .frame(height: GameLayout.heroHeight)
        .frame(maxWidth: .infinity)
        .heroClipped()
    }
}

/// The hero's cover gives a little under the finger before it lifts into the cover viewer.
private struct CoverPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Reports the window's top safe area (the status bar, not the navigation bar), which the hero's
/// content can't read: the page scrolls under both.
struct WindowTopInsetReader: UIViewRepresentable {
    let onChange: @MainActor (CGFloat) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onChange = onChange
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
    }

    final class ProbeView: UIView {
        var onChange: (@MainActor (CGFloat) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }

        private func report() {
            guard let window else { return }
            onChange?(window.safeAreaInsets.top)
        }
    }
}

private extension Alignment {
    /// The game page's `BiasAlignment(0, -0.4)`: crops tall artwork a little above its centre,
    /// where heroes keep their subject.
    static let gamePageArtwork = Alignment(horizontal: .center, vertical: .gamePageArtwork)
}

private extension VerticalAlignment {
    enum GamePageArtwork: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height * 0.3 }
    }

    static let gamePageArtwork = VerticalAlignment(GamePageArtwork.self)
}
