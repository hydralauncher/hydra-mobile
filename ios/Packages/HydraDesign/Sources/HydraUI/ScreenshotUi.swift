import SwiftUI
import HydraDesign
import HydraModel
import HydraData

// Android's ScreenshotUi.kt: community screenshot media, chips and cards.

private enum ScreenshotStyle {
    static let chipShape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
    static let mediaShape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
    /// A dark scrim over the image: content, so not Liquid Glass (Android calls it glass).
    static let chipBackground = Color(hex: 0x000000, opacity: 140.0 / 255)
    static let chipBorder = Color(hex: 0xFFFFFF, opacity: 38.0 / 255)
    static let chipInk = Color(hex: 0xFFFFFF, opacity: 217.0 / 255)
    static let mediaFill = Color(hex: 0xFFFFFF, opacity: 10.0 / 255)
}

/// Whether a spoiler screenshot is still hidden, and how to reveal it. Android's
/// `rememberScreenshotReveal`: keep `@State private var spoilerShown = false` beside the
/// screenshot and pass `ScreenshotReveal(screenshot, spoilerShown: $spoilerShown)`.
public struct ScreenshotReveal {
    public let hidden: Bool
    public let reveal: @MainActor () -> Void

    public init(hidden: Bool, reveal: @escaping @MainActor () -> Void) {
        self.hidden = hidden
        self.reveal = reveal
    }

    public init(_ screenshot: Screenshot, spoilerShown: Binding<Bool>) {
        self.init(hidden: screenshot.isSpoiler && !spoilerShown.wrappedValue) { spoilerShown.wrappedValue = true }
    }
}

/// The screenshot itself, 16:9. A hidden spoiler is blurred with "Spoiler, tap to reveal" and the
/// first tap reveals it; after that a tap opens it. `large` loads the full image, showing the
/// thumbnail until it arrives.
public struct ScreenshotMedia: View {
    private let screenshot: Screenshot
    private let reveal: ScreenshotReveal
    private let onClick: @MainActor () -> Void
    private let large: Bool
    @State private var fullLoaded = false

    public init(screenshot: Screenshot, reveal: ScreenshotReveal, onClick: @escaping @MainActor () -> Void, large: Bool = false) {
        self.screenshot = screenshot
        self.reveal = reveal
        self.onClick = onClick
        self.large = large
    }

