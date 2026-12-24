import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// Trailer-first media pager (the desktop gallery's order) with a synced thumbnail strip and a
/// full-screen viewer. A trailer plays inline, muted, on the settled page when the autoplay
/// preference allows it on this network.
struct MediaCarousel: View {
    let media: [GameMedia]
    let autoplayMode: TrailerAutoplay
    let unmetered: Bool
    /// Opens the full-screen viewer on appear (`-HydraOpen game.fullscreen`).
    var openFullscreen = false

    @State private var page: Int?
    @State private var settledPage = 0
    @State private var failedTrailers: Set<Int> = []
    @State private var fullscreen: FullscreenStart?
    @State private var scrolledOff = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let thumbWidth: CGFloat = 72
    private static let thumbSpacing: CGFloat = 6
    private static let stripPadding: CGFloat = 16
    private static let onScreenFraction = 0.01

    private var autoplay: Bool { Self.autoplays(autoplayMode, unmetered: unmetered) }

    /// Android's inline rule: always, or on Wi-Fi only while the network isn't metered
    /// (`NWPath` neither expensive nor constrained).
    static func autoplays(_ mode: TrailerAutoplay, unmetered: Bool) -> Bool {
        mode == .always || (mode == .wifiOnly && unmetered)
    }

    private var currentPage: Int { page ?? 0 }

