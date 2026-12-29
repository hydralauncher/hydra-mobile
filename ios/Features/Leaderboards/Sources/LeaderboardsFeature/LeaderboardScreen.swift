import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let skeletonRows = 5
private let rowHeight: CGFloat = 56
private let timelineHeight: CGFloat = 202

/// One metric's board, global or a game's. Entry point the app target routes to. Keep this
/// initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug): `leaderboards.report` opens the report sheet for the first
/// player who isn't the viewer; the load states are listed on `LeaderboardsScreen`.
public struct LeaderboardScreen: View {
    @State private var model: BoardViewModel

    public init(period: String, scope: String, metricId: String, gameId: String?, title: String, coverURL: URL?, dependencies: HydraDependencies) {
        var repository = dependencies.leaderboards
        #if DEBUG
        repository = DebugLeaderboardState.wrap(repository)
        #endif
        _model = State(initialValue: BoardViewModel(
            period: period, scope: scope, metricId: metricId, gameId: gameId, title: title, coverURL: coverURL,
            repository: repository, session: dependencies.session
        ))
    }

    public var body: some View {
        BoardContent(model: model)
            .task { await model.start() }
    }
}

private struct ReportTarget: Identifiable {
    let entry: LeaderboardEntry
    var id: String { entry.user.id }
}

struct BoardContent: View {
    let model: BoardViewModel
    @Environment(\.navigate) private var navigate
    @Environment(\.stack) private var stack
    @Environment(\.selectTab) private var selectTab
    @Environment(\.toast) private var toast
    @State private var reporting: ReportTarget?
    @State private var now = Date()

    private var bundle: LeaderboardBundle? { model.boards.value }
    private var metric: LeaderboardMetric? {
        bundle.flatMap { bundle in bundle.metrics.first { $0.id == model.metricId } ?? bundle.metrics.first }
    }
    private var board: Leaderboard? { metric.flatMap { bundle?.boards[$0.id] } }

