import SwiftUI
import UIKit
import HydraDesign
import HydraModel
import HydraData

// Android's GameUi.kt: game covers, the library cards and their badges.

/// 2:3 cover art with Hydra's hairline border. `width` nil fills the width offered.
public struct GameCover: View {
    private let url: String
    private let width: CGFloat?
    private let cornerRadius: CGFloat
    private let classic: Bool

    public init(url: String, width: CGFloat? = nil, cornerRadius: CGFloat = HydraRadius.small, classic: Bool = false) {
        self.url = url
        self.width = width
        self.cornerRadius = cornerRadius
        self.classic = classic
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Color.clear
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .frame(width: width)
            .background(HydraColors.surfaceLow)
            .overlay { CoverPlaceholderIcon() }
            .overlay {
                if classic {
                    ClassicsCover(url: url)
                } else if !isBlank(url) {
                    let urls = steamCoverUrls(url, preferSmall: false)
                    RemoteImage(urls[0], fallbackURLs: Array(urls.dropFirst()), placeholderColor: .clear)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

private let steamCover = "library_600x900.jpg"
private let steamCover2x = "library_600x900_2x.jpg"

/// A Steam cover's sizes in the order to try them, then the wide header as a last resort; any
/// other URL as is.
public func steamCoverUrls(_ url: String, preferSmall: Bool) -> [String] {
    guard url.hasSuffix(steamCover2x) else { return [url] }
    let base = String(url.dropLast(steamCover2x.count))
    let sizes = preferSmall ? [base + steamCover, url] : [url, base + steamCover]
    return sizes + ["\(base)header.jpg"]
}

/// The gamepad behind a cover while it loads: 40% of the width, at most 40 pt.
private struct CoverPlaceholderIcon: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width * 0.4, 40)
            Image(systemName: HydraIcon.gamepad.systemName ?? "gamecontroller")
                .resizable()
                .scaledToFit()
                .frame(width: side, height: side)
                .foregroundStyle(HydraColors.disabled)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// A classic's box art: fitted at 80% over a blurred copy of itself, as on desktop.
struct ClassicsCover: View {
    let url: String
    @State private var loaded: Loaded?

    struct Loaded {
        let request: RemoteImageRequest
        let image: UIImage
    }

    private static let background = Color(hex: 0x0A0A0A)
    private static let backdropScale: CGFloat = 1.25
    private static let backdropOpacity = 0.65
    private static let backdropBlur: CGFloat = 16
    private static let artFraction: CGFloat = 0.8
    fileprivate static let artCorner = HydraRadius.extraSmall
    fileprivate static let artBorder = Color.white.opacity(0.12)

    static func image(for url: String, loaded: Loaded?) -> UIImage? {
        guard let request = RemoteImageRequest(url) else { return nil }
        if let loaded, loaded.request == request { return loaded.image }
        return RemoteImageLoader.shared.cachedImage(for: request)
    }

    var body: some View {
        let image = Self.image(for: url, loaded: loaded)
        Self.background
            .overlay { CoverPlaceholderIcon() }
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(Self.backdropScale)
                        .opacity(Self.backdropOpacity)
                        .blur(radius: Self.backdropBlur)
                        .transition(.opacity)
                }
            }
            .overlay {
                if let image {
                    GeometryReader { proxy in
                        let shape = RoundedRectangle(cornerRadius: Self.artCorner, style: .continuous)
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .clipShape(shape)
                            .overlay(shape.strokeBorder(Self.artBorder, lineWidth: 1))
                            .frame(maxWidth: proxy.size.width * Self.artFraction, maxHeight: proxy.size.height * Self.artFraction)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .transition(.opacity)
                }
            }
            .clipped()
            .task(id: url) { await load() }
    }

    private func load() async {
        guard let request = RemoteImageRequest(url) else { return }
        if let cached = RemoteImageLoader.shared.cachedImage(for: request) {
            loaded = Loaded(request: request, image: cached)
            return
        }
        guard let image = await RemoteImageLoader.shared.firstImage(from: [request]), !Task.isCancelled else { return }
        withAnimation(HydraMotion.fade) { loaded = Loaded(request: request, image: image) }
    }
}

public struct ClassicsArt: View {
    private let url: String
    @State private var loaded: ClassicsCover.Loaded?

    private static let shadowColor = Color.black.opacity(0.35)
    private static let shadowRadius: CGFloat = 6
    private static let shadowOffset: CGFloat = 3

    public init(url: String) {
        self.url = url
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: ClassicsCover.artCorner, style: .continuous)
        ZStack {
            Color.clear
            if let image = ClassicsCover.image(for: url, loaded: loaded) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(ClassicsCover.artBorder, lineWidth: 1))
                    .shadow(color: Self.shadowColor, radius: Self.shadowRadius, y: Self.shadowOffset)
                    .transition(.opacity)
            }
        }
        .task(id: url) { await load() }
    }

    private func load() async {
        guard let request = RemoteImageRequest(url) else { return }
        if let cached = RemoteImageLoader.shared.cachedImage(for: request) {
            loaded = ClassicsCover.Loaded(request: request, image: cached)
            return
        }
        guard let image = await RemoteImageLoader.shared.firstImage(from: [request]), !Task.isCancelled else { return }
        withAnimation(HydraMotion.fade) { loaded = ClassicsCover.Loaded(request: request, image: image) }
    }
}