    var body: some View {
        VStack(spacing: 8) {
            pager
            if media.count > 1 { thumbnails }
        }
        .fullScreenCover(item: $fullscreen, onDismiss: OrientationLock.reset) { start in
            FullscreenMedia(media: media, initialPage: start.page, autoplay: autoplayMode != .off)
                .presentationBackground(.clear)
        }
        .onDisappear(perform: OrientationLock.reset)
        .onChange(of: openFullscreen, initial: true) { _, open in
            if open, fullscreen == nil { fullscreen = FullscreenStart(page: 0) }
        }
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(media.indices, id: \.self) { index in
                    MediaPage(
                        item: media[index],
                        title: media.titleAt(index),
                        index: index,
                        count: media.count,
                        playsInline: autoplay && fullscreen == nil && index == settledPage && !failedTrailers.contains(index),
                        scrolledOff: scrolledOff,
                        onOpen: { fullscreen = FullscreenStart(page: index) },
                        onFailed: { failedTrailers.insert(index) }
                    )
                    .containerRelativeFrame(.horizontal)
                    .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollPosition(id: $page)
        .contentMargins(.leading, 16, for: .scrollContent)
        .contentMargins(.trailing, 40, for: .scrollContent)
        .onScrollPhaseChange { _, phase in
            if phase == .idle { settledPage = currentPage }
        }
        .onScrollVisibilityChange(threshold: Self.onScreenFraction) { scrolledOff = !$0 }
    }

    private var thumbnails: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Self.thumbSpacing) {
                    ForEach(media.indices, id: \.self) { index in
                        thumbnail(index)
                            .id(index)
                    }
                }
                .padding(.horizontal, Self.stripPadding)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(currentPage, anchor: .center) }
            .onChange(of: currentPage) { _, page in
                withAnimation(HydraMotion.animation(.easeInOut(duration: 0.25), reduceMotion: reduceMotion)) {
                    proxy.scrollTo(page, anchor: .center)
                }
            }
        }
    }

    private func thumbnail(_ index: Int) -> some View {
        let item = media[index]
        let active = currentPage == index
        let shape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
        return Button {
            if !active { HydraHaptics.tap() }
            show(index)
        } label: {
            RemoteImage(item.thumbnailUrl, placeholderColor: HydraColors.surfaceLowest)
                .opacity(active ? 1 : 0.35)
                .overlay {
                    if item.type == .video {
                        Image(systemName: "play.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.white)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: Self.thumbWidth, height: 48)
                .clipShape(shape)
                .overlay(shape.strokeBorder(active ? HydraColors.muted : HydraColors.border, lineWidth: active ? 2 : 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(media.titleAt(index))
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// Jumps when the page is more than one away, slides otherwise.
    private func show(_ index: Int) {
        if abs(index - currentPage) > 1 || reduceMotion {
            page = index
            settledPage = index
        } else {
            withAnimation(.easeInOut(duration: 0.3)) { page = index }
        }
    }
}

extension [GameMedia] {
    func titleAt(_ index: Int) -> String {
        let item = self[index]
        if let title = item.title { return title }
        switch item.type {
        case .video: return String(localized: "Trailer", bundle: #bundle)
        case .screenshot: return String(localized: "Screenshot \(self[...index].count { $0.type == item.type })", bundle: #bundle)
        }
    }
}

private struct FullscreenStart: Identifiable {
    let page: Int
    var id: Int { page }
}

private struct MediaPage: View {
    let item: GameMedia
    let title: String
    let index: Int
    let count: Int
    let playsInline: Bool
    let scrolledOff: Bool
    let onOpen: @MainActor () -> Void
    let onFailed: @MainActor () -> Void
    @State private var frameShown = false

    private var isVideo: Bool { item.type == .video }

    var body: some View {
        ZStack {
            HydraColors.surfaceLowest
            if !frameShown || !isVideo || !playsInline {
                RemoteImage(item.imageUrl, accessibilityLabel: title, placeholderColor: HydraColors.surfaceLowest)
            }
            if isVideo && playsInline {
                TrailerPlayer(url: item.fullUrl, inline: true, paused: scrolledOff, onFirstFrame: { frameShown = true }, onError: onFailed)
                    .opacity(frameShown ? 1 : 0)
            }
            if isVideo && !playsInline {
                Color.black.opacity(0.25)
                Image(systemName: "play.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(HydraColors.muted)
                    .frame(width: 56, height: 56)
                    .background(Color(hex: 0x0D0D0D, opacity: 0.7), in: .circle)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                    .accessibilityLabel(String(localized: "Play trailer", bundle: #bundle))
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(.hydraRounded(HydraRadius.medium))
        .contentShape(.hydraRounded(HydraRadius.medium))
        .onTapGesture(perform: onOpen)
        .overlay(alignment: .bottomLeading) {
            if isVideo { OverlayPill(title).padding(10).allowsHitTesting(false) }
        }
        .overlay(alignment: .topLeading) {
            OverlayPill("\(index + 1) / \(count)").padding(10).allowsHitTesting(false)
        }
        // One element, as Android's clickable page merges its children: the still, the play
        // glyph and the pills read together, and a double tap opens the viewer.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(String(localized: "Open fullscreen", bundle: #bundle))
        .accessibilityAction(.default, onOpen)
        .overlay(alignment: .topTrailing) {
            Button(String(localized: "Fullscreen", bundle: #bundle), systemImage: "arrow.up.left.and.arrow.down.right", action: onOpen)
                .labelStyle(.iconOnly)
                .hydraIconButton(.glass, size: .small)
                .padding(4)
        }
        .onChange(of: playsInline) { frameShown = false }
    }
}

/// Black full-screen pager; only the settled video page holds a player, with the system
/// controls, so swiping away stops the trailer.
private struct FullscreenMedia: View {
    let media: [GameMedia]
    let autoplay: Bool
    @State private var page: Int
    @Environment(\.dismiss) private var dismiss

    init(media: [GameMedia], initialPage: Int, autoplay: Bool) {
        self.media = media
        self.autoplay = autoplay
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        TabView(selection: $page) {
            ForEach(media.indices, id: \.self) { index in
                let item = media[index]
                Group {
                    if item.type == .video && index == page {
                        TrailerPlayer(url: item.fullUrl, autoplay: autoplay)
                    } else {
                        RemoteImage(item.imageUrl, accessibilityLabel: media.titleAt(index), contentMode: .fit, placeholderColor: .black)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        // The pages start under the close row, so the system player's own top controls (full
        // screen, picture in picture, volume) never sit beneath it.
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 12) {
                Button(String(localized: "Close", bundle: #bundle), systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .hydraIconButton(.glass)
                Text("\(page + 1) / \(media.count)")
                    .font(HydraFont.titleSmall)
                    .monospacedDigit()
                    .foregroundStyle(HydraColors.muted)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .closesOnEdgeSwipe { dismiss() }
        // Android unlocks rotation while the viewer is open and restores it on close.
        .onAppear { OrientationLock.allow(.allButUpsideDown) }
    }
}

extension GameMedia {
    /// Videos carry their stream in `fullUrl`; their still is the thumbnail.
    var imageUrl: String { type == .video ? thumbnailUrl : fullUrl }
}

#Preview("Media carousel") {
    ScrollView {
        MediaCarousel(
            media: [
                GameMedia(type: .video, thumbnailUrl: "", fullUrl: "", title: "Launch trailer"),
                GameMedia(type: .screenshot, thumbnailUrl: "", fullUrl: "", title: "Screenshot"),
                GameMedia(type: .screenshot, thumbnailUrl: "", fullUrl: "", title: "Screenshot"),
            ],
            autoplayMode: .off,
            unmetered: true
        )
    }
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}
