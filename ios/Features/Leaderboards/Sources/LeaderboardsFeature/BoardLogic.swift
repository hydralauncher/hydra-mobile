import Foundation
import HydraData
import HydraModel

let boardStep = 10
let podiumSize = 3
private let topRowsOnPodium = 5
private let timelineReach = 3
private let edgeFaces = 3
private let highestShownPercent = 50
private let secondsPerMinute = 60.0

/// Android's `Load`: what a board section shows while it loads.
enum Load<Value: Sendable>: Sendable {
    case loading
    case failed
    case unavailable
    case adultContentHidden
    case ready(Value)

    var value: Value? {
        if case let .ready(value) = self { value } else { nil }
    }

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    var isReady: Bool { value != nil }
}

extension Load: Equatable where Value: Equatable {}

/// Android's `load { }`: unavailable when the account has rankings switched off, failed on any
/// other error; cancellation propagates.
func load<Value: Sendable>(_ block: @Sendable () async throws -> Value) async throws -> Load<Value> {
    do {
        return .ready(try await block())
    } catch is CancellationError {
        throw CancellationError()
    } catch is LeaderboardUnavailableError {
        return .unavailable
    } catch {
        return error.isAdultContentHidden ? .adultContentHidden : .failed
    }
}

func viewerOrNil(_ repository: any LeaderboardsRepository) async throws -> LeaderboardUser? {
    try await load { try await repository.viewer() }.value.flatMap { $0 }
}

/// Java's `Math.round` for the non-negative values boards carry: halves go up.
func roundHalfUp(_ value: Double) -> Int64 {
    Int64((value).rounded(.toNearestOrAwayFromZero))
}

extension LeaderboardValueKind {
    /// What a board shows for `value`: whole minutes for durations (at least one while anything was
    /// played), a rounded number otherwise.
    func amount(_ value: Double) -> Int64 {
        if self != .duration { return roundHalfUp(value) }
        if value > 0 { return max(roundHalfUp(value / secondsPerMinute), 1) }
        return 0
    }
}

extension Leaderboard {
    /// Everyone known on this board (the top, the viewer and their neighbours), best rank first.
    func players(me: LeaderboardUser?) -> [LeaderboardEntry] {
        let standing = viewer
        var mine: [LeaderboardEntry] = []
        if let me, let standing, let rank = standing.rank {
            mine = [LeaderboardEntry(rank: rank, value: standing.value, user: me, rankChange: standing.rankChange)]
        }
        var seen = Set<String>()
        let distinct = (entries + mine + (standing?.neighbors ?? [])).filter { seen.insert($0.user.id).inserted }
        return distinct.enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .map(\.element)
    }

    func playerCount(scope: LeaderboardScope) -> Int {
        scope == .global ? total : entries.count
    }

    func others(than viewerId: String?) -> [LeaderboardEntry] {
        entries.filter { $0.user.id != viewerId }
    }

    func standing(me: LeaderboardUser?, kind: LeaderboardValueKind, scope: LeaderboardScope) -> Standing? {
        let players = players(me: me)
        let mine = players.first { $0.user.id == me?.id }
        guard let rank = mine?.rank ?? viewer?.rank else { return nil }
        return Standing.make(rank: rank, total: playerCount(scope: scope), value: mine?.value ?? viewer?.value ?? 0, players: players, kind: kind)
    }
}

extension [LeaderboardEntry] {
    /// The rows a board shows: the top few (more on a podium finish or after "Load more") and the
    /// viewer with the places right around them.
    func shownRows(myRank: Int?, extra: Int) -> [LeaderboardEntry] {
        let top = extra + {
            guard let myRank else { return boardStep }
            return myRank <= podiumSize ? topRowsOnPodium : podiumSize
        }()
        return enumerated().filter { index, entry in
            index < top || (myRank.map { abs(entry.rank - $0) <= 1 } ?? false)
        }.map(\.element)
    }
}

