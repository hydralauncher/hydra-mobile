import Foundation

/// A Debug switch that makes fake repositories misbehave, to reach the error and loading states the
/// happy-path fakes never show. Launch arguments, read once (see `ios/AGENTS.md`):
///
/// - `-HydraFail library,friends` makes those areas' calls throw a "no connection" error (streams of
///   data finish without a value), the same for every call in the area, each time.
/// - `-HydraHang notifications` makes them never answer: calls wait until cancelled, streams stay open
///   and silent.
///
/// An area is a name from `Area` (`all` for every one). `hiddenGames` is only the library's hidden
/// games, so `-HydraFail hiddenGames` leaves the rest of the library working. Release builds ignore both.
public struct FakeFaults: Sendable, Equatable {
    public enum Area: String, Sendable, CaseIterable {
        case library, hiddenGames, catalogue, friends, chat, officialChat, profile
        case recompilations, cloud, leaderboards, screenshots, notifications, settings
    }

    public var failing: Set<Area>
    public var hanging: Set<Area>

    public init(failing: Set<Area> = [], hanging: Set<Area> = []) {
        self.failing = failing
        self.hanging = hanging
    }

    public static let none = FakeFaults()

    /// What this launch asked for; nothing in Release.
    public static let launch: FakeFaults = {
        #if DEBUG
        let defaults = UserDefaults.standard
        return parse(fail: defaults.string(forKey: "HydraFail"), hang: defaults.string(forKey: "HydraHang"))
        #else
        return .none
        #endif
    }()

    /// Comma-separated area names, any case; `all` is every area, unknown names are ignored.
    public static func parse(fail: String?, hang: String?) -> FakeFaults {
        FakeFaults(failing: areas(in: fail), hanging: areas(in: hang))
    }

    private static func areas(in list: String?) -> Set<Area> {
        var found: Set<Area> = []
        for name in (list ?? "").split(whereSeparator: { $0 == "," || $0 == " " }) {
            let name = name.lowercased()
            if name == "all" { found.formUnion(Area.allCases) }
            else if let area = Area.allCases.first(where: { $0.rawValue.lowercased() == name }) { found.insert(area) }
        }
        return found
    }

    public var isEmpty: Bool { failing.isEmpty && hanging.isEmpty }

    /// The error a failing area throws: the one the screens already show for no connection.
    public static let failure: any Error = URLError(.notConnectedToInternet)

    /// Called at the top of a repository call: returns when the areas work, throws when one fails and
    /// waits forever (until cancelled) when one hangs.
    public func check(_ areas: Area...) async throws {
        if areas.contains(where: hanging.contains) { try await Task.sleep(for: .seconds(60 * 60 * 24 * 365)) }
        if areas.contains(where: failing.contains) { throw Self.failure }
    }

    /// `source`, unless an area hangs (never anything) or fails (finishes at once with no value).
    func stream<T: Sendable>(_ area: Area, _ source: @autoclosure () -> AsyncStream<T>) -> AsyncStream<T> {
        if hanging.contains(area) { return AsyncStream { _ in } }
        if failing.contains(area) { return AsyncStream { $0.finish() } }
        return source()
    }

    /// `source`, unless an area hangs (never anything) or fails (throws at once).
    func throwingStream<T: Sendable>(
        _ area: Area, _ source: @autoclosure () -> AsyncThrowingStream<T, any Error>
    ) -> AsyncThrowingStream<T, any Error> {
        if hanging.contains(area) { return AsyncThrowingStream { _ in } }
        if failing.contains(area) { return AsyncThrowingStream { $0.finish(throwing: Self.failure) } }
        return source()
    }
}
