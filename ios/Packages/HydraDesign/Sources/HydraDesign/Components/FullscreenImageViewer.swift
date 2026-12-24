import SwiftUI
import UIKit

/// One picture in a `FullscreenImageViewer`.
public struct FullscreenImage: Identifiable, Hashable, Sendable {
    public var url: String
    public var cacheKey: String?
    public var accessibilityLabel: String?

    public var id: String { cacheKey ?? url }

    public init(url: String, cacheKey: String? = nil, accessibilityLabel: String? = nil) {
        self.url = url
        self.cacheKey = cacheKey
        self.accessibilityLabel = accessibilityLabel
    }
}

/// Android's `FullscreenImageViewer` (desktop: FullscreenMediaModal). Pinch or double-tap to
/// zoom, drag to pan while zoomed, swipe down (or ✕, or VoiceOver's escape) to close, and swipe
/// sideways between pictures when there are several.
///
/// Present it with `fullscreenImageViewer(images:selection:)`, which keeps the screen beneath
/// visible as the backdrop fades during a dismiss swipe.
public struct FullscreenImageViewer: View {
    static let maxZoom: CGFloat = 5
    static let doubleTapZoom: CGFloat = 2.5
    static let dismissDistance: CGFloat = 110

    private let images: [FullscreenImage]
    private let closeLabel: String
    private let onDismiss: () -> Void

    @State private var current: String?
    @State private var zoomed = false
    @State private var dismissDrag: CGFloat = 0

