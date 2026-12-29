import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let metricRowHeight: CGFloat = 92
private let gameRowHeight: CGFloat = 86
private let metricSkeletons = 4
private let unranked = "–"
private let gamePlaytime = LeaderboardMetric(id: LeaderboardMetric.playtime, label: "", kind: .duration)
/// Metric rows set their title a size above titleSmall (Android's 15 sp over 14 sp); still a text
/// style, so it follows Dynamic Type.
private let metricTitleFont = Font.callout.weight(.semibold)

/// The Ranking tab: every metric's standing, the viewer's games, and a way into their stats.
/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug), on every ranking screen: `leaderboards.loading`,
/// `leaderboards.failed`, `leaderboards.unavailable`, `leaderboards.empty` (see `DebugStates.swift`)
/// and, on a board, `leaderboards.report`.
public struct LeaderboardsScreen: View {
    @State private var model: LeaderboardsViewModel

    public init(dependencies: HydraDependencies) {
        var repository = dependencies.leaderboards
        #if DEBUG
        repository = DebugLeaderboardState.wrap(repository)
        #endif
        _model = State(initialValue: LeaderboardsViewModel(
            repository: repository,
            session: dependencies.session,
            displayPreferences: dependencies.displayPreferences
        ))
    }

    public var body: some View {
        LeaderboardsContent(model: model)
            .task { await model.start() }
    }
}

struct LeaderboardsContent: View {
    let model: LeaderboardsViewModel
    @Environment(\.navigate) private var navigate
    @State private var now = Date()

    private var filters: BoardFilters { model.filters }
    private var range: WeekRange { weekRange(model.boards.value?.boards.values.map { $0 } ?? []) }

