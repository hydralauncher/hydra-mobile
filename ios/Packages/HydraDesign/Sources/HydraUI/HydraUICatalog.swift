import SwiftUI
import HydraDesign
import HydraModel
import HydraData

/// Every HydraUI composite on fake data, on Hydra's background: the shared pieces features build
/// screens from (core/ui on Android). A preview, and a screen a debug build can push.
public struct HydraUICatalog: View {
    private let sections: [UICatalogSection]

    /// `only` limits the catalog to the sections with these ids (`library`, `reviews`, `gallery`…),
    /// for snapshots; nil shows them all.
    public init(only: [String]? = nil) {
        sections = only.map { ids in UICatalogSection.allCases.filter { ids.contains($0.rawValue) } } ?? UICatalogSection.allCases
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(sections) { section in
                        SectionHeader(section.title)
                        section.content
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                    }
                }
                .padding(.bottom, 32)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollToTopOnTabReselect()
            .background(HydraColors.background)
            .navigationTitle("HydraUI")
            .navigationSubtitle("\(sections.count) sections")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { CatalogSortAction() }
            }
        }
        .foregroundStyle(HydraColors.muted)
        .tint(HydraColors.muted)
        .preferredColorScheme(.dark)
    }
}

/// The catalog's sections, separately renderable for snapshots.
enum UICatalogSection: String, CaseIterable, Identifiable {
    case library, badges, users, reviews, screenshots, gallery, leaderboard, tested, sheets, rows, account, mature

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library: "Covers & library cards"
        case .badges: "Badges & meta"
        case .users: "Avatars & activity"
        case .reviews: "Reviews"
        case .screenshots: "Screenshots"
        case .gallery: "Gallery viewer"
        case .leaderboard: "Leaderboard"
        case .tested: "Tested medals"
        case .sheets: "Sort & filter sheet"
        case .rows: "Row paging"
        case .account: "Sign-in prompt"
        case .mature: "Mature content"
        }
    }

    @MainActor @ViewBuilder
    var content: some View {
        switch self {
        case .library: LibrarySample()
        case .badges: BadgesSample()
        case .users: UsersSample()
        case .reviews: ReviewsSample()
        case .screenshots: ScreenshotsSample()
        case .gallery: GallerySample()
        case .leaderboard: LeaderboardSample()
        case .tested: TestedSample()
        case .sheets: SheetSample()
        case .rows: RowsSample()
        case .account: SignInPrompt(icon: .library, title: "Sign in to see your library", message: "Your games, collections and playtime live in your Hydra account.")
        case .mature: MatureSample()
        }
    }
}

private struct CatalogSortAction: View {
    @State private var active = true

    var body: some View {
        SortFilterAction(active: active) { active.toggle() }
    }
}

private struct LibrarySample: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                GameCover(url: FakeData.hades.coverUrl, width: 56)
                GameCover(url: FakeData.eldenRing.coverUrl, width: 40, cornerRadius: HydraRadius.extraSmall)
                GameCover(url: "", width: 40)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                LibraryGameCard(entry: GamePreviews.hades, onClick: {}, onLongClick: {})
                LibraryGameCard(entry: GamePreviews.celeste, onClick: {}, onLongClick: nil)
                LibraryGameCard(entry: GamePreviews.witcher, onClick: {}, onLongClick: {})
                LibraryGameCard(entry: GamePreviews.classic, onClick: {}, onLongClick: {}, playingNow: true)
            }
            LibraryGameLargeCard(entry: GamePreviews.hades, onClick: {})
            LibraryGameLargeCard(entry: GamePreviews.classic, onClick: {}, height: 150)
        }
    }
}

private struct BadgesSample: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                PlaytimeBadge(minutes: 45, short: true)
                PlaytimeBadge(minutes: 1_480, short: false)
                PlaytimeBadge(minutes: 300, short: false, manual: true)
                PlayingBadge()
            }
            HStack(spacing: 12) {
                MetaItem(icon: .clock, text: "Played for 24h")
                MetaItem(icon: .monitor, text: "Played with Ship of Harkinian")
            }
            HStack(spacing: 8) {
                ReviewScoreTag(score: 5)
                SouvenirTierPill(souvenir: SocialPreviews.souvenir(platinum: true))
                SouvenirTierPill(souvenir: SocialPreviews.souvenir(rare: true))
                YouChip()
            }
        }
    }
}

private struct UsersSample: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                UserAvatar(user: FakeData.me, presence: .inGame)
                UserAvatar(user: FakeData.ana, presence: .online)
                UserAvatar(user: FakeData.bruno, presence: .offline)
                UserAvatar(user: FakeData.carla)
                UserAvatar(user: FakeData.stranger, size: 56, cornerRadius: HydraRadius.medium)
            }
            GameActivityLine(currentGame: CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 42))
            GameActivityLine(currentGame: CurrentGame(game: FakeData.summary(FakeData.witcher), sessionMinutes: 135), iconSize: 16)
        }
    }
}

private struct ReviewsSample: View {
    @State private var reviewActions = ReviewActions(
        onVote: { _, _ in true },
        onDelete: { _ in true },
        onReport: { _, _, _ in .sent }
    )

    var body: some View {
        VStack(spacing: 12) {
            let translated = SocialPreviews.translated
            ReviewCard(
                review: translated, header: .author, onClick: {},
                onVote: reviewActions.voteOn(translated), onDelete: reviewActions.deleteOf(translated),
                onReport: { reviewActions.reportOf(translated)?() }
            )
            ReviewCard(review: FakeData.reviews[1], header: .game, onDelete: {})
            ReviewCard(review: SocialPreviews.blocked, header: .author, onClick: {})
            BlockedNotice("Reply from blocked user") {}
        }
        .reviewActionsHost(reviewActions)
    }
}

