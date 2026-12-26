import Foundation
import HydraModel

/// In-memory `LeaderboardsRepository` with the same five-person board for every metric.
/// `features` is on; flip it with `setFeatures(_:)` to see the disabled states.
public final class FakeLeaderboardsRepository: LeaderboardsRepository {
    private let featureState: ValueBroadcast<LeaderboardFeatures>
    private let you: LeaderboardUser?

    public static func leaderboardUser(_ user: UserSummary) -> LeaderboardUser {
        LeaderboardUser(id: user.id, displayName: user.displayName, avatarUrl: user.avatarUrl, bannerUrl: user.isCloudSubscriber ? "https://cdn.hydralauncher.gg/banners/\(user.id)" : nil)
    }

    private let faults: FakeFaults

    public init(
        features: LeaderboardFeatures = LeaderboardFeatures(known: true, enabled: true, extended: true, reports: true),
        viewer: LeaderboardUser? = FakeLeaderboardsRepository.leaderboardUser(FakeData.me),
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        featureState = ValueBroadcast(features)
        you = viewer
    }

    public func setFeatures(_ features: LeaderboardFeatures) { featureState.send(features) }

    public var features: AsyncStream<LeaderboardFeatures> { featureState.stream() }
    public var currentFeatures: LeaderboardFeatures { featureState.value }

    public func viewer() async throws -> LeaderboardUser? { try await faults.check(.leaderboards); return you }

    public func globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> LeaderboardBundle {
        try await faults.check(.leaderboards)
        return try bundle(scope: scope, take: LeaderboardsRepositoryConstants.fullBoardSize)
    }

    public func gameBoards(gameId: String, period: LeaderboardPeriod, scope: LeaderboardScope, take: Int) async throws -> LeaderboardBundle {
        try await faults.check(.leaderboards)
        return try bundle(scope: scope, take: take)
    }

    public func myGames(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> [MyGameRanking] {
        try await faults.check(.leaderboards)
        try requireEnabled()
        return FakeData.libraryGames.prefix(2).enumerated().map { offset, library in
            MyGameRanking(
                gameId: library.game.id, title: library.game.title, coverUrl: library.game.coverUrl, heroUrl: library.game.heroUrl,
                value: Double(library.playtimeMinutes) * 60, rank: offset + 2, total: 120,
                leader: Self.leaderboardUser(FakeData.ana), neighbors: Self.entries(scope: scope)
            )
        }
    }

    public func playActivity() async throws -> PlayActivity {
        try await faults.check(.leaderboards)
        try requireEnabled()
        let days = (1...5).compactMap { offset in
            LocalDate(iso: "2025-12-\(String(format: "%02d", 15 - offset))").map {
                PlayDay(date: $0, seconds: Int64(offset * 1_800), games: [FakeData.witcher.id])
            }
        }
        return PlayActivity(currentStreak: 5, bestStreak: 12, playedToday: false, days: days.reversed())
    }

    public func friendStreaks() async throws -> [FriendStreak] {
        try await faults.check(.leaderboards)
        try requireEnabled()
        return [
            FriendStreak(user: Self.leaderboardUser(FakeData.ana), days: 8, bestDays: 14, active: true, online: true),
            FriendStreak(user: Self.leaderboardUser(FakeData.bruno), days: 0, bestDays: 3, active: false, online: false),
        ]
    }

    public func report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) async throws -> LeaderboardReportResult {
        try await faults.check(.leaderboards)
        return featureState.value.reports ? .sent : .failed
    }

    private func requireEnabled() throws {
        if !featureState.value.enabled { throw LeaderboardUnavailableError() }
    }

    private static func entries(scope: LeaderboardScope) -> [LeaderboardEntry] {
        let people = scope == .friends ? [FakeData.ana, FakeData.me, FakeData.bruno] : FakeData.users
        return people.enumerated().map { offset, user in
            LeaderboardEntry(rank: offset + 1, value: Double(10 - offset) * 3_600, user: leaderboardUser(user), rankChange: offset == 1 ? 2 : nil)
        }
    }

    private func bundle(scope: LeaderboardScope, take: Int) throws -> LeaderboardBundle {
        try requireEnabled()
        let entries = Array(Self.entries(scope: scope).prefix(take))
        let viewerEntry = entries.first { $0.user.id == you?.id }
        let board = Leaderboard(
            entries: entries,
            viewer: LeaderboardViewer(
                rank: viewerEntry?.rank, value: viewerEntry?.value ?? 0,
                toNext: viewerEntry.flatMap { entry in entries.first { $0.rank == entry.rank - 1 } }.map { LeaderboardRankTarget(rank: $0.rank, value: $0.value) },
                toTop: entries.first.map { LeaderboardRankTarget(rank: $0.rank, value: $0.value) },
                rankChange: viewerEntry?.rankChange, neighbors: entries
            ),
            total: entries.count, weekStart: nil, weekEnd: nil
        )
        let metrics = [
            LeaderboardMetric(id: LeaderboardMetric.playtime, label: "Playtime", kind: .duration),
            LeaderboardMetric(id: LeaderboardMetric.games, label: "Games", kind: .count),
            LeaderboardMetric(id: LeaderboardMetric.achievements, label: "Achievements", kind: .count),
            LeaderboardMetric(id: LeaderboardMetric.streak, label: "Streak", kind: .days),
        ]
        return LeaderboardBundle(metrics: metrics, boards: Dictionary(uniqueKeysWithValues: metrics.map { ($0.id, board) }))
    }
}