    public var body: some View {
        let covered = reveal.hidden
        let url = large ? screenshot.imageUrl ?? screenshot.thumbnailUrl : screenshot.thumbnailUrl
        Button {
            if covered { reveal.reveal() } else { onClick() }
        } label: {
            ScreenshotStyle.mediaFill
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay {
                    if let url {
                        image(url)
                            .clipped()
                            .matureCover(covered, radius: 18, dim: 0.55)
                    } else {
                        HydraIconImage(.image).font(.system(size: 24)).foregroundStyle(HydraColors.body)
                    }
                }
                .overlay { if covered { SpoilerLabel() } }
                .clipShape(ScreenshotStyle.mediaShape)
                .overlay(ScreenshotStyle.mediaShape.strokeBorder(HydraColors.border, lineWidth: 1))
                .contentShape(ScreenshotStyle.mediaShape)
        }
        .buttonStyle(PressHighlightStyle(shape: ScreenshotStyle.mediaShape))
        .accessibilityLabel(covered ? String(localized: "Spoiler, tap to reveal", bundle: #bundle) : screenshot.description ?? String(localized: "Open screenshot", bundle: #bundle))
        .accessibilityHint(!covered && screenshot.description != nil ? String(localized: "Open screenshot", bundle: #bundle) : "")
    }

    private func image(_ url: String) -> some View {
        let imageKey = screenshotImageCacheKey(url)
        let preview = screenshot.thumbnailUrl.flatMap { large && $0 != url && !fullLoaded ? $0 : nil }
        return ZStack {
            if let preview {
                RemoteImage(preview, cacheKey: screenshotImageCacheKey(preview))
            }
            RemoteImage(url, cacheKey: imageKey, placeholderColor: preview != nil ? .clear : HydraColors.surfaceLow) {
                fullLoaded = true
            }
        }
        .onChange(of: imageKey) { fullLoaded = false }
    }
}

/// The image cache key for a screenshot URL: signed URLs change their query, not the image.
public func screenshotImageCacheKey(_ url: String) -> String {
    url.firstIndex(of: "?").map { String(url[..<$0]) } ?? url
}

/// "Spoiler, tap to reveal" over a hidden screenshot.
struct SpoilerLabel: View {
    var body: some View {
        VStack(spacing: 8) {
            HydraIconImage(.eyeOff).font(.system(size: 16, weight: .medium))
            Text("Spoiler, tap to reveal", bundle: #bundle).font(HydraFont.labelMedium)
        }
        .foregroundStyle(HydraColors.muted)
        .padding(8)
        .accessibilityElement(children: .combine)
    }
}

/// A small dark chip over a screenshot: likes, comments, a time.
public struct ScreenshotGlassChip: View {
    private let text: String
    private let icon: HydraIcon?
    private let highlighted: Bool

    public init(text: String, icon: HydraIcon?, highlighted: Bool = false) {
        self.text = text
        self.icon = icon
        self.highlighted = highlighted
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let icon { HydraIconImage(icon, size: 14).font(.system(size: 12, weight: .medium)) }
            Text(text).font(Font.caption).lineLimit(1)
        }
        .foregroundStyle(highlighted ? .white : ScreenshotStyle.chipInk)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(ScreenshotStyle.chipBackground, in: ScreenshotStyle.chipShape)
        .overlay(ScreenshotStyle.chipShape.strokeBorder(ScreenshotStyle.chipBorder, lineWidth: 1))
        .dynamicTypeSize(...BadgeFont.largestSize)
    }
}

/// Likes (a toggle when `onLike` is given and the screenshot is approved) and, optionally, comments.
public struct ScreenshotStats: View {
    private let screenshot: Screenshot
    private let showComments: Bool
    private let onLike: (@MainActor () -> Void)?

    public init(screenshot: Screenshot, showComments: Bool, onLike: (@MainActor () -> Void)?) {
        self.screenshot = screenshot
        self.showComments = showComments
        self.onLike = onLike
    }

    public var body: some View {
        let likes = String(localized: "\(screenshot.likes) likes", bundle: #bundle)
        HStack(spacing: 4) {
            let chip = ScreenshotGlassChip(
                text: "\(screenshot.likes)",
                icon: screenshot.likedByMe ? .heartFilled : .heart,
                highlighted: screenshot.likedByMe
            )
            if let onLike, screenshot.isApproved {
                Button {
                    onLike()
                } label: {
                    chip.expandedHitArea()
                }
                    .buttonStyle(PressHighlightStyle(shape: ScreenshotStyle.chipShape, insets: EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)))
                    .padding(-10)
                    .accessibilityLabel("\(screenshot.likedByMe ? String(localized: "Unlike", bundle: #bundle) : String(localized: "Like", bundle: #bundle)), \(likes)")
                    .accessibilityAddTraits(.isToggle)
                    .accessibilityAddTraits(screenshot.likedByMe ? .isSelected : [])
            } else {
                chip.accessibilityElement(children: .ignore).accessibilityLabel(likes)
            }
            if showComments {
                ScreenshotGlassChip(text: "\(screenshot.comments)", icon: .message)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(localized: "\(screenshot.comments) comments", bundle: #bundle))
            }
        }
    }
}

extension View {
    /// Pads to a 44 pt touch target; undo the layout change with `.padding(-10)` outside.
    fileprivate func expandedHitArea() -> some View {
        padding(10).contentShape(.rect)
    }
}

/// A lock ("Only me") or friends ("Friends only") badge on the viewer's own non-public screenshots.
public struct ScreenshotVisibilityBadge: View {
    private let screenshot: Screenshot

    public init(screenshot: Screenshot) {
        self.screenshot = screenshot
    }

    public var body: some View {
        if let badge = screenshotVisibilityBadge(screenshot) {
            HydraIconImage(badge.icon, size: 12)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(ScreenshotStyle.chipInk)
                .frame(width: 24, height: 24)
                .background(ScreenshotStyle.chipBackground, in: ScreenshotStyle.chipShape)
                .overlay(ScreenshotStyle.chipShape.strokeBorder(ScreenshotStyle.chipBorder, lineWidth: 1))
                .accessibilityElement()
                .accessibilityLabel(badge.label)
        }
    }
}

/// The visibility badge for a screenshot, if it gets one.
func screenshotVisibilityBadge(_ screenshot: Screenshot) -> (icon: HydraIcon, label: String)? {
    guard screenshot.isMine else { return nil }
    switch screenshot.visibility {
    case .private: return (.lock, String(localized: "Only me", bundle: #bundle))
    case .friendsOnly: return (.friends, String(localized: "Friends only", bundle: #bundle))
    case .public, nil: return nil
    }
}

/// A screenshot in a grid or feed: the media with its stats and visibility badge, then the game
/// and when it was captured, or (`showAuthor`) who posted it and when, over the image.
public struct ScreenshotCard: View {
    private let screenshot: Screenshot
    private let onClick: @MainActor () -> Void
    private let showComments: Bool
    private let onLike: (@MainActor () -> Void)?
    private let showAuthor: Bool
    @State private var spoilerShown = false

    public init(
        screenshot: Screenshot,
        onClick: @escaping @MainActor () -> Void,
        showComments: Bool,
        onLike: (@MainActor () -> Void)? = nil,
        showAuthor: Bool = false
    ) {
        self.screenshot = screenshot
        self.onClick = onClick
        self.showComments = showComments
        self.onLike = onLike
        self.showAuthor = showAuthor
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScreenshotMedia(screenshot: screenshot, reveal: ScreenshotReveal(screenshot, spoilerShown: $spoilerShown), onClick: onClick)
                .overlay(alignment: .topTrailing) {
                    ScreenshotStats(screenshot: screenshot, showComments: showComments, onLike: onLike).padding(8)
                }
                .overlay(alignment: .topLeading) {
                    ScreenshotVisibilityBadge(screenshot: screenshot).padding(8)
                }
                .overlay(alignment: .bottom) {
                    if showAuthor { author.padding(8) }
                }
            if !showAuthor {
                Button(action: onClick) {
                    HStack(spacing: 8) {
                        RemoteImage(screenshot.game.iconUrl)
                            .frame(width: 18, height: 18)
                            .clipShape(.rect(cornerRadius: HydraRadius.extraSmall))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(screenshotGameTitle(screenshot))
                                .font(HydraFont.body.weight(.medium))
                                .foregroundStyle(HydraColors.muted)
                                .lineLimit(1)
                            Text(formatRelativeTime(screenshot.capturedAt))
                                .font(Font.caption)
                                .foregroundStyle(HydraColors.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
        .onChange(of: screenshot.id) { spoilerShown = false }
    }

    private var author: some View {
        HStack {
            ScreenshotAuthorChip(owner: screenshot.owner)
            Spacer(minLength: 8)
            ScreenshotGlassChip(text: formatRelativeTime(screenshot.createdAt), icon: nil)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The author's avatar and name over a community screenshot. Android draws `owner.avatarUrl` on a
/// blank tile, which stays black for someone with no picture; this uses the avatar every other
/// user gets (the seeded picture on their colour, their letter when it can't load).
struct ScreenshotAuthorChip: View {
    let owner: UserSummary

    static let avatarSize: CGFloat = 18

    var body: some View {
        HStack(spacing: 6) {
            UserAvatar(user: owner, size: Self.avatarSize)
            Text(owner.displayName)
                .font(HydraFont.labelMedium)
                .foregroundStyle(Color(hex: 0xFFFFFF, opacity: 235.0 / 255))
                .lineLimit(1)
        }
        .padding(.leading, 2)
        .padding(.trailing, 8)
        .frame(height: 24)
        .background(ScreenshotStyle.chipBackground, in: ScreenshotStyle.chipShape)
        .overlay(ScreenshotStyle.chipShape.strokeBorder(ScreenshotStyle.chipBorder, lineWidth: 1))
        .dynamicTypeSize(...BadgeFont.largestSize)
    }
}

/// The screenshot's game: its title, "Custom game" for a custom one, else "Unknown game".
public func screenshotGameTitle(_ screenshot: Screenshot) -> String {
    screenshot.game.title ?? (screenshot.game.isCustom ? String(localized: "Custom game", bundle: #bundle) : String(localized: "Unknown game", bundle: #bundle))
}

#Preview("Screenshot cards") {
    let spoiler: Screenshot = {
        var shot = FakeData.screenshots[1]
        shot.isSpoiler = true
        return shot
    }()
    let mine: Screenshot = {
        var shot = FakeData.screenshots[0]
        shot.visibility = .friendsOnly
        return shot
    }()
    ScrollView {
        VStack(spacing: 20) {
            ScreenshotCard(screenshot: mine, onClick: {}, showComments: true, onLike: {})
            ScreenshotCard(screenshot: spoiler, onClick: {}, showComments: false)
            ScreenshotCard(screenshot: FakeData.screenshots[2], onClick: {}, showComments: true, showAuthor: true)
        }
    }
    .hydraUIPreview()
}