    var body: some View {
        let players = board?.players(me: model.me) ?? []
        let mine = players.first { $0.user.id == model.me?.id }
        Group {
            if case .adultContentHidden = model.boards {
                AdultContentHiddenState()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        BoardHero(model: model, metric: metric, onGameClick: openGame) { hero(players: players, mine: mine) }
                        content(players: players, mine: mine)
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .background(HydraColors.background)
        .navigationBarTitleDisplayMode(.inline)
        .rankingToolbar(signedIn: model.signedIn)
        .weekClock(weekRange(board.map { [$0] } ?? []), now: $now, onWeekEnd: { if model.filters.period == .week { model.retry() } })
        .task {
            // A fresh subscription each time the board shows: outcomes that arrived while it was
            // covered (a profile pushed on top) wait in the model, as in Android's buffered channel.
            for await outcome in model.reportOutcomes.stream() {
                toast(Toast(reportOutcomeText(outcome), style: outcome == .sent ? .success : .failure))
            }
        }
        #if DEBUG
        .task(id: model.boards.isReady && model.me != nil) {
            guard DebugOpen.contains("leaderboards.report"), reporting == nil,
                  let entry = players.first(where: { $0.user.id != model.me?.id }) else { return }
            reporting = ReportTarget(entry: entry)
        }
        #endif
        .hydraSheet(item: $reporting) { target in
            if let metric {
                ReportCheaterSheet(entry: target.entry, metric: metric, period: model.filters.period) { details in
                    model.report(
                        target.entry,
                        context: LeaderboardReportContext(metric: metric.id, period: model.filters.period, scope: model.filters.scope, gameId: model.game?.id),
                        description: details
                    )
                    reporting = nil
                } onDismiss: { reporting = nil }
            }
        }
    }

    /// Android's `navigateBackToGame`: back to the game page when the board was opened from it,
    /// else a new one.
    private func openGame(_ id: String) {
        stack.back(to: { route in
            if case let .game(gameId, _) = route { gameId == id } else { false }
        }, orPush: .game(gameId: id))
    }

    private func openProfile(_ user: LeaderboardUser) {
        let summary = user.toSummary()
        navigate(.profile(userId: summary.id, displayName: summary.displayName, avatarURL: summary.avatarUrl.flatMap(URL.init(string:)), isCloudSubscriber: summary.isCloudSubscriber))
    }

    @ViewBuilder private func hero(players: [LeaderboardEntry], mine: LeaderboardEntry?) -> some View {
        if model.boards.isLoading {
            Color.clear.frame(height: timelineHeight)
        } else if let metric, let board, !board.entries.isEmpty {
            if let mine {
                BoardTimeline(
                    timeline: timeline(players: players, mine: mine, total: board.playerCount(scope: model.filters.scope)),
                    metric: metric,
                    onPlayerClick: openProfile
                )
            } else if model.me != nil {
                Text(unrankedText(metric.id, nobodyYet: false, oneGame: model.game != nil))
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }
        }
    }

    @ViewBuilder private func content(players: [LeaderboardEntry], mine: LeaderboardEntry?) -> some View {
        switch model.boards {
        case .loading:
            ForEach(0..<skeletonRows, id: \.self) { _ in
                SkeletonRow(height: rowHeight).padding(.horizontal, 16).padding(.top, 8)
            }
        case .failed, .unavailable, .adultContentHidden:
            BoardFailure(load: model.boards, onRetry: model.retry)
        case .ready:
            if let metric, let board {
                if board.entries.isEmpty || (model.filters.scope == .friends && board.others(than: model.me?.id).isEmpty) {
                    EmptyBoard(model: model, onFindFriends: { selectTab(.friends) }, onLibrary: { selectTab(.library) }, onGame: openGame)
                } else {
                    rankingRows(players: players, metric: metric, mine: mine)
                }
            } else {
                BoardEmpty(title: String(localized: "No ranking for this game", bundle: #bundle), message: String(localized: "This game doesn't have a ranking yet.", bundle: #bundle))
            }
        }
    }

    @ViewBuilder private func rankingRows(players: [LeaderboardEntry], metric: LeaderboardMetric, mine: LeaderboardEntry?) -> some View {
        let shown = players.shownRows(myRank: mine?.rank, extra: model.extraRows)
        let best = players.first?.value ?? 0
        let canReport = model.features.reports && model.signedIn && model.me != nil
        Text("Ranking", bundle: #bundle)
            .font(HydraFont.titleMedium.weight(.bold))
            .foregroundStyle(HydraColors.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 16).padding(.trailing, 16).padding(.top, 12).padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
        ForEach(Array(shown.enumerated()), id: \.element.user.id) { index, entry in
            let isViewer = entry.user.id == mine?.user.id
            VStack(spacing: 8) {
                if index > 0, entry.rank > shown[index - 1].rank + 1 { RankGapMarker() }
                PlayerRow(
                    entry: entry,
                    value: metricValue(metric, entry.value),
                    share: best > 0 ? min(max(entry.value / best, 0), 1) : 0,
                    isViewer: isViewer,
                    onClick: { openProfile(entry.user) },
                    onReport: canReport && !isViewer ? { reporting = ReportTarget(entry: entry) } : nil
                )
            }
            .padding(.horizontal, 16)
        }
        if shown.count < players.count {
            Button(String(localized: "Load more", bundle: #bundle), action: model.showMore)
                .hydraButton(.outline, size: .regular)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
    }
}

// MARK: - Hero

private struct BoardHero<Content: View>: View {
    let model: BoardViewModel
    let metric: LeaderboardMetric?
    let onGameClick: (String) -> Void
    @ViewBuilder let content: Content

    var body: some View {
        let game = model.game
        let cover = game?.coverUrl.flatMap { $0.isEmpty ? nil : $0 }
        let metricName = metric.map(metricTitle) ?? metricTitle(model.metricId, label: "")
        let friends = model.filters.scope == .friends
        let span = switch model.filters.period {
        case .week: friends ? String(localized: "This week among friends", bundle: #bundle) : String(localized: "This week", bundle: #bundle)
        case .allTime: friends ? String(localized: "All time among friends", bundle: #bundle) : String(localized: "All time", bundle: #bundle)
        }
        let heading = HStack(alignment: .bottom, spacing: 12) {
            if let game, let cover {
                GameCover(url: cover, width: 56, cornerRadius: 4, classic: Game.isClassic(id: game.id))
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 8)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(game?.title ?? metricName)
                    .font(HydraFont.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Text(game == nil ? span : "\(metricName) \(span.prefix(1).lowercased() + span.dropFirst())")
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 28) {
                // Only a game's hero opens something (Android's `clickable(onClickLabel = "Open game
                // page")`); a metric's is a plain heading, not a button that does nothing.
                if let game {
                    Button { onGameClick(game.id) } label: { heading.contentShape(.rect) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityHint(String(localized: "Open game page", bundle: #bundle))
                } else {
                    heading
                }
                content
            }
            .padding(.top, 8)
            .padding(.bottom, game == nil ? 48 : 32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { if let cover { GameBackdrop(url: cover) } }
            .clipped()
            HydraDivider(color: HydraColors.border)
        }
    }
}

/// The cover, enlarged and blurred behind the title, fading into the page at the top and bottom.
private struct GameBackdrop: View {
    let url: String

    var body: some View {
        GeometryReader { proxy in
            RemoteImage(url, placeholderColor: .clear)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .scaleEffect(1.12)
                .saturation(1.15)
                .opacity(0.9)
                .blur(radius: 14)
                .overlay {
                    LinearGradient(stops: [
                        .init(color: HydraColors.background.opacity(0.25), location: 0),
                        .init(color: HydraColors.background.opacity(0.45), location: 0.6),
                        .init(color: HydraColors.background.opacity(0.8), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
                // Android's TopFade: the first 120 pt melt into the page, so the cover rises out of
                // the bar instead of starting on a hard edge under it.
                .overlay(alignment: .top) {
                    LinearGradient(stops: [
                        .init(color: HydraColors.background, location: 0),
                        .init(color: HydraColors.background.opacity(0.85), location: 0.18),
                        .init(color: HydraColors.background.opacity(0.5), location: 0.45),
                        .init(color: HydraColors.background.opacity(0.18), location: 0.75),
                        .init(color: HydraColors.background.opacity(0), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                    .frame(height: 120)
                }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Rows

private struct PlayerRow: View {
    let entry: LeaderboardEntry
    let value: String
    let share: Double
    let isViewer: Bool
    let onClick: () -> Void
    let onReport: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The rank pill's text line, to push the row's content down by what the pill grows with
    /// larger type (Android's `pillOverflow`).
    @ScaledMetric(relativeTo: .caption2) private var pillText: CGFloat = 18

    var body: some View {
        let stacked = typeSize >= .xxxLarge
        let pillOverflow = max(pillText - 18, 0)
        ZStack(alignment: .topLeading) {
            Button(action: onClick) {
                HStack(spacing: 12) {
                    UserAvatar(user: entry.user.toSummary(), size: 32)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(entry.user.displayName)
                                .font(HydraFont.titleSmall.weight(.bold))
                                .foregroundStyle(HydraColors.muted)
                                .lineLimit(stacked ? 2 : 1)
                            if isViewer { YouChip() }
                        }
                        ShareBar(share: share, isViewer: isViewer)
                        if stacked { amount }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !stacked { amount.frame(minWidth: 56, alignment: .trailing) }
                }
                .padding(.leading, 12).padding(.trailing, 16).padding(.top, 4 + pillOverflow).padding(.bottom, stacked ? 8 : 0)
                .frame(maxWidth: .infinity, minHeight: rowHeight)
                .background(isViewer ? BoardStyle.rowHighlight : BoardStyle.rowSurface)
                .clipShape(BoardStyle.rowShape)
                .overlay(BoardStyle.rowShape.strokeBorder(BoardStyle.rowOutline, lineWidth: 1))
                .contentShape(BoardStyle.rowShape)
            }
            .buttonStyle(RowPressStyle())
            .padding(.top, 8)
            .reportMenu(onReport)
            .accessibilityValue(rankText(entry.rank))
            RankPill(rank: entry.rank).offset(x: 8, y: -3).accessibilityHidden(true)
        }
    }

    private var amount: some View {
        Text(value).font(HydraFont.titleSmall.weight(.bold)).foregroundStyle(HydraColors.muted)
    }
}

private extension View {
    /// Android's long-press on another player's row, as iOS's long-press menu with one item. No
    /// menu at all (not even the lift) on rows that can't be reported.
    @ViewBuilder func reportMenu(_ onReport: (() -> Void)?) -> some View {
        if let onReport {
            contextMenu { Button(String(localized: "Report for cheating", bundle: #bundle), systemImage: "flag", action: onReport) }
        } else {
            self
        }
    }
}

private struct ShareBar: View {
    let share: Double
    let isViewer: Bool

    var body: some View {
        Capsule().fill(HydraColors.muted.opacity(0.16))
            .frame(height: 3)
            .overlay {
                GeometryReader { proxy in
                    Capsule().fill(HydraColors.muted.opacity(isViewer ? 0.85 : 0.45))
                        .frame(width: proxy.size.width * share)
                }
            }
    }
}

private struct RankPill: View {
    let rank: Int

    var body: some View {
        let medal = RankMedal.of(rank)
        Text(rankText(rank))
            .font(HydraFont.labelSmall.weight(.bold))
            .foregroundStyle(medal != nil ? medalInk : HydraColors.body)
            .lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 1)
            .background { if let medal { Capsule().fill(medal.shine) } else { Capsule().fill(HydraColors.surfaceLow) } }
            .overlay(Capsule().strokeBorder(BoardStyle.rowHighlight, lineWidth: 1))
            .padding(2)
            .background(HydraColors.background, in: .capsule)
    }
}

private struct EmptyBoard: View {
    let model: BoardViewModel
    let onFindFriends: () -> Void
    let onLibrary: () -> Void
    let onGame: (String) -> Void

    var body: some View {
        let game = model.game
        let friends = model.filters.scope == .friends
        if friends, game != nil {
            BoardEmpty(
                title: String(localized: "No friends in this ranking", bundle: #bundle),
                message: String(localized: "When a friend plays this game, they show up here so you can compare your ranks.", bundle: #bundle),
                action: String(localized: "See global ranking", bundle: #bundle), onAction: { model.setScope(.global) }
            )
        } else if friends {
            BoardEmpty(
                title: String(localized: "None of your friends are here yet", bundle: #bundle),
                message: String(localized: "Friends show up once they play through Hydra.", bundle: #bundle),
                action: String(localized: "Find friends", bundle: #bundle), onAction: onFindFriends
            )
        } else if model.filters.period == .week {
            BoardEmpty(
                title: String(localized: "No one played this week yet", bundle: #bundle),
                message: String(localized: "Rankings fill up as people play through Hydra.", bundle: #bundle),
                action: String(localized: "See all time", bundle: #bundle), onAction: { model.setPeriod(.allTime) }
            )
        } else if let game {
            BoardEmpty(
                title: String(localized: "No one on this ranking yet", bundle: #bundle),
                message: String(localized: "Nobody has scored on this ranking so far. Open the game page and play to be the first.", bundle: #bundle),
                action: String(localized: "Open game page", bundle: #bundle), onAction: { onGame(game.id) }
            )
        } else {
            BoardEmpty(
                title: String(localized: "No one on this ranking yet", bundle: #bundle),
                message: String(localized: "Nobody has scored on this metric so far. Open your library and start playing to be the first.", bundle: #bundle),
                action: String(localized: "Go to library", bundle: #bundle), onAction: onLibrary
            )
        }
    }
}

// MARK: - Previews

@MainActor private func previewBoard(game: Bool = false, signedIn: Bool = true, scope: String = "global", period: String = "week") -> some View {
    let dependencies = HydraDependencies.fake(signedIn: signedIn)
    let model = BoardViewModel(
        period: period, scope: scope, metricId: LeaderboardMetric.playtime, gameId: game ? FakeData.witcher.id : nil,
        title: FakeData.witcher.title, coverURL: URL(string: FakeData.witcher.coverUrl),
        repository: dependencies.leaderboards, session: dependencies.session
    )
    return NavigationStack { BoardContent(model: model).task { await model.start() } }
        .preferredColorScheme(.dark)
}

#Preview("Metric board") { previewBoard() }
#Preview("Game board") { previewBoard(game: true) }
#Preview("Friends") { previewBoard(scope: "friends") }
#Preview("Signed out") { previewBoard(signedIn: false) }
