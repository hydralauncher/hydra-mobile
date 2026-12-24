import SwiftUI
import HydraDesign
import HydraModel
import HydraData

// Android's SocialUi.kt: review cards and their parts, the blocked-user notice, souvenir tiers.

/// What a review card leads with: who wrote it (the game page) or which game (profiles).
public enum ReviewHeader: String, Sendable, CaseIterable {
    case author, game
}

/// Review card shared by the game page (author header) and profiles (game header). Scores stay
/// white, like desktop. With `onClick` the card opens the review's thread.
public struct ReviewCard: View {
    private let review: Review
    private let header: ReviewHeader
    private let onHeaderClick: @MainActor () -> Void
    private let onClick: (@MainActor () -> Void)?
    private let onVote: (@MainActor (Vote) -> Void)?
    private let onDelete: (@MainActor () -> Void)?
    private let onReport: (@MainActor () -> Void)?
    @State private var blockedShown = false
    @State private var confirmDelete = false

    public init(
        review: Review,
        header: ReviewHeader,
        onHeaderClick: @escaping @MainActor () -> Void = {},
        onClick: (@MainActor () -> Void)? = nil,
        onVote: (@MainActor (Vote) -> Void)? = nil,
        onDelete: (@MainActor () -> Void)? = nil,
        onReport: (@MainActor () -> Void)? = nil
    ) {
        self.review = review
        self.header = header
        self.onHeaderClick = onHeaderClick
        self.onClick = onClick
        self.onVote = onVote
        self.onDelete = onDelete
        self.onReport = onReport
    }

