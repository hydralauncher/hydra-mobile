import SwiftUI
import HydraDesign
import HydraModel
import HydraData

// Android's GalleryViewer.kt: the profile gallery's full-screen viewer for souvenirs and
// screenshots. It builds on HydraDesign's `FullscreenImageViewer` behaviour (pinch and double-tap
// zoom up to 5×, pan while zoomed, swipe sideways between pages, swipe down to close) and adds
// Android's chrome: counter, actions menu, zoom pill, page dots, filmstrip, the info panel with
// likes and comments, and the mature-content and spoiler covers.

/// One picture in the gallery: a souvenir (achievement screenshot) or a community screenshot.
public enum GalleryItem: Sendable, Hashable, Identifiable {
    case souvenir(Souvenir)
    case screenshot(Screenshot)

    /// Unique across both kinds: "souvenir-<id>" or "screenshot-<id>".
    public var key: String {
        switch self {
        case let .souvenir(souvenir): "souvenir-\(souvenir.id)"
        case let .screenshot(screenshot): "screenshot-\(screenshot.id)"
        }
    }

    public var id: String { key }

    public var capturedAt: Int64 {
        switch self {
        case let .souvenir(souvenir): souvenir.capturedAt
        case let .screenshot(screenshot): screenshot.capturedAt
        }
    }

    /// The small picture for grids and the filmstrip.
    public var thumbnailUrl: String? {
        switch self {
        case let .souvenir(souvenir): souvenir.screenshotUrl
        case let .screenshot(screenshot): screenshot.thumbnailUrl ?? screenshot.imageUrl
        }
    }

    /// The full picture for the viewer.
    public var fullUrl: String? {
        switch self {
        case let .souvenir(souvenir): souvenir.screenshotUrl
        case let .screenshot(screenshot): screenshot.imageUrl ?? screenshot.thumbnailUrl
        }
    }

    var souvenir: Souvenir? {
        if case let .souvenir(souvenir) = self { souvenir } else { nil }
    }

    var screenshot: Screenshot? {
        if case let .screenshot(screenshot) = self { screenshot } else { nil }
    }

    /// What VoiceOver says for the picture.
    var accessibilityDescription: String? {
        switch self {
        case let .souvenir(souvenir): String(localized: "Screenshot for \(souvenir.achievementName)", bundle: #bundle)
        case let .screenshot(screenshot): screenshot.description
        }
    }
}

/// What the viewer's buttons do; a nil action hides its button.
public struct GalleryViewerActions {
    public var onSouvenirLike: (@MainActor (Souvenir) -> Void)?
    public var onScreenshotLike: (@MainActor (Screenshot) -> Void)?
    public var onScreenshotComments: (@MainActor (Screenshot) -> Void)?
    public var onScreenshotDetails: (@MainActor (Screenshot) -> Void)?
    public var onReportClick: (@MainActor (Souvenir) -> Void)?
    public var onVisibilityClick: (@MainActor (Souvenir) -> Void)?
    public var onDeleteClick: (@MainActor (Souvenir) -> Void)?
    public var onGameClick: (@MainActor (_ gameId: String) -> Void)?

    public init(
        onSouvenirLike: (@MainActor (Souvenir) -> Void)? = nil,
        onScreenshotLike: (@MainActor (Screenshot) -> Void)? = nil,
        onScreenshotComments: (@MainActor (Screenshot) -> Void)? = nil,
        onScreenshotDetails: (@MainActor (Screenshot) -> Void)? = nil,
        onReportClick: (@MainActor (Souvenir) -> Void)? = nil,
        onVisibilityClick: (@MainActor (Souvenir) -> Void)? = nil,
        onDeleteClick: (@MainActor (Souvenir) -> Void)? = nil,
        onGameClick: (@MainActor (_ gameId: String) -> Void)? = nil
    ) {
        self.onSouvenirLike = onSouvenirLike
        self.onScreenshotLike = onScreenshotLike
        self.onScreenshotComments = onScreenshotComments
        self.onScreenshotDetails = onScreenshotDetails
        self.onReportClick = onReportClick
        self.onVisibilityClick = onVisibilityClick
        self.onDeleteClick = onDeleteClick
        self.onGameClick = onGameClick
    }
}

/// The viewer's rules, kept pure for tests.
enum GalleryViewerMath {
    static let maxZoom: CGFloat = 5
    static let doubleTapZoom: CGFloat = 2.5
    static let dismissDistance: CGFloat = 110
    static let dotCount = 5
    /// How far from the end the viewer asks for the next page.
    static let loadMoreThreshold = 3