    public init(images: [FullscreenImage], startAt startID: FullscreenImage.ID? = nil, closeLabel: String? = nil, onDismiss: @escaping () -> Void) {
        self.images = images
        self.closeLabel = closeLabel ?? String(localized: "Close", bundle: #bundle)
        self.onDismiss = onDismiss
        _current = State(initialValue: startID ?? images.first?.id)
    }

    /// A single picture.
    public init(url: String, cacheKey: String? = nil, accessibilityLabel: String? = nil, closeLabel: String? = nil, onDismiss: @escaping () -> Void) {
        self.init(images: [FullscreenImage(url: url, cacheKey: cacheKey, accessibilityLabel: accessibilityLabel)], closeLabel: closeLabel, onDismiss: onDismiss)
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
                .opacity(FullscreenViewerMath.backdropOpacity(dismissDrag: dismissDrag, dismissDistance: Self.dismissDistance))
                .ignoresSafeArea()
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(images) { image in
                        ZoomablePage(image: image, isZoomed: $zoomed, dismissDrag: $dismissDrag, onDismiss: onDismiss)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(image.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .scrollDisabled(zoomed || images.count < 2)
            .ignoresSafeArea()

            Button(closeLabel, systemImage: "xmark", action: onDismiss)
                .labelStyle(.iconOnly)
                .hydraIconButton()
                .padding(12)
                .opacity(dismissDrag == 0 ? 1 : 0)

            if images.count > 1 {
                PageDots(count: images.count, index: images.firstIndex { $0.id == current } ?? 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 12)
                    .opacity(dismissDrag == 0 && !zoomed ? 1 : 0)
            }
        }
        .accessibilityAction(.escape, onDismiss)
        .closesOnEdgeSwipe(enabled: !zoomed, onClose: onDismiss)
    }
}

extension View {
    /// Presents a `FullscreenImageViewer` over the screen while `selection` holds an image's id.
    public func fullscreenImageViewer(
        images: [FullscreenImage],
        selection: Binding<FullscreenImage.ID?>,
        closeLabel: String? = nil
    ) -> some View {
        fullScreenCover(isPresented: Binding(get: { selection.wrappedValue != nil }, set: { if !$0 { selection.wrappedValue = nil } })) {
            FullscreenImageViewer(images: images, startAt: selection.wrappedValue, closeLabel: closeLabel) {
                selection.wrappedValue = nil
            }
            .presentationBackground(.clear)
        }
    }
}

/// The viewer's gesture arithmetic, kept pure for tests.
public enum FullscreenViewerMath {
    /// The black backdrop fades as the picture is dragged away, down to 30%.
    public static func backdropOpacity(dismissDrag: CGFloat, dismissDistance: CGFloat) -> Double {
        1 - min(abs(dismissDrag) / (dismissDistance * 2.5), 0.7)
    }

    /// The pan that zooms towards `point` (in the page, origin top-left) when scaling to `scale`.
    public static func zoomOffset(towards point: CGPoint, in size: CGSize, scale: CGFloat) -> CGSize {
        CGSize(width: (size.width / 2 - point.x) * (scale - 1), height: (size.height / 2 - point.y) * (scale - 1))
    }

    /// `offset` limited so a zoomed picture can't be dragged past its edges.
    public static func clampedOffset(_ offset: CGSize, size: CGSize, scale: CGFloat) -> CGSize {
        let maxX = max(size.width * (scale - 1) / 2, 0)
        let maxY = max(size.height * (scale - 1) / 2, 0)
        return CGSize(width: min(max(offset.width, -maxX), maxX), height: min(max(offset.height, -maxY), maxY))
    }

    public static func panBegins(zoomed: Bool, dx: CGFloat, dy: CGFloat) -> Bool {
        zoomed || abs(dy) > abs(dx)
    }

    public static let millisecondsPerSecond: CGFloat = 1000

    public static var projectionSeconds: CGFloat {
        let ratePerMillisecond = UIScrollView.DecelerationRate.normal.rawValue
        return ratePerMillisecond / (1 - ratePerMillisecond) / millisecondsPerSecond
    }

    public static func projectedEnd(translation: CGSize, velocity: CGSize) -> CGSize {
        CGSize(width: translation.width + velocity.width * projectionSeconds, height: translation.height + velocity.height * projectionSeconds)
    }

    static let edgeSwipeCloseFraction: CGFloat = 0.5

    public static func edgeSwipeCloses(distance: CGFloat, velocity: CGFloat, width: CGFloat) -> Bool {
        distance + velocity * projectionSeconds > width * edgeSwipeCloseFraction
    }

    public static func dismisses(drag: CGFloat, projected: CGFloat, dismissDistance: CGFloat) -> Bool {
        abs(drag) > dismissDistance || abs(projected) > dismissDistance * 2.5
    }
}

private struct ZoomablePage: View {
    let image: FullscreenImage
    @Binding var isZoomed: Bool
    @Binding var dismissDrag: CGFloat
    let onDismiss: () -> Void

    @State private var scale: CGFloat = 1
    @State private var steadyScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var steadyOffset: CGSize = .zero
    @State private var size: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RemoteImage(image.url, cacheKey: image.cacheKey, accessibilityLabel: image.accessibilityLabel, contentMode: .fit, placeholderColor: .clear)
            .scaleEffect(scale)
            .offset(x: offset.width, y: offset.height + dismissDrag)
            .contentShape(.rect)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .gesture(magnify)
            .gesture(ViewerPan(zoomed: scale > 1, onChanged: dragChanged, onEnded: dragEnded))
            .onTapGesture(count: 2, coordinateSpace: .local) { point in toggleZoom(at: point) }
            .accessibilityZoomAction { action in
                toggleZoom(at: CGPoint(x: size.width / 2, y: size.height / 2), zoomIn: action.direction == .zoomIn)
            }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(steadyScale * value.magnification, 1), FullscreenImageViewer.maxZoom)
                offset = FullscreenViewerMath.clampedOffset(steadyOffset, size: size, scale: scale)
                isZoomed = scale > 1
            }
            .onEnded { _ in
                steadyScale = scale
                if scale <= 1 { reset() } else { steadyOffset = offset }
            }
    }

    private func dragChanged(_ translation: CGSize) {
        if scale > 1 {
            offset = FullscreenViewerMath.clampedOffset(
                CGSize(width: steadyOffset.width + translation.width, height: steadyOffset.height + translation.height),
                size: size, scale: scale
            )
        } else {
            dismissDrag = translation.height
        }
    }

    private func dragEnded(_ translation: CGSize, projected: CGSize?) {
        if scale > 1 {
            steadyOffset = offset
        } else if let projected, FullscreenViewerMath.dismisses(drag: dismissDrag, projected: projected.height, dismissDistance: FullscreenImageViewer.dismissDistance) {
            onDismiss()
        } else {
            withAnimation(HydraMotion.animation(.spring(duration: 0.3), reduceMotion: reduceMotion)) { dismissDrag = 0 }
        }
    }

    private func toggleZoom(at point: CGPoint, zoomIn: Bool? = nil) {
        let zoomingIn = zoomIn ?? (scale <= 1)
        withAnimation(HydraMotion.animation(.spring(duration: 0.3), reduceMotion: reduceMotion)) {
            if zoomingIn {
                scale = FullscreenImageViewer.doubleTapZoom
                offset = FullscreenViewerMath.clampedOffset(
                    FullscreenViewerMath.zoomOffset(towards: point, in: size, scale: scale), size: size, scale: scale
                )
                steadyScale = scale
                steadyOffset = offset
                isZoomed = true
            } else {
                reset()
            }
        }
    }

    private func reset() {
        scale = 1
        steadyScale = 1
        offset = .zero
        steadyOffset = .zero
        isZoomed = false
    }
}

private struct PageDots: View {
    let count: Int
    let index: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { dot in
                Circle()
                    .fill(dot == index ? HydraColors.muted : HydraColors.muted.opacity(0.35))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .hydraGlass(in: Capsule(), interactive: false)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "\(index + 1) of \(count)", bundle: #bundle))
    }
}

#Preview("Fullscreen viewer") {
    FullscreenImageViewer(images: [FullscreenImage(url: "https://example.invalid/1.jpg"), FullscreenImage(url: "https://example.invalid/2.jpg")]) {}
        .preferredColorScheme(.dark)
}
