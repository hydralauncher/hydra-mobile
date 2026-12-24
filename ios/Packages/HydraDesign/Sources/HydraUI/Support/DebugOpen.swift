#if DEBUG
import Foundation

/// `-HydraOpen <feature>.<state>[,<feature>.<state>…]` (Debug only): the states behind a tap (a
/// sheet, a dialog, a selected segment) that a launch asks a screen to open, so they can be
/// screenshotted. Nothing can tap the simulator, so each screen opens what's asked for once it's on
/// screen. One shared reader, so every feature parses the argument the same way.
///
/// ```swift
/// #if DEBUG
/// .task { if DebugOpen.take("search.filter") { showFilter = true } }
/// #endif
/// ```
///
/// List the states a feature supports in a comment at the top of its entry screen.
public enum DebugOpen {
    /// The states the launch asked for, in order.
    public static var states: [String] { DebugOpenRequest.launch.states }

    /// Whether the launch asked for `state`, every time it's asked. Use it for what a screen
    /// derives each time it's built (a fixture, a wrapped repository).
    public static func contains(_ state: String) -> Bool {
        DebugOpenRequest.launch.contains(state)
    }

    /// What the launch asked of `feature`, without the `feature.` prefix: with
    /// `-HydraOpen library.properties.cover`, `state(in: "library")` is `"properties.cover"`. The
    /// first one when it asked for several.
    public static func state(in feature: String) -> String? {
        DebugOpenRequest.launch.state(in: feature)
    }

    /// The first requested state that's a case of `State`, for a feature whose states are an enum:
    /// `DebugOpen.first(Mode.self)` with `enum Mode: String { case loading = "settings.loading" }`.
    public static func first<State: RawRepresentable>(_: State.Type) -> State? where State.RawValue == String {
        DebugOpenRequest.launch.first(State.self)
    }

    /// True the first time it's asked for a state the launch asked for, false after: a sheet opens
    /// once, not again each time its screen comes back.
    @MainActor public static func take(_ state: String) -> Bool {
        ledger.take(state, from: .launch)
    }

    @MainActor private static var ledger = DebugOpenLedger()

    @MainActor public static var scrolledThroughToEnd = false
}

/// The parsed `-HydraOpen` argument.
public struct DebugOpenRequest: Equatable, Sendable {
    /// The states asked for, trimmed, empty ones dropped.
    public let states: [String]

    /// `argument` is the raw `-HydraOpen` value: states separated by commas.
    public init(_ argument: String?) {
        states = (argument ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// This launch's request.
    public static var launch: DebugOpenRequest {
        DebugOpenRequest(UserDefaults.standard.string(forKey: "HydraOpen"))
    }

    public func contains(_ state: String) -> Bool {
        states.contains(state)
    }

    public func state(in feature: String) -> String? {
        let prefix = feature + "."
        return states.first { $0.hasPrefix(prefix) && $0.count > prefix.count }.map { String($0.dropFirst(prefix.count)) }
    }

    public func first<State: RawRepresentable>(_: State.Type) -> State? where State.RawValue == String {
        states.lazy.compactMap(State.init(rawValue:)).first
    }
}

/// Which requested states have been opened already, so each opens once per launch.
public struct DebugOpenLedger: Sendable {
    private var taken: Set<String> = []

    public init() {}

    public mutating func take(_ state: String, from request: DebugOpenRequest) -> Bool {
        guard request.contains(state), !taken.contains(state) else { return false }
        taken.insert(state)
        return true
    }
}
#endif