/// Library compact and grid card, like the desktop's: cover, playtime pill, Steam and console
/// badges, and achievement progress. No title; a long press, when given, opens the game's
/// actions. Profiles add `playingNow`.
public struct LibraryGameCard: View {
    private let entry: LibraryGame
    private let onClick: @MainActor () -> Void
    private let onLongClick: (@MainActor () -> Void)?
    private let playingNow: Bool

    public init(
        entry: LibraryGame,
        onClick: @escaping @MainActor () -> Void,
        onLongClick: (@MainActor () -> Void)?,
        playingNow: Bool = false
    ) {
        self.entry = entry
        self.onClick = onClick
        self.onLongClick = onLongClick
        self.playingNow = playingNow
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
        let platinum = entry.isPlatinum
        Color.clear
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .overlay { cover }
            .overlay {
                GeometryReader { proxy in
                    // The desktop's breakpoints: short playtime under 200 wide.
                    let short = proxy.size.width < 200
                    ZStack {
                        Group {
                            if playingNow {
                                PlayingBadge()
                            } else {
                                PlaytimeBadge(entry: entry, short: short)
                            }
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                        VStack(alignment: .trailing, spacing: 4) {
                            StoreBadge(entry: entry)
                            if let label = classicsBadgeLabel(entry) { PlatformBadge(label: label) }
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

                        if entry.achievementsTotal > 0 {
                            AchievementProgress(entry: entry, compact: true, platinum: platinum)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        }
                    }
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
            .modifier(LibraryCardClicks(entry: entry, platinum: platinum, shape: shape, onClick: onClick, onLongClick: onLongClick))
    }

    @ViewBuilder private var cover: some View {
        if entry.hasClassicCover {
            ClassicsCover(url: entry.game.coverUrl)
        } else {
            let urls = steamCoverUrls(entry.game.coverUrl, preferSmall: true)
            HydraColors.surfaceLow
                .overlay { CoverPlaceholderIcon() }
                .overlay { RemoteImage(urls[0], fallbackURLs: Array(urls.dropFirst()), placeholderColor: .clear) }
        }
    }
}

extension LibraryGame {
    public var hasClassicCover: Bool { isClassic && customArtwork.cover == nil }

    /// Every achievement unlocked.
    var isPlatinum: Bool { achievementsTotal > 0 && achievementsUnlocked >= achievementsTotal }
}

extension RecentGame {
    public var hasClassicCover: Bool { game.isClassic && !hasCustomCover }
}

/// Library large card: hero art with the game's logo (or title) in the middle, badges on top
/// and achievement progress at the bottom.
public struct LibraryGameLargeCard: View {
    private let entry: LibraryGame
    private let onClick: @MainActor () -> Void
    private let height: CGFloat

    public init(
        entry: LibraryGame,
        onClick: @escaping @MainActor () -> Void,
        height: CGFloat = 188
    ) {
        self.entry = entry
        self.onClick = onClick
        self.height = height
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        RemoteImage(entry.game.heroUrl ?? entry.game.coverUrl)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                GeometryReader { proxy in
                    Group {
                        if let logo = entry.game.logoUrl {
                            RemoteImage(logo, contentMode: .fit, placeholderColor: .clear)
                                .frame(height: height * 0.45)
                        } else {
                            Text(entry.game.title)
                                .font(HydraFont.titleLarge.weight(.bold))
                                .foregroundStyle(HydraColors.muted)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .frame(maxHeight: height * 0.45)
                        }
                    }
                    .frame(width: proxy.size.width * 0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 4) {
                    StoreBadge(entry: entry)
                    PlaytimeBadge(entry: entry, short: false)
                    if let label = classicsBadgeLabel(entry) { PlatformBadge(label: label) }
                }
                .padding(10)
            }
            .overlay(alignment: .bottom) {
                if entry.achievementsTotal > 0 {
                    AchievementProgress(entry: entry, compact: false, platinum: entry.isPlatinum)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
            .modifier(LibraryCardClicks(entry: entry, platinum: entry.isPlatinum, shape: shape, onClick: onClick))
    }
}

/// Tap opens the game; a long press, when given, its actions (with a haptic, and as a named
/// VoiceOver action). The card reads as one element: "Hades, 24 hours played, 30 of 49 achievements".
private struct LibraryCardClicks: ViewModifier {
    let entry: LibraryGame
    let platinum: Bool
    let shape: RoundedRectangle
    let onClick: @MainActor () -> Void
    var onLongClick: (@MainActor () -> Void)?

    func body(content: Content) -> some View {
        content
            .combinedClickable(shape: shape, onClick: onClick, onLongClick: onLongClick, onLongClickLabel: String(localized: "Game actions", bundle: #bundle))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(libraryCardDescription(entry, platinum: platinum))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onClick() }
            .contentShape(.contextMenuPreview, shape)
    }
}

/// What VoiceOver reads for a library card.
func libraryCardDescription(_ entry: LibraryGame, platinum: Bool) -> String {
    var text = String(localized: "\(entry.game.title), \(libraryPlaytime(entry.playtimeMinutes, short: false)) played", bundle: #bundle)
    if entry.achievementsTotal > 0 {
        text += ", " + String(localized: "\(entry.achievementsUnlocked) of \(entry.achievementsTotal) achievements", bundle: #bundle)
    }
    if platinum { text += ", " + String(localized: "Platinum", bundle: #bundle) }
    return text
}

/// The playtime pill on a library card; warns when the playtime was edited by hand.
public struct PlaytimeBadge: View {
    private let minutes: Int
    private let short: Bool
    private let manual: Bool

    public init(entry: LibraryGame, short: Bool) {
        self.init(minutes: entry.playtimeMinutes, short: short, manual: entry.hasManuallyUpdatedPlaytime)
    }

    public init(minutes: Int, short: Bool, manual: Bool = false) {
        self.minutes = minutes
        self.short = short
        self.manual = manual
    }

    public var body: some View {
        OverlayBadge {
            if manual {
                BadgeIcon(.alertTriangle, size: 11)
                    .foregroundStyle(HydraColors.warning)
                    .accessibilityHidden(false)
                    .accessibilityLabel(String(localized: "This playtime has been manually updated", bundle: #bundle))
            } else {
                BadgeIcon(.clock, size: 11).foregroundStyle(HydraColors.muted)
            }
            Text(libraryPlaytime(minutes, short: short))
                .font(BadgeFont.text)
                .foregroundStyle(HydraColors.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Green "Playing" pill in place of the playtime while the game is running.
public struct PlayingBadge: View {
    public init() {}

    public var body: some View {
        OverlayBadge {
            Circle().fill(HydraColors.successText).frame(width: 6, height: 6)
            Text("Playing", bundle: #bundle)
                .font(BadgeFont.text)
                .foregroundStyle(HydraColors.successText)
        }
    }
}

/// The linked-library badge, as on desktop: Steam's logo when the game came from Steam, else
/// Epic's, with a "+" when both libraries have it.
private struct StoreBadge: View {
    let entry: LibraryGame

    var body: some View {
        if entry.hasSteamImport || entry.hasEpicImport {
            let both = entry.hasSteamImport && entry.hasEpicImport
            OverlayBadge(square: !both) {
                BadgeIcon(entry.hasSteamImport ? .steamLibrary : .epicLibrary, size: 12)
                    .foregroundStyle(HydraColors.muted)
                if both {
                    Text(verbatim: "+").font(BadgeFont.text).foregroundStyle(HydraColors.muted)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(storeBadgeLabel(steam: entry.hasSteamImport, epic: entry.hasEpicImport) ?? "")
        }
    }
}

/// What the store badge says to VoiceOver; nil when the game came from neither library.
func storeBadgeLabel(steam: Bool, epic: Bool) -> String? {
    switch (steam, epic) {
    case (true, true): String(localized: "Imported from the Steam and Epic Games libraries linked to this profile.", bundle: #bundle)
    case (true, false): String(localized: "Imported from the Steam library linked to this profile.", bundle: #bundle)
    case (false, true): String(localized: "Imported from the Epic library linked to this profile.", bundle: #bundle)
    case (false, false): nil
    }
}

/// Console label with the desktop's rainbow outline, e.g. "PS2".
private struct PlatformBadge: View {
    let label: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous)
        Text(label)
            .font(BadgeFont.bold)
            .foregroundStyle(HydraColors.muted)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(HydraColors.surfaceLowest, in: shape)
            .overlay(shape.strokeBorder(classicsRainbow, lineWidth: 1))
            .dynamicTypeSize(...BadgeFont.largestSize)
    }
}

/// The 20 pt pill every library badge sits in.
private struct OverlayBadge<Content: View>: View {
    var square = false
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous)
        HStack(spacing: 3) { content }
            .padding(.horizontal, square ? 0 : 6)
            .frame(width: square ? 20 : nil, height: 20)
            .background(HydraColors.overlayPill, in: shape)
            .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
            .dynamicTypeSize(...BadgeFont.largestSize)
    }
}

/// A Hydra icon at a fixed glyph size, for badges.
private struct BadgeIcon: View {
    let icon: HydraIcon
    let size: CGFloat

    init(_ icon: HydraIcon, size: CGFloat) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        if icon.systemName != nil {
            HydraIconImage(icon).font(.system(size: size, weight: .semibold))
        } else {
            HydraIconImage(icon, size: size)
        }
    }
}

/// Android's `BadgeText`: labelSmall at 10 sp. Badges are fixed-height pills, so their text stops
/// growing past the largest standard size rather than spilling out.
enum BadgeFont {
    static let text = Font.system(size: 10, weight: .semibold)
    static let bold = Font.system(size: 10, weight: .bold)
    static let largestSize = DynamicTypeSize.xxxLarge
}

/// Trophy, "X / Y", then the percentage, or a gold trophy once everything is unlocked. With
/// `platinum` a completed game gets the desktop's platinum look: cyan trophy and gradient bar.
private struct AchievementProgress: View {
    let entry: LibraryGame
    let compact: Bool
    var platinum = false

    var body: some View {
        let complete = entry.achievementsUnlocked >= entry.achievementsTotal
        let iconSize: CGFloat = compact ? 11 : 13
        let textFont = compact ? BadgeFont.text : HydraFont.labelMedium
        let barHeight: CGFloat = compact ? 3 : 4
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                BadgeIcon(.trophy, size: iconSize).foregroundStyle(HydraColors.body)
                Text(verbatim: "\(entry.achievementsUnlocked) / \(entry.achievementsTotal)")
                    .font(textFont)
                    .foregroundStyle(HydraColors.body)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if complete {
                    BadgeIcon(.trophy, size: iconSize + 1)
                        .foregroundStyle(platinum ? HydraColors.platinum : HydraColors.warning)
                } else {
                    Text(verbatim: "\(achievementPercent(unlocked: entry.achievementsUnlocked, total: entry.achievementsTotal))%")
                        .font(textFont)
                        .foregroundStyle(HydraColors.body)
                }
            }
            if platinum {
                Capsule().fill(platinumGradient).frame(height: barHeight)
            } else {
                HydraProgressBar(entry.achievementProgress, height: barHeight, trackColor: Color(hex: 0xFFFFFF, opacity: 0.2))
            }
        }
        .padding(.leading, compact ? 7 : 12)
        .padding(.trailing, compact ? 7 : 12)
        .padding(.top, 22)
        .padding(.bottom, compact ? 7 : 10)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [.clear, Color.black.opacity(230.0 / 255)], startPoint: .top, endPoint: .bottom))
        .dynamicTypeSize(...BadgeFont.largestSize)
    }
}

/// The desktop's platinum bar: teal into cyan, with a pale sheen at the end.
public var platinumGradient: LinearGradient {
    LinearGradient(colors: [HydraColors.brandTeal, HydraColors.platinum, Color(hex: 0xD9FFF6)], startPoint: .leading, endPoint: .trailing)
}

/// The desktop's console-badge outline.
public var classicsRainbow: AngularGradient {
    AngularGradient(
        stops: [
            .init(color: Color(hex: 0xFB0026), location: 0),
            .init(color: Color(hex: 0xC80078), location: 0.18),
            .init(color: Color(hex: 0x7300A4), location: 0.4),
            .init(color: Color(hex: 0xF8C802), location: 0.61),
            .init(color: Color(hex: 0xFC5812), location: 0.8),
            .init(color: Color(hex: 0xFB0026), location: 1),
        ],
        center: .center
    )
}

public func achievementPercent(unlocked: Int, total: Int) -> Int {
    guard total > 0, unlocked > 0 else { return 0 }
    guard unlocked < total else { return 100 }
    let rounded = JavaFormat.roundToInt(Double(unlocked) * 100 / Double(total))
    return min(max(rounded, 1), 99)
}

/// The desktop's card playtime: minutes under 2 hours, whole hours after; "45m" / "18h" when short.
public func libraryPlaytime(_ minutes: Int, short: Bool) -> String {
    let hours = minutes / 60
    if minutes < 120 {
        return short ? String(localized: "\(minutes)m", bundle: #bundle) : String(localized: "\(minutes) minutes", bundle: #bundle)
    }
    return short ? String(localized: "\(String(hours))h", bundle: #bundle) : String(localized: "\(hours) hours", bundle: #bundle)
}

/// The desktop's console badge for a classic: "PS", "PS2", "PS3", "PSP", "GC", "Wii", or the
/// RetroArch systems ("NES", "SNES", "N64", "GB", "GBC", "GBA"); nil for anything else.
public func classicsBadgeLabel(_ entry: LibraryGame) -> String? {
    entry.isClassic ? classicsBadgeLabel(platform: entry.platform) : nil
}

public func classicsBadgeLabel(platform: String?) -> String? {
    guard let platform else { return nil }
    let p = platform.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    // Kotlin's patterns, in its order; `\b` as Java's simple word boundary.
    func has(_ regex: Regex<Substring>) -> Bool { p.contains(regex.wordBoundaryKind(.simple)) }
    if has(#/playstation\s*portable|\bpsp\b/#) { return "PSP" }
    if has(#/playstation\s*3|\bps3\b/#) { return "PS3" }
    if has(#/playstation\s*2|\bps2\b/#) { return "PS2" }
    if has(#/playstation|\bps1\b|\bpsx\b/#) { return "PS" }
    if has(#/game\s*cube/#) { return "GC" }
    if has(#/^(?:nintendo\s+)?wii$/#) { return "Wii" }
    if has(#/game\s*boy\s*advance|\bgba\b/#) { return "GBA" }
    if has(#/game\s*boy\s*color|\bgbc\b/#) { return "GBC" }
    if has(#/game\s*boy|\bgb\b/#) { return "GB" }
    if has(#/nintendo\s*64|\bn64\b/#) { return "N64" }
    if has(#/super\s*nintendo|\bsnes\b/#) { return "SNES" }
    if has(#/nintendo\s*entertainment\s*system|\bnes\b|\bfamicom\b/#) { return "NES" }
    return nil
}

/// An icon and a short fact in a row ("Played for 12h", "Played with Proton").
public struct MetaItem: View {
    private let icon: HydraIcon
    private let text: String
    private let color: Color

    public init(icon: HydraIcon, text: String, color: Color = HydraColors.secondary) {
        self.icon = icon
        self.text = text
        self.color = color
    }

    public var body: some View {
        HStack(spacing: 3) {
            BadgeIcon(icon, size: 12)
            Text(text).font(Font.caption)
        }
        .foregroundStyle(color)
    }
}

// MARK: - Previews

enum GamePreviews {
    static let hades = FakeData.libraryGame(FakeData.hades, minutes: 1_480, unlocked: 30, total: 49)
    static let celeste = FakeData.libraryGame(FakeData.celeste, minutes: 75, unlocked: 32, total: 32)
    static let witcher: LibraryGame = {
        var entry = FakeData.libraryGame(FakeData.witcher, minutes: 8_400, unlocked: 0, total: 0)
        entry.hasSteamImport = true
        entry.hasEpicImport = true
        entry.hasManuallyUpdatedPlaytime = true
        return entry
    }()
    static let classic = FakeData.libraryGame(FakeData.classic, minutes: 300, unlocked: 12, total: 40)
}

#Preview("Covers") {
    HStack(alignment: .top, spacing: 12) {
        GameCover(url: FakeData.hades.coverUrl, width: 56)
        GameCover(url: "", width: 56)
        GameCover(url: FakeData.witcher.coverUrl, width: 32, cornerRadius: HydraRadius.extraSmall)
    }
    .hydraUIPreview()
}

#Preview("Library cards") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
            LibraryGameCard(entry: GamePreviews.hades, onClick: {}, onLongClick: {})
            LibraryGameCard(entry: GamePreviews.celeste, onClick: {}, onLongClick: nil)
            LibraryGameCard(entry: GamePreviews.witcher, onClick: {}, onLongClick: {})
            LibraryGameCard(entry: GamePreviews.classic, onClick: {}, onLongClick: {}, playingNow: true)
        }
        LibraryGameLargeCard(entry: GamePreviews.hades, onClick: {})
        LibraryGameLargeCard(entry: GamePreviews.classic, onClick: {}, height: 160)
    }
    .hydraUIPreview()
}

#Preview("Badges") {
    VStack(alignment: .leading, spacing: 12) {
        PlaytimeBadge(minutes: 45, short: true)
        PlaytimeBadge(minutes: 1_480, short: false, manual: true)
        PlayingBadge()
        MetaItem(icon: .clock, text: "Played for 24h")
    }
    .hydraUIPreview()
}