    /// The five dots around `page`, or none for a single picture.
    static func dotRange(page: Int, count: Int) -> Range<Int> {
        guard count >= 2 else { return 0..<0 }
        let first = min(max(page - dotCount / 2, 0), max(count - dotCount, 0))
        return first..<min(count, first + dotCount)
    }

    static func shouldLoadMore(page: Int, count: Int) -> Bool {
        page >= count - loadMoreThreshold
    }

    /// The filmstrip keeps two thumbnails before the selected one in view.
    static func filmstripLeadingIndex(selected: Int) -> Int {
        max(selected - 2, 0)
    }

    /// An adult-only souvenir the person hasn't agreed to see.
    static func isMature(_ item: GalleryItem, warnMature: Bool, revealed: Set<String>) -> Bool {
        warnMature && (item.souvenir?.isAdultOnly ?? false) && !revealed.contains(item.key)
    }

    /// A spoiler screenshot not yet tapped open.
    static func isSpoiler(_ item: GalleryItem, revealed: Set<String>) -> Bool {
        (item.screenshot?.isSpoiler ?? false) && !revealed.contains(item.key)
    }

    /// "2.5×", with the decimal separator of the device's language (Android formats it in
    /// `LocalConfiguration`'s first locale, the device's, not the app's English).
    static func zoomLabel(_ scale: CGFloat, locale: Locale = DeviceLocale.current) -> String {
        let fixed = JavaFormat.fixed(Double(scale), fractionDigits: 1)
        return fixed.replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".") + "×"
    }

    /// The line under the title: the game and when it was unlocked, or when a screenshot was taken.
    static func infoLine(_ item: GalleryItem, now: Int64 = currentEpochMillis()) -> String {
        switch item {
        case let .souvenir(souvenir): "\(souvenir.game.title) · \(formatRelativeTime(souvenir.unlockedAt, now: now))"
        case let .screenshot(screenshot): String(localized: "Screenshot · \(formatRelativeTime(screenshot.capturedAt, now: now))", bundle: #bundle)
        }
    }

    /// Where the viewer opens: `index` kept within the items.
    static func clampedIndex(_ index: Int, count: Int) -> Int {
        min(max(index, 0), max(count - 1, 0))
    }

    /// The souvenir on the settled page that still needs the person's OK, unless they just said
    /// Go back to it. Android asks once the pager settles (`settledPage`), not while it moves.
    static func pendingMature(settledKey: String?, declinedKey: String?, items: [GalleryItem], warnMature: Bool, revealed: Set<String>) -> Souvenir? {
        guard let settledKey, settledKey != declinedKey,
              let item = items.first(where: { $0.key == settledKey }),
              isMature(item, warnMature: warnMature, revealed: revealed) else { return nil }
        return item.souvenir
    }

    /// Where Go back goes: the last page shown uncovered, while it's still in the gallery; nil
    /// closes the viewer, as Android does when no page was uncovered.
    static func goBackKey(lastUncoveredKey: String?, items: [GalleryItem]) -> String? {
        guard let lastUncoveredKey, items.contains(where: { $0.key == lastUncoveredKey }) else { return nil }
        return lastUncoveredKey
    }

    /// A souvenir's description shows when it isn't blank (Kotlin's `isNotBlank`).
    static func description(_ souvenir: Souvenir?) -> String? {
        souvenir?.achievementDescription.flatMap { isBlank($0) ? nil : $0 }
    }
}

/// The full-screen gallery viewer. Present it with `galleryViewer(items:selection:…)`; on its
/// own, put it in a `fullScreenCover` with a clear presentation background.
public struct GalleryViewer: View {
    private let items: [GalleryItem]
    private let onDismiss: @MainActor () -> Void
    private let actions: GalleryViewerActions
    private let onLoadMore: @MainActor () -> Void