private struct ScreenshotsSample: View {
    var body: some View {
        let mine: Screenshot = {
            var shot = FakeData.screenshots[0]
            shot.visibility = .private
            return shot
        }()
        let spoiler: Screenshot = {
            var shot = FakeData.screenshots[1]
            shot.isSpoiler = true
            return shot
        }()
        VStack(spacing: 16) {
            ScreenshotCard(screenshot: mine, onClick: {}, showComments: true, onLike: {})
            ScreenshotCard(screenshot: spoiler, onClick: {}, showComments: false)
            ScreenshotCard(screenshot: FakeData.screenshots[2], onClick: {}, showComments: true, showAuthor: true)
        }
    }
}

private struct GallerySample: View {
    @State private var selection: String?

    private var items: [GalleryItem] {
        [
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
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items) { item in
                Button { selection = item.key } label: {
                    RemoteImage(item.thumbnailUrl)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .clipShape(.rect(cornerRadius: HydraRadius.extraSmall))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open in gallery")
            }
        }
        .galleryViewer(
            items: items,
            selection: $selection,
            actions: GalleryViewerActions(
                onSouvenirLike: { _ in }, onScreenshotLike: { _ in }, onScreenshotComments: { _ in },
                onScreenshotDetails: { _ in }, onVisibilityClick: { _ in }, onDeleteClick: { _ in }, onGameClick: { _ in }
            )
        )
    }
}

private struct LeaderboardSample: View {
    var body: some View {
        let users = FakeData.users.map { LeaderboardUser(id: $0.id, displayName: $0.displayName, avatarUrl: $0.avatarUrl, bannerUrl: nil) }
        VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                let seconds = Double(180_000 - index * 60_000)
                LeaderboardRow(
                    entry: LeaderboardEntry(rank: index + 1, value: seconds, user: users[index + 1]),
                    value: leaderboardValue(.duration, seconds),
                    isViewer: false, onClick: {}, medal: true, tinted: true,
                    subtitle: index == 0 ? "Up 2 places" : nil
                )
            }
            RankGapMarker()
            LeaderboardRow(
                entry: LeaderboardEntry(rank: 42, value: 1_234, user: users[0]),
                value: leaderboardValue(.count, 1_234), isViewer: true, onClick: {}
            )
        }
    }
}

private struct TestedSample: View {
    var body: some View {
        HStack(spacing: 14) {
            ForEach(TestedLevel.allCases, id: \.self) { level in
                VStack(spacing: 4) {
                    TestedMedal(level: level, size: 28)
                    Text(testedLevelLabel(level)).font(HydraFont.labelSmall).foregroundStyle(HydraColors.body)
                }
            }
        }
    }
}

private struct SheetSample: View {
    @State private var sort = "Recently played"
    @State private var favoritesFirst = true
    @State private var reporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetTitle("Sort & filter", subtitle: "4 games") {
                Button("Reset") {}.hydraButton(.text, size: .small)
            }
            .padding(.leading, -24)
            SheetSection("Sort by") {
                ForEach(["Recently played", "Playtime", "Name", "Achievements"], id: \.self) { option in
                    SheetChip(option, selected: sort == option) { sort = option }
                }
            }
            SheetSection("Show") {
                SheetChip("Favorites first", selected: favoritesFirst, onClick: { favoritesFirst.toggle() }, icon: .heart, role: .checkbox)
                SheetChip(FakeData.collections[0].name, selected: false, onClick: {}, icon: .folder, onLongClick: {}, onLongClickLabel: "Collection options")
            } action: {
                Button("Manage") {}.hydraButton(.text, size: .small)
            }
            Button("Report a review") { reporting = true }.hydraButton(.outline)
        }
        .hydraSheet(isPresented: $reporting) {
            ReviewReportSheet(forReply: false, onDismiss: {}) { _, _ in reporting = false }
        }
    }
}

private struct RowsSample: View {
    @State private var pager = RowPagerState()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Recently played").font(HydraFont.titleMedium)
                Spacer()
                RowPageButtons(state: pager)
            }
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(Array((FakeData.games + FakeData.games).enumerated()), id: \.offset) { _, game in
                        GameCover(url: game.coverUrl, width: 96)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .rowPager(pager)
        }
    }
}

private struct MatureSample: View {
    @State private var revealed = false
    @State private var asking = false

    var body: some View {
        let blocked = isMatureContentBlocked(adultOnly: true, preferences: DisplayPreferences(), revealed: revealed)
        RemoteImage(FakeData.eldenRing.heroUrl, placeholderColor: HydraColors.surfaceHigh)
            .frame(height: 160)
            .clipShape(.rect(cornerRadius: HydraRadius.card))
            .matureCover(blocked, radius: 20, dim: 0.3)
            .overlay {
                if blocked {
                    Button("Show") { asking = true }.hydraButton(.outline)
                }
            }
            .matureGameDialog(isPresented: asking && blocked, gameTitle: FakeData.eldenRing.title) {
                revealed = true
                asking = false
            } onGoBack: {
                asking = false
            }
    }
}

#Preview("HydraUI") {
    HydraUICatalog()
}

#Preview("HydraUI, accessibility size") {
    HydraUICatalog()
        .dynamicTypeSize(.accessibility2)
}
