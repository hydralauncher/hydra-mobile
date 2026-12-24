import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Android's `GameScreen`: the game's page, from the hero under a transparent bar down to its
/// details, with the library, favourite and review actions.
struct GamePage: View {
    let model: GameViewModel
    let ranking: GameRankingViewModel
    let recompilations: GameRecompilationsViewModel
    let reviewActions: ReviewActions

    @State private var bar = HeroBarState()
    @State private var topInset: CGFloat = 0
    @State private var statusBarHeight: CGFloat = 0
    @State private var accent = AccentColors.default
    @State private var matureRevealed = false
    @State private var logoFailed = false
    @State private var bookmarkPlayed = false
    @State private var coverOpen = false
    @State private var coverOrigin: CGRect?
    @State private var coverLifted = false
    @State private var optionsOpen = false
    @State private var pegiOpen = false
    @State private var debugOpen = DebugState()
    @State private var scroll = ScrollPosition(edge: .top)

    @Environment(\.navigate) private var navigate
    @Environment(\.stack) private var stack
    @Environment(\.account) private var account
    @Environment(\.toast) private var toast
    @Environment(\.signInSnackbar) private var promptSignIn
    @Environment(\.displayPreferences) private var display
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let details = model.uiState.details
        ZStack(alignment: .bottomTrailing) {
            HydraColors.background.ignoresSafeArea()
            switch model.uiState {
            case .loading:
                ScrollView { GameLoading() }
                    .scrollDisabled(true)
                    .ignoresSafeArea(edges: .top)
            case .notFound:
                EmptyState(icon: .search, title: String(localized: "Game not found", bundle: #bundle), message: String(localized: "This game isn't in the catalogue.", bundle: #bundle)) {
                    Button(String(localized: "Back", bundle: #bundle)) { dismiss() }.hydraButton(.outline, size: .regular)
                }
            case .error:
                EmptyState(icon: .info, title: String(localized: "Couldn't load this game", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                    Button(String(localized: "Retry", bundle: #bundle)) {
                        model.retry()
                        recompilations.retry()
                    }
                    .hydraButton(.primary, size: .regular)
                }
            case let .success(details, _):
                content(details)
            }
            if let details, details.game.shop == LibraryGame.classicsShop, !display.hideClassicsBookmark {
                // Along the bar's bottom edge, the top of the safe area.
                ClassicsStrip(fill: bar.fill(heroHeight: GameLayout.heroHeight))
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            // The review balloon takes the bottom while it shows.
            if model.fromSurprise && !(details.map { showsReviewPrompt($0) } ?? false) {
                Button {
                    model.rollSuggestion(on: stack)
                } label: {
                    Label(String(localized: "Next suggestion", bundle: #bundle), hydraIcon: .shuffle)
                }
                .hydraButton(.outline)
                .padding(16)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .background { WindowTopInsetReader { if statusBarHeight != $0 { statusBarHeight = $0 } } }
        .navigationTitle(details?.game.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(details) }
        .artworkAccent(details?.game.heroUrl, into: $accent)
        .reviewActionsHost(reviewActions)
        .reviewSheet(gameTitle: details?.game.title ?? "", composer: model.composer, onSubmit: submitReview)
        .sheet(isPresented: $optionsOpen) {
            if let details { GameOptionsSheet(title: details.game.title, onRemove: removeFromOptions) }
        }
        .sheet(isPresented: $pegiOpen) {
            if let pegi = details?.game.pegi { PegiSheet(rating: pegi) }
        }
        .matureGameDialog(
            isPresented: details.map { isMatureContentBlocked(adultOnly: $0.game.isAdultOnly, preferences: display, revealed: matureRevealed) } ?? false,
            gameTitle: details?.game.title ?? "",
            onContinue: { matureRevealed = true },
            onGoBack: { dismiss() }
        )
        .task {
            model.start()
            ranking.start()
            recompilations.start()
        }
        // Android re-checks on every resume and sign-in change: a review posted or deleted
        // elsewhere changes what the page offers.
        .onAppear { model.loadReviewed(signedIn: account.signedIn) }
        .onChange(of: account.signedIn) { _, signedIn in model.loadReviewed(signedIn: signedIn) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.loadReviewed(signedIn: account.signedIn) }
        }
        #if DEBUG
        .onChange(of: details != nil, initial: true) { _, loaded in
            if loaded { openDebugState() }
        }
        #endif
    }

    // MARK: Content

    private func content(_ details: GameDetails) -> some View {
        let blocked = isMatureContentBlocked(adultOnly: details.game.isAdultOnly, preferences: display, revealed: matureRevealed)
        let classic = details.game.shop == LibraryGame.classicsShop
        let classicsLayout = classic && !display.classicsUseHeroLayout
        let gate = reviewGate(details)
        let ownReview = details.reviews.contains { $0.isOwn }
        let showPrompt = showsReviewPrompt(details)
        let description = details.game.description.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero(details.game, classic: classic, classicsLayout: classicsLayout)
                GameTitle(
                    game: details.game,
                    showTitle: !classicsLayout && (details.game.logoUrl == nil || logoFailed),
                    inLibrary: details.inLibrary,
                    accent: accent,
                    onAddToLibrary: library.add,
                    playtimeMinutes: details.playtimeMinutes,
                    lastPlayedAt: details.lastPlayedAt,
                    manualPlaytime: details.manualPlaytime,
                    stats: details.stats
                )
                if !details.media.isEmpty {
                    MediaCarousel(
                        media: details.media,
                        autoplayMode: blocked ? .off : display.autoplayTrailers,
                        unmetered: model.unmetered,
                        openFullscreen: debugOpen.fullscreen
                    )
                    .padding(.top, GameLayout.sectionGap)
                }
                if details.achievementsTotal > 0 {
                    AchievementsSection(
                        achievements: details.achievements,
                        total: details.achievementsTotal,
                        inLibrary: details.inLibrary,
                        showCloudNote: model.showCloudNote,
                        onSeeAll: { navigate(.achievements(gameId: model.gameId)) }
                    )
                }
                if description != nil || !details.game.genres.isEmpty {
                    AboutSection(description: description, genres: details.game.genres, openExpanded: debugOpen.about)
                }
                if !recompilations.recompilations.isEmpty {
                    GameRecompilationsSection(recompilations: recompilations.recompilations) {
                        navigate(.recompilation(objectId: $0.objectId, slug: $0.slug))
                    }
                }
                if ranking.uiState.visible {
                    rankingSection(details.game)
                }
                if let preview = model.screenshots {
                    GameScreenshotsSection(
                        preview: preview,
                        onScreenshotClick: { navigate(ScreenshotBrowse.route($0, browse: $1)) },
                        onSeeAll: { navigate(.gameScreenshots(gameId: model.gameId, title: details.game.title, mine: preview.mine)) }
                    )
                }
                reviews(details, gate: gate, ownReview: ownReview)
                if !details.similar.isEmpty {
                    SimilarGamesSection(games: details.similar) { navigate(.game(gameId: $0)) }
                }
                if !details.languages.isEmpty {
                    LanguagesSection(languages: details.languages)
                }
                if let requirements = details.requirements {
                    RequirementsSection(requirements: requirements, openExpanded: debugOpen.requirements)
                }
                DetailsSection(game: details.game, regions: details.regions) { pegiOpen = true }
            }
            .padding(.bottom, 24)
        }
        // Floats over the page's bottom until answered; the page scrolls its end clear of it.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if showPrompt {
                    ReviewPromptBalloon(onLater: model.dismissReviewPrompt, onYes: { rate(0) })
                        .padding(.horizontal, 12)
                        .padding(.bottom, 16)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.default, value: showPrompt)
        }
        .scrollPosition($scroll)
        .fullScreenCover(isPresented: $coverOpen) {
            ClassicsCoverViewer(
                game: details.game,
                screenshots: details.media.filter { $0.type == .screenshot }.map { $0.thumbnailUrl.isEmpty ? $0.fullUrl : $0.thumbnailUrl },
                origin: coverOrigin,
                onSourceHiddenChange: { coverLifted = $0 },
                onDismiss: { showCover(false) }
            )
            .presentationBackground(.clear)
        }
        .trackHeroBar($bar, barBottom: topInset)
        .ignoresSafeArea(edges: .top)
        // At rest the bar floats over the artwork, which has its own scrim; the soft edge comes
        // in once content scrolls under the bar.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectHidden(bar.fill(heroHeight: GameLayout.heroHeight) < 1, for: .top)
        .matureCover(blocked, radius: 20, dim: 0.3)
        .onChange(of: details.game.logoUrl) { logoFailed = false }
    }

    @ViewBuilder
    private func hero(_ game: Game, classic: Bool, classicsLayout: Bool) -> some View {
        let bookmark = Group {
            if classic && !display.hideClassicsBookmark {
                // From the screen's own corner: the bands run under the status bar.
                ClassicsBookmark(
                    played: bookmarkPlayed,
                    statusBar: statusBarHeight,
                    visible: bar.scrolled < GameLayout.heroCollapse
                ) { bookmarkPlayed = true }
            }
        }
        if classicsLayout {
            ClassicsHero(
                game: game,
                bar: bar,
                coverHidden: coverLifted,
                onCoverTap: { showCover(true) },
                onCoverFrame: { coverOrigin = $0 }
            ) { bookmark }
        } else {
            GameHero(game: game, bar: bar, onLogoError: { logoFailed = true }) { bookmark }
        }
    }

    /// The cover viewer animates its own stage over the page, so the cover itself shows and hides
    /// without the system's slide.
    private func showCover(_ shown: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { coverOpen = shown }
    }

    private func rankingSection(_ game: Game) -> some View {
        GameRankingSection(
            state: ranking.uiState,
            onPeriod: ranking.setPeriod,
            onScope: ranking.setScope,
            onRetry: ranking.retry,
            onMetric: ranking.selectMetric,
            onProfileClick: { navigate(GameRoutes.profile($0)) },
            onViewFull: {
                navigate(GameRoutes.leaderboard(
                    gameId: ranking.gameId,
                    title: game.title,
                    coverUrl: game.coverUrl,
                    period: ranking.uiState.period,
                    scope: ranking.uiState.scope,
                    metricId: ranking.metricId
                ))
            }
        )
    }

    @ViewBuilder
    private func reviews(_ details: GameDetails, gate: ReviewGate, ownReview: Bool) -> some View {
        ReviewsHeader(
            summary: details.reviewSummary,
            onRate: gate.canRate && !ownReview ? rate : nil,
            locked: gate.locked && !ownReview
        )
        .padding(.top, GameLayout.sectionGap)
        if details.reviews.isEmpty {
            EmptyState(icon: .message, title: String(localized: "No reviews yet", bundle: #bundle), message: String(localized: "Be the first to review this game.", bundle: #bundle))
        } else {
            VStack(spacing: 8) {
                ForEach(details.reviews.prefix(GameLayout.previewReviews), id: \.id) { review in
                    ReviewCard(
                        review: review,
                        header: .author,
                        onHeaderClick: { navigate(GameRoutes.profile(review.author)) },
                        onClick: { navigate(GameRoutes.reviewThread(gameId: model.gameId, reviewId: review.id)) },
                        onVote: reviewActions.voteOn(review),
                        onDelete: reviewActions.deleteOf(review),
                        onReport: reviewActions.reportOf(review)
                    )
                }
                let count = max(details.reviewSummary.count, details.reviews.count)
                Button {
                    navigate(.reviews(gameId: model.gameId))
                } label: {
                    Text("See all \(count) reviews", bundle: #bundle).frame(maxWidth: .infinity)
                }
                .hydraButton(.outline)
                // Android: the last card's 4 below it plus the button's 8 above.
                .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
    }

    // MARK: Top bar

    @ToolbarContentBuilder
    private func toolbar(_ details: GameDetails?) -> some ToolbarContent {
        if let details {
            ToolbarItem(placement: .principal) {
                let shown = bar.title(top: GameLayout.titleTop)
                Text(details.game.title)
                    .font(HydraFont.titleMedium)
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
                    .opacity(shown)
                    .offset(y: (1 - shown) * 8)
                    .accessibilityHidden(shown < 0.5)
            }
            ToolbarItem(placement: .topBarTrailing) {
                HydraFavoriteButton(
                    favorite: details.isFavorite,
                    accessibilityLabel: details.isFavorite ? String(localized: "Remove from favorites", bundle: #bundle) : String(localized: "Add to favorites", bundle: #bundle),
                    isEnabled: account.signedIn,
                    size: .regular,
                    action: details.inLibrary ? library.toggleFavorite : library.addAsFavorite
                )
            }
            .sharedBackgroundVisibility(.hidden)
            if details.inLibrary {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "Game options", bundle: #bundle), systemImage: "ellipsis") { optionsOpen = true }
                        .labelStyle(.iconOnly)
                        .hydraIconButton(.glass, size: .regular)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }

    // MARK: Actions

    private var library: GameLibraryActions {
        GameLibraryActions(model: model, signedIn: account.signedIn, toast: toast, promptSignIn: promptSignIn)
    }

    private func removeFromOptions() {
        optionsOpen = false
        library.remove()
    }

    private func reviewGate(_ details: GameDetails) -> ReviewGate {
        reviewGateOf(details: details, signedIn: account.signedIn, hasReviewed: model.hasReviewed, promptDismissedAt: display.reviewPromptDismissedAt)
    }

    /// Android's `showReviewPrompt`: the gate allows it and the player hasn't reviewed it yet.
    private func showsReviewPrompt(_ details: GameDetails) -> Bool {
        reviewGate(details).showPrompt && !details.reviews.contains { $0.isOwn }
    }

    private func rate(_ score: Int) {
        if account.signedIn { model.openReview(score: score) } else { promptSignIn(String(localized: "Sign in to review games", bundle: #bundle)) }
    }

    private func submitReview() {
        Task {
            guard let posted = await model.submitReview() else { return }
            if posted { HydraHaptics.success() } else { HydraHaptics.error() }
            toast(posted ? Toast(String(localized: "Review submitted", bundle: #bundle), style: .success) : Toast(String(localized: "Couldn't post your review. Try again.", bundle: #bundle), style: .failure))
        }
    }

    // MARK: Debug

    /// What `-HydraOpen` asked to show once the page loaded.
    struct DebugState {
        var opened = false
        var fullscreen = false
        var about = false
        var requirements = false
    }

    #if DEBUG
    private func openDebugState() {
        guard !debugOpen.opened else { return }
        debugOpen.opened = true
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "HydraGameScroll") != nil {
            Task {
                try? await Task.sleep(for: .seconds(1))
                scroll.scrollTo(y: CGFloat(defaults.double(forKey: "HydraGameScroll")))
            }
        }
        for state in DebugOpen.states {
            switch state {
            case "game.reviewSheet": model.openReview(score: 4)
            case "game.options": optionsOpen = true
            case "game.pegi": pegiOpen = true
            case "game.fullscreen": debugOpen.fullscreen = true
            case "game.about": debugOpen.about = true
            case "game.requirements": debugOpen.requirements = true
            case "game.cover":
                Task {
                    // After the hero has reported where its cover sits.
                    try? await Task.sleep(for: .seconds(1))
                    showCover(true)
                }
            default: break
            }
        }
    }
    #endif
}

private struct GameOptionsSheet: View {
    let title: String
    let onRemove: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HydraDivider(color: HydraColors.border).padding(.bottom, 6)
            SheetActionItem(String(localized: "Remove from library", bundle: #bundle), systemImage: "trash", destructive: true, action: onRemove)
        }
        .padding(.bottom, 16)
        .fittedSheet { SheetTitle(title) }
    }
}

// MARK: - Previews

#if DEBUG
private struct GamePagePreview: View {
    let fixture: GameDebugFixture?
    let gameId: String
    let dependencies = HydraDependencies.fake()

    var body: some View {
        NavigationStack {
            GamePreviewScreen(gameId: gameId, fixture: fixture, dependencies: dependencies)
        }
        .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
        .preferredColorScheme(.dark)
    }
}

private struct GamePreviewScreen: View {
    @State private var model: GameViewModel
    @State private var ranking: GameRankingViewModel
    @State private var recompilations: GameRecompilationsViewModel
    @State private var actions: ReviewActions

    init(gameId: String, fixture: GameDebugFixture?, dependencies: HydraDependencies) {
        let catalogue = fixture.map { $0.catalogue(wrapping: dependencies.catalogue) } ?? dependencies.catalogue
        let model = GameViewModel(
            gameId: gameId, fromSurprise: false, catalogue: catalogue, library: dependencies.library,
            networkMonitor: dependencies.networkMonitor, screenshots: dependencies.screenshots,
            displayPreferences: dependencies.displayPreferences, cloud: dependencies.cloud
        )
        _model = State(initialValue: model)
        _ranking = State(initialValue: GameRankingViewModel(gameId: gameId, dependencies: dependencies))
        _recompilations = State(initialValue: GameRecompilationsViewModel(gameId: gameId, dependencies: dependencies))
        _actions = State(initialValue: ReviewActions(onVote: { _, _ in true }, onDelete: { _ in true }, onReport: { _, _, _ in .sent }))
    }

    var body: some View {
        GamePage(model: model, ranking: ranking, recompilations: recompilations, reviewActions: actions)
    }
}

#Preview("Loaded") { GamePagePreview(fixture: nil, gameId: FakeData.witcher.id) }
#Preview("Full") { GamePagePreview(fixture: .full, gameId: FakeData.witcher.id) }
#Preview("Bare") { GamePagePreview(fixture: .bare, gameId: FakeData.witcher.id) }
#Preview("Classic") { GamePagePreview(fixture: nil, gameId: FakeData.classic.id) }
#Preview("Loading") { GamePagePreview(fixture: .loading, gameId: FakeData.witcher.id) }
#Preview("Error") { GamePagePreview(fixture: .error, gameId: FakeData.witcher.id) }
#Preview("Not found") { GamePagePreview(fixture: .notFound, gameId: FakeData.witcher.id) }
#endif