    @State private var currentKey: String?
    /// Where paging came to rest: the mature prompt waits for it, like Android's `settledPage`.
    @State private var settledKey: String?
    @State private var lastIndex: Int
    @State private var chromeVisible = true
    @State private var zoom: CGFloat = 1
    @State private var dismissDrag: CGFloat = 0
    @State private var revealed: Set<String> = []
    @State private var lastUncoveredKey: String?
    @State private var promptDeclinedKey: String?
    @Environment(\.displayPreferences) private var display
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        items: [GalleryItem],
        initialIndex: Int,
        onDismiss: @escaping @MainActor () -> Void,
        actions: GalleryViewerActions,
        onLoadMore: @escaping @MainActor () -> Void = {}
    ) {
        self.items = items
        self.onDismiss = onDismiss
        self.actions = actions
        self.onLoadMore = onLoadMore
        let start = GalleryViewerMath.clampedIndex(initialIndex, count: items.count)
        let key = items.isEmpty ? nil : items[start].key
        _currentKey = State(initialValue: key)
        _settledKey = State(initialValue: key)
        _lastIndex = State(initialValue: start)
    }

    private var warnMature: Bool { !display.disableMatureContentAlert }

    private var currentIndex: Int {
        currentKey.flatMap { key in items.firstIndex { $0.key == key } }
            ?? GalleryViewerMath.clampedIndex(lastIndex, count: items.count)
    }

    private var currentItem: GalleryItem? { items.isEmpty ? nil : items[currentIndex] }

    private func covered(_ item: GalleryItem) -> Bool {
        GalleryViewerMath.isMature(item, warnMature: warnMature, revealed: revealed)
            || GalleryViewerMath.isSpoiler(item, revealed: revealed)
    }

    /// The souvenir on the settled page that still needs the person's OK.
    private var pendingMature: Souvenir? {
        GalleryViewerMath.pendingMature(settledKey: settledKey, declinedKey: promptDeclinedKey, items: items, warnMature: warnMature, revealed: revealed)
    }

    public var body: some View {
        ZStack {
            Color.black
                .opacity(FullscreenViewerMath.backdropOpacity(dismissDrag: dismissDrag, dismissDistance: GalleryViewerMath.dismissDistance))
                .ignoresSafeArea()
            pager
            chrome
                .opacity(chromeVisible && dismissDrag == 0 ? 1 : 0)
                .allowsHitTesting(chromeVisible && dismissDrag == 0)
                .animation(HydraMotion.animation(HydraMotion.fade, reduceMotion: reduceMotion), value: chromeVisible)
        }
        .statusBarHidden(!chromeVisible)
        .accessibilityAction(.escape) { onDismiss() }
        .closesOnEdgeSwipe(enabled: zoom <= 1.01) { onDismiss() }
        .onChange(of: currentIndex, initial: true) { _, index in
            lastIndex = index
            if GalleryViewerMath.shouldLoadMore(page: index, count: items.count) { onLoadMore() }
        }
        // A new page always opens at 1× (Android resets its one zoom on every page change). The
        // page left behind resets its own scale, but no longer reports it, so the pager would stay
        // locked and the zoom pill up after a filmstrip jump made while zoomed in.
        .onChange(of: currentKey) { zoom = 1 }
        .onChange(of: items.count) {
            if GalleryViewerMath.shouldLoadMore(page: currentIndex, count: items.count) { onLoadMore() }
            if let key = currentKey, !items.contains(where: { $0.key == key }), let item = currentItem {
                currentKey = item.key
                settledKey = item.key
            }
        }
        .onChange(of: settledKey, initial: true) { _, key in
            if key != promptDeclinedKey { promptDeclinedKey = nil }
            guard let key, let item = items.first(where: { $0.key == key }) else { return }
            if !GalleryViewerMath.isMature(item, warnMature: warnMature, revealed: revealed) { lastUncoveredKey = key }
        }
        .matureContentDialog(
            isPresented: pendingMature != nil,
            title: MatureCopy.souvenirTitle,
            message: MatureCopy.souvenirMessage(pendingMature?.game.title)
        ) {
            if let pending = pendingMature {
                revealed.insert(GalleryItem.souvenir(pending).key)
                lastUncoveredKey = settledKey
            }
        } onGoBack: {
            promptDeclinedKey = settledKey
            if let back = GalleryViewerMath.goBackKey(lastUncoveredKey: lastUncoveredKey, items: items) {
                scroll(to: back)
            } else {
                onDismiss()
            }
        }
    }