    public var body: some View {
        Group {
            if review.isBlocked && !blockedShown {
                BlockedNotice(String(localized: "Review from blocked user", bundle: #bundle)) { blockedShown = true }
            } else {
                card
            }
        }
        .onChange(of: review.id) {
            blockedShown = false
            confirmDelete = false
        }
    }

    private var card: some View {
        HydraCard(padding: 14) {
            Button(action: onHeaderClick) { headerRow }
                .buttonStyle(.plain)
            if let name = review.recompilationName {
                MetaItem(icon: .monitor, text: String(localized: "Played with \(name)", bundle: #bundle)).padding(.top, 8)
            }
            TranslatableBody(
                key: review.id,
                content: review.content,
                originalContent: review.originalContent,
                originalLanguage: review.originalLanguage,
                style: HydraFont.body,
                lineSpacing: 3,
                collapsedMaxLines: 3
            )
            .padding(.top, 10)
            HydraDivider().padding(.top, 12)
            footer.padding(.top, 10)
        }
        // The card opens the thread; its buttons keep their own taps and stay reachable by VoiceOver.
        .contentShape(.rect)
        .onTapGesture { onClick?() }
        // Android's card is clickable, with its "Open review" label, only when there's a thread to open.
        .accessibilityActions {
            if let onClick { Button(String(localized: "Open review", bundle: #bundle), action: onClick) }
        }
        .alert(String(localized: "Delete your review?", bundle: #bundle), isPresented: $confirmDelete) {
            Button(String(localized: "Delete review", bundle: #bundle), role: .destructive) { onDelete?() }
            Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
        } message: {
            Text("Your review and every reply to it will be removed. This can't be undone.", bundle: #bundle)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 12) {
            switch header {
            case .author: UserAvatar(user: review.author, size: 40)
            case .game: GameCover(url: review.game.coverUrl, width: 32, cornerRadius: HydraRadius.extraSmall, classic: review.game.isClassic)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(header == .author ? review.author.displayName : review.game.title)
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(formatReviewDate(review.createdAt))
                        .font(Font.caption)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 10) {
                    ReviewScoreTag(score: review.score)
                    if review.playtimeMinutes > 0 {
                        MetaItem(icon: .clock, text: String(localized: "Played for \(formatPlaytime(review.playtimeMinutes))", bundle: #bundle))
                    }
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var footer: some View {
        HStack(spacing: onVote != nil ? 8 : 16) {
            ReviewCount(
                icon: review.myVote == .up ? .thumbsUpFilled : .thumbsUp,
                text: "\(review.upvotes)",
                description: String(localized: "\(review.upvotes) upvotes", bundle: #bundle),
                highlighted: review.myVote == .up,
                onClick: voteAction(.up)
            )
            ReviewCount(
                icon: review.myVote == .down ? .thumbsDownFilled : .thumbsDown,
                text: "\(review.downvotes)",
                description: String(localized: "\(review.downvotes) downvotes", bundle: #bundle),
                highlighted: review.myVote == .down,
                onClick: voteAction(.down)
            )
            Spacer(minLength: 0)
            if review.isBlocked {
                Button(String(localized: "Hide", bundle: #bundle)) { blockedShown = false }
                    .hydraButton(.text, size: .small)
            }
            if header == .author, let onClick {
                Button(action: onClick) {
                    Label(reviewRepliesLabel(review.replyCount), hydraIcon: .message)
                }
                .hydraButton(.text(color: HydraColors.muted), size: .small)
            }
            if onDelete != nil || onReport != nil { optionsMenu }
        }
    }

    private func voteAction(_ choice: Vote) -> (@MainActor () -> Void)? {
        guard let onVote else { return nil }
        return { onVote(choice) }
    }

    private var optionsMenu: some View {
        Menu {
            if let onReport {
                Button(action: onReport) { Label(String(localized: "Report review", bundle: #bundle), hydraIcon: .flag) }
            }
            if onDelete != nil {
                Button(role: .destructive) { confirmDelete = true } label: { Label(String(localized: "Delete review", bundle: #bundle), hydraIcon: .trash) }
            }
        } label: {
            Label(String(localized: "Review options", bundle: #bundle), hydraIcon: .moreVertical)
        }
        .menuStyle(.button)
        .hydraIconButton(.plain)
    }
}

/// "3 replies", "1 reply", or "Reply" before anyone has.
func reviewRepliesLabel(_ count: Int) -> String {
    count > 0 ? String(localized: "\(count) replies", bundle: #bundle) : String(localized: "Reply", bundle: #bundle)
}

/// "4/5" with a star, outlined.
public struct ReviewScoreTag: View {
    private let score: Int

    public init(score: Int) {
        self.score = score
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
        HStack(spacing: 3) {
            HydraIconImage(.starFilled).font(.system(size: 10, weight: .semibold))
            Text(verbatim: "\(score)/5").font(HydraFont.labelSmall.weight(.bold))
        }
        .foregroundStyle(HydraColors.muted)
        .padding(.horizontal, 6)
        .frame(height: 20)
        .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
        .dynamicTypeSize(...BadgeFont.largestSize)
        .accessibilityElement(children: .combine)
    }
}

/// A review's date, Java's `DateFormat.MEDIUM`: "Dec 15, 2025". Like Android it follows the
/// device's language ("15 de dez. de 2025"), not the app's English.
public func formatReviewDate(_ epochMillis: Int64, locale: Locale = DeviceLocale.current, timeZone: TimeZone = .current) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: Date(epochMillis: epochMillis))
}

/// Stands in for a blocked user's review or reply until the person asks to see it.
public struct BlockedNotice: View {
    private let text: String
    private let onShow: @MainActor () -> Void

    public init(_ text: String, onShow: @escaping @MainActor () -> Void) {
        self.text = text
        self.onShow = onShow
    }

    public var body: some View {
        HydraCard(padding: EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 4)) {
            HStack(spacing: 10) {
                HydraIconImage(.ban).font(.system(size: 14, weight: .medium))
                Text(text)
                    .font(HydraFont.bodySmall)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(String(localized: "Show", bundle: #bundle), action: onShow).hydraButton(.text)
            }
            .foregroundStyle(HydraColors.secondary)
        }
    }
}

/// A count under a review; `highlighted` marks your own vote. With `onClick` it's a toggle.
private struct ReviewCount: View {
    let icon: HydraIcon
    let text: String
    let description: String
    var highlighted = false
    var onClick: (@MainActor () -> Void)?
    @Environment(\.account) private var account

    var body: some View {
        let color = highlighted ? Color.white : onClick != nil ? HydraColors.body : HydraColors.secondary
        let label = HStack(spacing: 6) {
            HydraIconImage(icon).font(.system(size: 14, weight: .medium))
            Text(text).font(HydraFont.bodySmall.weight(.semibold))
        }
        .foregroundStyle(color)
        if let onClick {
            let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
            Button {
                HydraHaptics.vote(wasOn: highlighted, signedIn: account.signedIn)
                onClick()
            } label: {
                label
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(highlighted ? HydraColors.indicator : .clear, in: shape)
                    .overlay(shape.strokeBorder(highlighted ? Color.white : HydraColors.border, lineWidth: 1))
                    .padding(.vertical, 4)
                    .contentShape(.rect)
            }
            .buttonStyle(PressHighlightStyle(shape: shape, insets: EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)))
            .padding(.vertical, -4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(description)
            .accessibilityAddTraits(highlighted ? [.isToggle, .isSelected] : [.isToggle])
            .hydraAnimation(HydraMotion.quick, value: highlighted)
        } else {
            label
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(description)
        }
    }
}

/// "Platinum" on the cyan gradient or "Rare" in amber; nothing for ordinary souvenirs.
public struct SouvenirTierPill: View {
    private let souvenir: Souvenir

    public init(souvenir: Souvenir) {
        self.souvenir = souvenir
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
        if souvenir.isPlatinum {
            pill(String(localized: "Platinum", bundle: #bundle), ink: HydraColors.platinumInk).background(platinumGradient, in: shape)
        } else if souvenir.isRare {
            pill(String(localized: "Rare", bundle: #bundle), ink: HydraColors.rare).background(HydraColors.rareTint, in: shape)
        }
    }

    private func pill(_ text: String, ink: Color) -> some View {
        Text(text)
            .font(BadgeFont.bold)
            .tracking(0.2)
            .foregroundStyle(ink)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .dynamicTypeSize(...BadgeFont.largestSize)
    }
}

// MARK: - Previews

enum SocialPreviews {
    static let blocked: Review = {
        var review = FakeData.reviews[1]
        review.isBlocked = true
        return review
    }()

    static let translated: Review = {
        var review = FakeData.reviews[0]
        review.originalLanguage = "pt"
        review.originalContent = "<p>Um dos melhores roguelikes já feitos.</p>"
        review.myVote = .up
        review.recompilationName = "Ship of Harkinian"
        return review
    }()

    static func souvenir(platinum: Bool = false, rare: Bool = false, adultOnly: Bool = false) -> Souvenir {
        Souvenir(
            id: platinum ? "sv-plat" : rare ? "sv-rare" : "sv-1",
            game: FakeData.summary(FakeData.hades),
            achievementName: platinum ? "Is There No Escape?" : "Chthonic Colleagues",
            achievementDescription: "Escape the Underworld for the first time.",
            achievementIconUrl: FakeData.hades.iconUrl ?? FakeData.hades.coverUrl,
            screenshotUrl: FakeData.hades.heroUrl ?? FakeData.hades.coverUrl,
            likes: platinum ? 12 : 1,
            capturedAt: FakeData.now - 2 * FakeData.day,
            unlockedAt: FakeData.now - 2 * FakeData.day,
            likedByMe: platinum,
            isRare: rare,
            isPlatinum: platinum,
            isAdultOnly: adultOnly,
            gameIconUrl: FakeData.hades.iconUrl
        )
    }
}

#Preview("Review cards") {
    ScrollView {
        VStack(spacing: 12) {
            ReviewCard(review: SocialPreviews.translated, header: .author, onClick: {}, onVote: { _ in }, onReport: {})
            ReviewCard(review: FakeData.reviews[1], header: .game, onVote: nil, onDelete: {})
            ReviewCard(review: SocialPreviews.blocked, header: .author, onClick: {})
        }
    }
    .hydraUIPreview()
}

#Preview("Social bits") {
    VStack(alignment: .leading, spacing: 12) {
        ReviewScoreTag(score: 4)
        BlockedNotice("Reply from blocked user") {}
        HStack {
            SouvenirTierPill(souvenir: SocialPreviews.souvenir(platinum: true))
            SouvenirTierPill(souvenir: SocialPreviews.souvenir(rare: true))
        }
    }
    .hydraUIPreview()
}