struct Timeline: Equatable {
    var ahead: [LeaderboardEntry]
    var mine: LeaderboardEntry
    var behind: [LeaderboardEntry]
    var aheadCount: Int
    var behindCount: Int
    var aheadFaces: [LeaderboardUser]
    var behindFaces: [LeaderboardUser]
}

func timeline(players: [LeaderboardEntry], mine: LeaderboardEntry, total: Int) -> Timeline {
    let others = players.filter { $0.user.id != mine.user.id }
    let ahead = others.filter { ((mine.rank - timelineReach)...mine.rank).contains($0.rank) }
    let behind = others.filter { ((mine.rank + 1)...(mine.rank + timelineReach)).contains($0.rank) }
    let first = ahead.first ?? mine
    let last = behind.last ?? mine
    return Timeline(
        ahead: ahead,
        mine: mine,
        behind: behind,
        aheadCount: first.rank - 1,
        behindCount: max(total - last.rank, 0),
        aheadFaces: Array(others.filter { $0.rank < first.rank }.suffix(edgeFaces)).map(\.user),
        behindFaces: Array(others.filter { $0.rank > last.rank }.prefix(edgeFaces)).map(\.user)
    )
}

struct Race: Equatable {
    var rival: LeaderboardUser
    var gap: Int64
    var leading: Bool
}

struct Standing: Equatable {
    var rank: Int
    var total: Int?
    var amount: Int64
    var race: Race?

    var tied: Bool { race?.gap == 0 }

    static func make(rank: Int, total: Int?, value: Double, players: [LeaderboardEntry], kind: LeaderboardValueKind) -> Standing {
        let amount = kind.amount(value)
        let rival = players.first { $0.rank == rank - 1 } ?? players.first { $0.rank == rank + 1 }
        let race = rival.map { Race(rival: $0.user, gap: abs(kind.amount($0.value) - amount), leading: $0.rank > rank) }
        return Standing(rank: rank, total: total, amount: amount, race: race)
    }

    /// "Top 12%" for a global rank tied with its rival outside the podium (the place number would
    /// pick a side of the tie); nil when it wouldn't flatter.
    func topPercent(scope: LeaderboardScope) -> Int? {
        guard scope == .global, tied, rank > podiumSize, let total, total >= rank else { return nil }
        let percent = Int((Double(rank) * 100.0 / Double(total)).rounded(.up))
        return percent <= highestShownPercent ? percent : nil
    }
}

extension MyGameRanking {
    func standing() -> Standing {
        Standing.make(rank: rank, total: total, value: value, players: neighbors, kind: .duration)
    }
}

/// The key whose race is closest, by `distance`; ties go to the earliest.
func closest<Key>(_ standings: [(key: Key, standing: Standing?)], scope: LeaderboardScope, distance: (Standing, Race) -> Double) -> Key? {
    var best: (key: Key, distance: Double)?
    for (key, standing) in standings {
        guard let standing, let race = standing.race, !(standing.tied && scope == .global) else { continue }
        let value = distance(standing, race)
        if best == nil || value < best!.distance { best = (key, value) }
    }
    return best?.key
}

struct WeekRange: Equatable {
    var start: Date
    var end: Date
}

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

/// The week the boards are for: the API's own dates when any board has them, else the current
/// Monday to Monday in UTC.
func weekRange(_ boards: some Collection<Leaderboard>, now: Date = Date()) -> WeekRange {
    if let board = boards.first(where: { $0.weekStart != nil && $0.weekEnd != nil }), let start = board.weekStart, let end = board.weekEnd {
        return WeekRange(start: start, end: end)
    }
    let day = utc.startOfDay(for: now)
    let weekday = utc.component(.weekday, from: day)
    let sinceMonday = (weekday + 5) % 7
    let start = utc.date(byAdding: .day, value: -sinceMonday, to: day) ?? day
    return WeekRange(start: start, end: utc.date(byAdding: .day, value: 7, to: start) ?? start)
}