    // MARK: Pages

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(items) { item in
                    let isCurrent = item.key == currentItem?.key
                    GalleryPage(
                        item: item,
                        mature: GalleryViewerMath.isMature(item, warnMature: warnMature, revealed: revealed),
                        spoiler: GalleryViewerMath.isSpoiler(item, revealed: revealed),
                        isCurrent: isCurrent,
                        chromeVisible: chromeVisible,
                        zoom: isCurrent ? $zoom : .constant(1),
                        dismissDrag: $dismissDrag,
                        onTap: { chromeVisible.toggle() },
                        onReveal: { revealed.insert(item.key) },
                        onDismiss: onDismiss
                    )
                    .containerRelativeFrame([.horizontal, .vertical])
                    .id(item.key)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentKey)
        .scrollIndicators(.hidden)
        .scrollDisabled(zoom > 1.01 || items.count < 2)
        .onScrollPhaseChange { _, phase in
            if phase == .idle { settledKey = currentItem?.key }
        }
        .ignoresSafeArea()
    }

    private func scroll(to key: String) {
        // Settles when the scroll ends, like Android's `animateScrollToPage`: a jump onto a mature
        // souvenir asks once it's in place. A programmatic scroll may not report a phase change,
        // so the completion settles it.
        withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
            currentKey = key
        } completion: {
            if currentKey == key { settledKey = key }
        }
    }

    // MARK: Chrome

    private var chrome: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                GalleryTopBar(
                    item: currentItem,
                    position: currentIndex + 1,
                    count: items.count,
                    onDismiss: onDismiss,
                    actions: actions
                )
                if zoom > 1.01 { ZoomPill(scale: zoom) }
            }
            Spacer(minLength: 0)
            if let item = currentItem {
                VStack(spacing: 0) {
                    PageDots(page: currentIndex, count: items.count)
                    Filmstrip(items: items, selected: currentIndex, isCovered: covered) { index in
                        scroll(to: items[index].key)
                    }
                    GalleryInfo(item: item, actions: actions)
                }
            }
        }
    }
}

extension View {
    /// Presents a `GalleryViewer` over the screen while `selection` holds an item's key.
    public func galleryViewer(
        items: [GalleryItem],
        selection: Binding<GalleryItem.ID?>,
        actions: GalleryViewerActions,
        onLoadMore: @escaping @MainActor () -> Void = {}
    ) -> some View {
        galleryViewer(items: items, selection: selection, actions: actions, onLoadMore: onLoadMore) { $0 }
    }

    /// `galleryViewer` with the viewer passed to `content`, to attach what must show over it
    /// (Android shows the visibility, delete and report dialogs above the viewer):
    /// `{ viewer in viewer.alert(…).hydraSheet(…) }`.
    public func galleryViewer<Content: View>(
        items: [GalleryItem],
        selection: Binding<GalleryItem.ID?>,
        actions: GalleryViewerActions,
        onLoadMore: @escaping @MainActor () -> Void = {},
        @ViewBuilder content: @escaping (GalleryViewer) -> Content
    ) -> some View {
        fullScreenCover(isPresented: Binding(get: { selection.wrappedValue != nil }, set: { if !$0 { selection.wrappedValue = nil } })) {
            let index = selection.wrappedValue.flatMap { key in items.firstIndex { $0.key == key } } ?? 0
            content(GalleryViewer(items: items, initialIndex: index, onDismiss: { selection.wrappedValue = nil }, actions: actions, onLoadMore: onLoadMore))
                .presentationBackground(.clear)
        }
    }
}

// MARK: - Page

private struct GalleryPage: View {
    let item: GalleryItem
    let mature: Bool
    let spoiler: Bool
    let isCurrent: Bool
    let chromeVisible: Bool
    @Binding var zoom: CGFloat
    @Binding var dismissDrag: CGFloat
    let onTap: @MainActor () -> Void
    let onReveal: @MainActor () -> Void
    let onDismiss: @MainActor () -> Void

    @State private var scale: CGFloat = 1
    @State private var steadyScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var steadyOffset: CGSize = .zero
    @State private var size: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var covered: Bool { mature || spoiler }
    private var interactive: Bool { isCurrent && !covered }