    var body: some View {
        VStack(spacing: 0) {
            if model.signedIn {
                HydraTabRow(
                    tabs: [HydraTab(String(localized: "Friends", bundle: #bundle)), HydraTab(String(localized: "Global", bundle: #bundle))],
                    selectedIndex: filters.scope == .friends ? 0 : 1,
                    onSelect: { model.setScope($0 == 0 ? .friends : .global) }
                )
            } else {
                HydraDivider(color: HydraColors.border)
            }
            ScrollView {
                LazyVStack(spacing: 8) { rows }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 16)
            }
            .scrollToTopOnTabReselect()
        }
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Rankings", bundle: #bundle))
        .navigationSubtitle(String(localized: "Resets in \(countdown(until: range.end, from: now))", bundle: #bundle))
        .toolbar {
            HydraTopBarLogo(label: nil)
            if model.signedIn, let me = model.me {
                MyAvatarToolbarItem(me.toSummary())
            }
        }
        .rankingToolbar(signedIn: model.signedIn)
        .weekClock(range, now: $now, onWeekEnd: model.retry)
    }

    @ViewBuilder private var rows: some View {
        switch model.boards {
        case .failed, .unavailable, .adultContentHidden:
            BoardFailure(load: model.boards, onRetry: model.retry)
        case .loading:
            SectionTitle(String(localized: "Overall", bundle: #bundle))
            ForEach(0..<metricSkeletons, id: \.self) { _ in SkeletonRow(height: metricRowHeight) }
        case let .ready(bundle):
            metricRows(bundle)
        }
        if model.signedIn, model.boards.isReady {
            gameRows
            StatsRow { navigate(.leaderboardStats) }
        }
        if !model.signedIn {
            Text("Sign in to see your position, your games and your friends' ranking.", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
        }
    }

    @ViewBuilder private func metricRows(_ bundle: LeaderboardBundle) -> some View {
        let metrics = bundle.metrics.filter { bundle.boards[$0.id] != nil }
        let standings = metrics.map { (key: $0.id, standing: bundle.boards[$0.id]?.standing(me: model.me, kind: $0.kind, scope: filters.scope)) }
        let nearest = closest(standings, scope: filters.scope) { standing, race in Double(race.gap) / Double(max(standing.amount, 1)) }
        SectionTitle(String(localized: "Overall", bundle: #bundle))
        ForEach(metrics, id: \.id) { metric in
            let board = bundle.boards[metric.id]
            let standing = standings.first { $0.key == metric.id }?.standing
            let leader = board?.entries.first
            RankingRow(
                title: metricTitle(metric),
                value: standing.map { metricSummary(metric, $0.amount) },
                standing: standing,
                scope: filters.scope,
                highlighted: metric.id == nearest && standing?.tied == true,
                art: MetricArt.of(metric.id),
                minHeight: metricRowHeight,
                titleFont: metricTitleFont,
                lineGap: 4,
                leading: {
                    if let art = MetricArt.of(metric.id) {
                        Image(uiImage: art.icon).interpolation(.none).resizable().frame(width: 44, height: 44).accessibilityHidden(true)
                    }
                },
                race: {
                    if let standing {
                        RaceLine(standing: standing, metric: metric, me: model.me, closest: metric.id == nearest)
                    } else if model.signedIn || leader == nil {
                        RaceText(unrankedText(metric.id, nobodyYet: leader == nil))
                    } else if let leader {
                        UserAvatar(user: leader.user.toSummary(), size: 16)
                        RaceText(String(localized: "\(leader.user.displayName) leads", bundle: #bundle))
                    }
                },
                onClick: { navigate(.leaderboard(period: filters.period.apiValue, scope: filters.scope.apiValue, metricId: metric.id)) }
            )
        }
    }

    @ViewBuilder private var gameRows: some View {
        VStack(spacing: 16) {
            HydraDivider(color: HydraColors.border)
            SectionTitle(String(localized: "Playtime by game", bundle: #bundle))
        }
        .padding(.top, 8)
        switch model.games {
        case .loading, .failed, .unavailable, .adultContentHidden:
            if case .loading = model.games {
                ForEach(0..<2, id: \.self) { _ in SkeletonRow(height: gameRowHeight) }
            } else {
                BoardFailure(load: model.games, onRetry: model.retry)
            }
        case let .ready(games):
            if games.isEmpty {
                Text("Play a game from your library for at least 5 minutes to join its ranking.", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(BoardStyle.dimmed)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            let standings = games.map { (key: $0.gameId, standing: Optional($0.standing())) }
            let nearest = closest(standings, scope: filters.scope) { _, race in Double(race.gap) }
            ForEach(games, id: \.gameId) { game in
                let standing = game.standing()
                RankingRow(
                    title: game.title,
                    value: durationText(standing.amount),
                    standing: standing,
                    scope: filters.scope,
                    highlighted: game.gameId == nearest && standing.tied,
                    art: nil,
                    minHeight: gameRowHeight,
                    titleFont: HydraFont.titleSmall,
                    lineGap: 2,
                    leading: {
                        GameCover(url: game.coverUrl ?? game.heroUrl ?? "", width: 44, cornerRadius: 4, classic: Game.isClassic(id: game.gameId))
                    },
                    race: { RaceLine(standing: standing, metric: gamePlaytime, me: model.me, closest: game.gameId == nearest) },
                    onClick: {
                        navigate(.leaderboard(
                            period: filters.period.apiValue, scope: filters.scope.apiValue,
                            gameId: game.gameId, title: game.title,
                            coverURL: (game.coverUrl.flatMap { $0.isEmpty ? nil : $0 }).flatMap(URL.init(string:))
                        ))
                    }
                )
            }
        }
    }

    private func metricSummary(_ metric: LeaderboardMetric, _ amount: Int64) -> String {
        metric.id == LeaderboardMetric.achievements ? String(localized: "\(metricAmount(metric, amount)) unlocked", bundle: #bundle) : metricAmount(metric, amount)
    }
}

private struct SectionTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        SectionLabel(text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
    }
}

// MARK: - Rows

private struct RankingRow<Leading: View, Race: View>: View {
    let title: String
    let value: String?
    let standing: Standing?
    let scope: LeaderboardScope
    let highlighted: Bool
    let art: MetricArt?
    let minHeight: CGFloat
    let titleFont: Font
    let lineGap: CGFloat
    @ViewBuilder let leading: Leading
    @ViewBuilder let race: Race
    let onClick: () -> Void

    var body: some View {
        let padding = art != nil ? EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 10) : EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        Button(action: onClick) {
            HStack(spacing: 12) {
                leading
                VStack(alignment: .leading, spacing: lineGap) {
                    // Android's FlowRow: the value sits after the title while both fit on a line,
                    // and drops under it once they don't (long titles, large type).
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            titleText.lineLimit(1).fixedSize()
                            valueText.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            titleText.lineLimit(2)
                            valueText
                        }
                    }
                    HStack(spacing: 6) { race }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    let percent = standing?.topPercent(scope: scope)
                    RankText(
                        text: standing == nil ? unranked : percent.map { String(localized: "Top \($0)%", bundle: #bundle) } ?? rankText(standing!.rank),
                        rank: standing?.rank,
                        font: HydraFont.titleMedium.weight(.bold),
                        color: HydraColors.muted
                    )
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(BoardStyle.dimmed)
                }
            }
            .padding(padding)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(highlighted ? BoardStyle.rowHighlight : BoardStyle.rowSurface)
            .background { if let art { DitherStrip(tile: art.dither) } }
            .clipShape(BoardStyle.rowShape)
            .overlay(BoardStyle.rowShape.strokeBorder(BoardStyle.rowOutline, lineWidth: 1))
            .contentShape(BoardStyle.rowShape)
        }
        .buttonStyle(RowPressStyle())
    }

    private var titleText: some View {
        Text(title).font(titleFont).foregroundStyle(HydraColors.muted)
    }

    @ViewBuilder private var valueText: some View {
        if let value {
            Text(value).font(HydraFont.labelMedium.weight(.regular)).foregroundStyle(BoardStyle.dimmed)
        }
    }
}

struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                if configuration.isPressed { BoardStyle.rowShape.fill(HydraColors.indicator) }
            }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The dithered strip across a metric row's lower left corner: Android's tile, rotated 43 degrees
/// about a pivot and drawn at two image pixels per point, so it stays crisp.
private struct DitherStrip: View {
    let tile: UIImage

    var body: some View {
        Canvas { context, size in
            let left: CGFloat = -7
            let top = size.height - 98
            let pivot = CGPoint(x: left + 37.5, y: top + 74)
            let pointsPerPixel: CGFloat = 0.5
            let image = context.resolve(Image(uiImage: tile).interpolation(.none))
            context.translateBy(x: pivot.x, y: pivot.y)
            context.rotate(by: .degrees(-43))
            context.translateBy(x: -pivot.x, y: -pivot.y)
            context.translateBy(x: left, y: top)
            let tileSize = CGSize(width: tile.size.width * pointsPerPixel, height: tile.size.height * pointsPerPixel)
            var y: CGFloat = 0
            while y < 148 {
                context.draw(image, in: CGRect(origin: CGPoint(x: 0, y: y), size: tileSize))
                y += tileSize.height
            }
        }
        .accessibilityHidden(true)
    }
}

private struct RaceLine: View {
    let standing: Standing
    let metric: LeaderboardMetric
    let me: LeaderboardUser?
    let closest: Bool

    var body: some View {
        if let race = standing.race {
            HStack(spacing: 2) {
                UserAvatar(user: race.rival.toSummary(), size: 16)
                if let me { UserAvatar(user: me.toSummary(), size: 16) }
            }
            let gap = metricGap(metric, race.gap)
            RaceText(
                standing.tied ? String(localized: "Tied with \(race.rival.displayName)", bundle: #bundle)
                    : race.leading ? String(localized: "Ahead of \(race.rival.displayName) by \(gap)", bundle: #bundle)
                    : String(localized: "\(gap) behind \(race.rival.displayName)", bundle: #bundle),
                closest: closest
            )
        } else if standing.total == 1 {
            RaceText(String(localized: "You're the only one here", bundle: #bundle))
        }
    }
}

private struct RaceText: View {
    let text: String
    var closest = false

    init(_ text: String, closest: Bool = false) {
        self.text = text
        self.closest = closest
    }

    var body: some View {
        Text(text)
            .font(HydraFont.labelMedium.weight(closest ? .bold : .regular))
            .foregroundStyle(closest ? HydraColors.muted : BoardStyle.dimmed)
    }
}

private struct StatsRow: View {
    let onClick: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HydraDivider(color: HydraColors.border)
            Button(action: onClick) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Your stats", bundle: #bundle).font(HydraFont.titleSmall).foregroundStyle(HydraColors.muted)
                        RaceText(String(localized: "Streaks among friends and your activity", bundle: #bundle))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(BoardStyle.dimmed)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(BoardStyle.rowSurface)
                .clipShape(BoardStyle.rowShape)
                .overlay(BoardStyle.rowShape.strokeBorder(BoardStyle.rowOutline, lineWidth: 1))
                .contentShape(BoardStyle.rowShape)
            }
            .buttonStyle(RowPressStyle())
        }
        .padding(.top, 8)
    }
}

// MARK: - Previews

@MainActor private func previewModel(signedIn: Bool = true, features: LeaderboardFeatures = LeaderboardFeatures(known: true, enabled: true, extended: true, reports: true)) -> LeaderboardsViewModel {
    let dependencies = HydraDependencies.fake(signedIn: signedIn)
    return LeaderboardsViewModel(repository: FakeLeaderboardsRepository(features: features), session: dependencies.session, displayPreferences: dependencies.displayPreferences)
}

#Preview("Signed in") {
    let model = previewModel()
    NavigationStack { LeaderboardsContent(model: model).task { await model.start() } }
        .preferredColorScheme(.dark)
}

#Preview("Signed out") {
    let model = previewModel(signedIn: false)
    NavigationStack { LeaderboardsContent(model: model).task { await model.start() } }
        .preferredColorScheme(.dark)
}

#Preview("Unavailable") {
    let model = previewModel(features: LeaderboardFeatures(known: true, enabled: false, extended: false, reports: false))
    NavigationStack { LeaderboardsContent(model: model).task { await model.start() } }
        .preferredColorScheme(.dark)
}