    var body: some View {
        RemoteImage(item.fullUrl, accessibilityLabel: item.accessibilityDescription, contentMode: .fit, placeholderColor: .clear)
            .scaleEffect(scale)
            .offset(x: offset.width, y: offset.height + (isCurrent ? dismissDrag : 0))
            .matureCover(covered, radius: 24, dim: 0.45)
            .overlay { if spoiler { SpoilerLabel() } }
            .contentShape(.rect)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .gesture(magnify, isEnabled: interactive)
            .gesture(ViewerPan(enabled: isCurrent, zoomed: scale > 1.01, onChanged: dragChanged, onEnded: dragEnded))
            .onTapGesture(count: 2, coordinateSpace: .local) { point in
                if interactive { toggleZoom(at: point) }
            }
            .onTapGesture {
                if spoiler { onReveal() } else if interactive { onTap() }
            }
            .accessibilityZoomAction { action in
                guard interactive else { return }
                toggleZoom(at: CGPoint(x: size.width / 2, y: size.height / 2), zoomIn: action.direction == .zoomIn)
            }
            // Android labels the tap only where it does something: the chrome toggle on the
            // current uncovered page, the reveal on a spoiler.
            .accessibilityActions {
                if interactive {
                    Button(chromeVisible ? String(localized: "Hide details", bundle: #bundle) : String(localized: "Show details", bundle: #bundle)) { onTap() }
                }
                if spoiler {
                    Button(String(localized: "Spoiler, tap to reveal", bundle: #bundle)) { onReveal() }
                }
            }
            .onChange(of: isCurrent) { if !isCurrent { reset() } }
            .onChange(of: scale) { if isCurrent { zoom = scale } }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(steadyScale * value.magnification, 1), GalleryViewerMath.maxZoom)
                offset = FullscreenViewerMath.clampedOffset(steadyOffset, size: size, scale: scale)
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
        } else if let projected, FullscreenViewerMath.dismisses(drag: dismissDrag, projected: projected.height, dismissDistance: GalleryViewerMath.dismissDistance) {
            onDismiss()
        } else {
            withAnimation(HydraMotion.animation(.spring(duration: 0.3), reduceMotion: reduceMotion)) { dismissDrag = 0 }
        }
    }

    private func toggleZoom(at point: CGPoint, zoomIn: Bool? = nil) {
        let zoomingIn = zoomIn ?? (scale <= 1.01)
        withAnimation(HydraMotion.animation(.spring(duration: 0.3), reduceMotion: reduceMotion)) {
            if zoomingIn {
                scale = GalleryViewerMath.doubleTapZoom
                offset = FullscreenViewerMath.clampedOffset(
                    FullscreenViewerMath.zoomOffset(towards: point, in: size, scale: scale), size: size, scale: scale
                )
                steadyScale = scale
                steadyOffset = offset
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
    }
}

// MARK: - Chrome parts

private struct GalleryTopBar: View {
    let item: GalleryItem?
    let position: Int
    let count: Int
    let onDismiss: @MainActor () -> Void
    let actions: GalleryViewerActions

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onDismiss) { Label(String(localized: "Close", bundle: #bundle), hydraIcon: .close) }
                .labelStyle(.iconOnly)
                .hydraIconButton()
            Text(count > 1 ? String(localized: "\(position) of \(count)", bundle: #bundle) : "")
                .font(HydraFont.titleSmall)
                .foregroundStyle(HydraColors.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
            if let screenshot = item?.screenshot, let onDetails = actions.onScreenshotDetails {
                Button { onDetails(screenshot) } label: { Label(String(localized: "Screenshot details", bundle: #bundle), hydraIcon: .info) }
                    .labelStyle(.iconOnly)
                    .hydraIconButton()
            }
            if let souvenir = item?.souvenir, actions.onReportClick != nil || actions.onVisibilityClick != nil || actions.onDeleteClick != nil {
                souvenirMenu(souvenir)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 64)
    }

    private func souvenirMenu(_ souvenir: Souvenir) -> some View {
        Menu {
            if let onVisibility = actions.onVisibilityClick {
                Button { onVisibility(souvenir) } label: { Label(String(localized: "Change visibility", bundle: #bundle), hydraIcon: .lock) }
            }
            if let onDelete = actions.onDeleteClick {
                Button(role: .destructive) { onDelete(souvenir) } label: { Label(String(localized: "Delete souvenir", bundle: #bundle), hydraIcon: .trash) }
            }
            if let onReport = actions.onReportClick {
                Button { onReport(souvenir) } label: { Label(String(localized: "Report souvenir", bundle: #bundle), hydraIcon: .flag) }
            }
        } label: {
            Label(String(localized: "More options", bundle: #bundle), hydraIcon: .moreVertical)
        }
        .labelStyle(.iconOnly)
        .menuStyle(.button)
        .hydraIconButton()
    }
}

/// "2.5×  Double-tap to reset" while zoomed.
private struct ZoomPill: View {
    let scale: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            HydraIconImage(.maximize).font(.system(size: 12, weight: .semibold)).foregroundStyle(HydraColors.muted)
            Text(GalleryViewerMath.zoomLabel(scale)).foregroundStyle(HydraColors.muted)
            Text("Double-tap to reset", bundle: #bundle).foregroundStyle(HydraColors.secondary)
        }
        .font(HydraFont.labelMedium)
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .hydraGlass(in: Capsule(), interactive: false)
        .accessibilityElement(children: .combine)
    }
}

private struct PageDots: View {
    let page: Int
    let count: Int

    var body: some View {
        let range = GalleryViewerMath.dotRange(page: page, count: count)
        if !range.isEmpty {
            HStack(spacing: 6) {
                ForEach(range, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? HydraColors.muted : HydraColors.muted.opacity(0.35))
                        .frame(width: index == page ? 18 : 6, height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .hydraAnimation(HydraMotion.quick, value: page)
            .accessibilityHidden(true)
        }
    }
}

private struct Filmstrip: View {
    let items: [GalleryItem]
    let selected: Int
    let isCovered: (GalleryItem) -> Bool
    let onSelect: @MainActor (Int) -> Void
    @State private var position = ScrollPosition(idType: Int.self)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if items.count >= 2 {
            let shape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 4) {
                    ForEach(Array(items.enumerated()), id: \.element.key) { index, item in
                        Button { onSelect(index) } label: {
                            RemoteImage(item.thumbnailUrl)
                                .frame(width: 72, height: 41)
                                .clipShape(shape)
                                .matureCover(isCovered(item), radius: 6, dim: 0.45)
                                .clipShape(shape)
                                .overlay { if index == selected { shape.strokeBorder(HydraColors.muted, lineWidth: 2) } }
                                .opacity(index == selected ? 1 : 0.6)
                                .padding(.vertical, 2)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "\(index + 1) of \(items.count)", bundle: #bundle))
                        .accessibilityAddTraits(index == selected ? .isSelected : [])
                        .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollPosition($position, anchor: .leading)
            // A horizontal scroll view takes all the height it's offered; the strip is one row.
            .frame(height: 45)
            .padding(.bottom, 10)
            .onAppear { position.scrollTo(id: GalleryViewerMath.filmstripLeadingIndex(selected: selected), anchor: .leading) }
            .onChange(of: selected) {
                withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                    position.scrollTo(id: GalleryViewerMath.filmstripLeadingIndex(selected: selected), anchor: .leading)
                }
            }
        }
    }
}

private struct GalleryInfo: View {
    let item: GalleryItem
    let actions: GalleryViewerActions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let description = GalleryViewerMath.description(item.souvenir) {
                Text(description)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.body)
                    .lineLimit(2)
                    .padding(.top, 10)
            }
            actionRow.padding(.top, 14)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) {
            HydraColors.background
                .overlay(alignment: .top) { HydraColors.border.frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var title: String {
        if let souvenir = item.souvenir { return souvenir.achievementName }
        return item.screenshot.map(screenshotGameTitle) ?? ""
    }

    private var header: some View {
        let iconShape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        return HStack(spacing: 12) {
            RemoteImage(item.souvenir?.achievementIconUrl ?? item.screenshot?.game.iconUrl)
                .frame(width: 44, height: 44)
                .clipShape(iconShape)
                .overlay(iconShape.strokeBorder(HydraColors.border, lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
                gameLine(souvenir: item.souvenir, screenshot: item.screenshot)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let souvenir = item.souvenir { SouvenirTierPill(souvenir: souvenir) }
        }
    }

    @ViewBuilder private var actionRow: some View {
        HStack(spacing: 8) {
            if let souvenir = item.souvenir {
                LikeButton(
                    liked: souvenir.likedByMe,
                    likes: souvenir.likes,
                    label: souvenir.likedByMe ? String(localized: "Unlike souvenir", bundle: #bundle) : String(localized: "Like souvenir", bundle: #bundle),
                    onClick: souvenirLike(souvenir)
                )
            }
            if let screenshot = item.screenshot {
                LikeButton(
                    liked: screenshot.likedByMe,
                    likes: screenshot.likes,
                    label: screenshot.likedByMe ? String(localized: "Unlike", bundle: #bundle) : String(localized: "Like", bundle: #bundle),
                    onClick: screenshotLike(screenshot)
                )
                if let onComments = actions.onScreenshotComments {
                    CommentsButton(count: screenshot.comments) { onComments(screenshot) }
                }
            }
        }
    }

    private func souvenirLike(_ souvenir: Souvenir) -> (@MainActor () -> Void)? {
        guard let like = actions.onSouvenirLike else { return nil }
        return { like(souvenir) }
    }

    /// Only approved screenshots take likes.
    private func screenshotLike(_ screenshot: Screenshot) -> (@MainActor () -> Void)? {
        guard screenshot.isApproved, let like = actions.onScreenshotLike else { return nil }
        return { like(screenshot) }
    }

    @ViewBuilder
    private func gameLine(souvenir: Souvenir?, screenshot: Screenshot?) -> some View {
        let gameId = souvenir?.game.id ?? screenshot?.game.gameId
        let line = HStack(spacing: 6) {
            if let souvenir {
                RemoteImage(souvenir.gameIconUrl ?? souvenir.game.coverUrl)
                    .frame(width: 16, height: 16)
                    .clipShape(.rect(cornerRadius: 3))
            }
            Text(GalleryViewerMath.infoLine(item))
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .lineLimit(1)
        }
        if let gameId, let onGameClick = actions.onGameClick {
            Button { onGameClick(gameId) } label: { line.contentShape(.rect) }
                .buttonStyle(.plain)
        } else {
            line
        }
    }
}

private struct CommentsButton: View {
    let count: Int
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            OutlineAction {
                HydraIconImage(.message).font(.system(size: 14, weight: .medium))
                Text(verbatim: "\(count)").font(HydraFont.labelLarge)
            }
        }
        .buttonStyle(PressHighlightStyle(shape: OutlineAction<EmptyView>.shape))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(count) comments", bundle: #bundle))
        .accessibilityAddTraits(.isButton)
    }
}

private struct LikeButton: View {
    let liked: Bool
    let likes: Int
    let label: String
    let onClick: (@MainActor () -> Void)?

    var body: some View {
        let likesText = String(localized: "\(likes) likes", bundle: #bundle)
        let content = OutlineAction {
            HydraIconImage(liked ? .heartFilled : .heart)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(liked ? HydraColors.favorite : HydraColors.muted)
            Text(verbatim: "\(likes)").font(HydraFont.labelLarge)
        }
        if let onClick {
            Button(action: onClick) { content }
                .buttonStyle(PressHighlightStyle(shape: OutlineAction<EmptyView>.shape))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(label), \(likesText)")
                .accessibilityAddTraits(liked ? [.isButton, .isToggle, .isSelected] : [.isButton, .isToggle])
                .sensoryFeedback(.selection, trigger: liked)
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(likesText)
        }
    }
}

/// A 44 pt outlined action in the info panel.
private struct OutlineAction<Content: View>: View {
    static var shape: RoundedRectangle { RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous) }
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 6) { content }
            .foregroundStyle(HydraColors.muted)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .overlay(Self.shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
            .contentShape(Self.shape)
    }
}

// MARK: - Previews

#Preview("Gallery viewer") {
    let items: [GalleryItem] = [
        .souvenir(SocialPreviews.souvenir(platinum: true)),
        .souvenir(SocialPreviews.souvenir(rare: true, adultOnly: true)),
        .screenshot(FakeData.screenshots[0]),
        .screenshot({
            var shot = FakeData.screenshots[1]
            shot.isSpoiler = true
            return shot
        }()),
        .souvenir(SocialPreviews.souvenir()),
    ]
    GalleryViewer(
        items: items,
        initialIndex: 0,
        onDismiss: {},
        actions: GalleryViewerActions(
            onSouvenirLike: { _ in }, onScreenshotLike: { _ in }, onScreenshotComments: { _ in },
            onScreenshotDetails: { _ in }, onVisibilityClick: { _ in }, onDeleteClick: { _ in }, onGameClick: { _ in }
        )
    )
    .preferredColorScheme(.dark)
    .tint(HydraColors.muted)
}
