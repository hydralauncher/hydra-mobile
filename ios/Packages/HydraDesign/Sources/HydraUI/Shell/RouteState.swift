import Foundation
import SwiftUI

/// A pushed screen's own saved state, kept with the tab's path in `SavedNavigation` so it comes
/// back with the screen when iOS ends the app in the background. Android's `SavedStateHandle`
/// (and `rememberSaveable` on that screen): one value per key.
///
/// ```swift
/// @RouteSaved("search") private var saved: SearchSavedState?
/// …
/// .task { model.restore(saved); await model.start() }
/// .onChange(of: model.savedState) { _, state in saved = state }
/// ```
///
/// Nil before anything was saved, and outside a tab stack (previews). Each screen in a
/// stack has its own, the same route pushed twice included; popping a screen forgets its values.
/// Save raw values (enum `rawValue`s, ids), so a renamed case falls back to its default instead
/// of failing the decode.
@MainActor @propertyWrapper
public struct RouteSaved<Value: Codable>: DynamicProperty {
    @Environment(\.routeState) private var slot
    private let key: String

    public init(_ key: String) {
        self.key = key
    }

    public var wrappedValue: Value? {
        get { slot?.value(key, as: Value.self) }
        nonmutating set { slot?.set(key, newValue) }
    }
}

extension EnvironmentValues {
    /// The pushed screen's place in the saved navigation; the tab shell sets it per screen.
    @Entry public var routeState: RouteStateSlot?
}

extension View {
    /// Gives the screen for `route` on `tab` its own saved state in `store` (`@RouteSaved`). The tab
    /// shell applies it to every pushed screen.
    public func routeState(_ store: RouteStateStore, tab: AppTab, route: AppRoute) -> some View {
        modifier(RouteStateScope(store: store, tab: tab, route: route))
    }
}

/// Every pushed screen's saved values, by tab and position in that tab's path. The shell keeps
/// one, tells it when a path changes, and saves `states` with the paths.
///
/// A screen finds its position the first time it reads or writes, which happens once it's on
/// screen: then it's the top of its stack, or the one under it during a swipe back. It takes the
/// highest position holding its route that no other live screen holds, so the same route pushed
/// twice keeps two sets of values.
@MainActor
public final class RouteStateStore {
    private struct Key: Hashable {
        var tab: AppTab
        var index: Int
    }

    private struct Entry {
        var route: AppRoute
        var values: [String: String]
    }

    private struct Claim {
        weak var slot: RouteStateSlot?
    }

    private var paths: [AppTab: [AppRoute]]
    private var entries: [Key: Entry] = [:]
    private var claims: [Key: Claim] = [:]

    /// `paths` and `states` as restored at launch.
    public init(paths: [AppTab: [AppRoute]] = [:], states: RouteStates = [:]) {
        self.paths = paths
        for (tab, byIndex) in states {
            let path = paths[tab] ?? []
            for (index, values) in byIndex where path.indices.contains(index) && !values.isEmpty {
                entries[Key(tab: tab, index: index)] = Entry(route: path[index], values: values)
            }
        }
    }

    /// A tab's path changed: the values of every screen no longer in it go.
    public func update(paths: [AppTab: [AppRoute]]) {
        self.paths = paths
        entries = entries.filter { holds($0.key, $0.value.route) }
        claims = claims.filter { key, claim in claim.slot.map { holds(key, $0.route) } ?? false }
    }

    /// What to save with the paths.
    public var states: RouteStates {
        var states: RouteStates = [:]
        for (key, entry) in entries where holds(key, entry.route) && !entry.values.isEmpty {
            states[key.tab, default: [:]][key.index] = entry.values
        }
        return states
    }

    func claim(_ slot: RouteStateSlot) -> Int? {
        let path = paths[slot.tab] ?? []
        for index in path.indices.reversed() where path[index] == slot.route {
            let key = Key(tab: slot.tab, index: index)
            if let holder = claims[key]?.slot, holder !== slot, holder.route == slot.route { continue }
            claims[key] = Claim(slot: slot)
            return index
        }
        return nil
    }

    func value(_ name: String, tab: AppTab, index: Int, route: AppRoute) -> String? {
        let key = Key(tab: tab, index: index)
        guard let entry = entries[key], entry.route == route else { return nil }
        return entry.values[name]
    }

    func set(_ value: String?, for name: String, tab: AppTab, index: Int, route: AppRoute) {
        let key = Key(tab: tab, index: index)
        // A screen on its way out (popped, mid-animation) doesn't write back.
        guard holds(key, route) else { return }
        var entry = entries[key].flatMap { $0.route == route ? $0 : nil } ?? Entry(route: route, values: [:])
        entry.values[name] = value
        entries[key] = entry.values.isEmpty ? nil : entry
    }

    private func holds(_ key: Key, _ route: AppRoute) -> Bool {
        guard let path = paths[key.tab], path.indices.contains(key.index) else { return false }
        return path[key.index] == route
    }
}

/// One pushed screen's handle on `RouteStateStore` (`@RouteSaved` reads it from the environment).
@MainActor
public final class RouteStateSlot {
    let tab: AppTab
    let route: AppRoute
    private weak var store: RouteStateStore?
    private var index: Int?

    init(store: RouteStateStore, tab: AppTab, route: AppRoute) {
        self.store = store
        self.tab = tab
        self.route = route
    }

    /// The value saved under `key`, nil when there's none or it no longer decodes as `Value`.
    public func value<Value: Decodable>(_ key: String, as _: Value.Type) -> Value? {
        guard let index = resolve(), let json = store?.value(key, tab: tab, index: index, route: route) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: Data(json.utf8))
    }

    /// Saves `value` under `key`; nil removes it.
    public func set<Value: Encodable>(_ key: String, _ value: Value?) {
        guard let index = resolve() else { return }
        let json = value.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) }
        store?.set(json, for: key, tab: tab, index: index, route: route)
    }

    /// The screen's position, found on first use; tried again while the path hasn't caught up.
    private func resolve() -> Int? {
        if index == nil { index = store?.claim(self) }
        return index
    }
}

private struct RouteStateScope: ViewModifier {
    let store: RouteStateStore
    let tab: AppTab
    let route: AppRoute
    @State private var slot: RouteStateSlot

    init(store: RouteStateStore, tab: AppTab, route: AppRoute) {
        self.store = store
        self.tab = tab
        self.route = route
        _slot = State(initialValue: RouteStateSlot(store: store, tab: tab, route: route))
    }

    func body(content: Content) -> some View {
        content
            .environment(\.routeState, slot)
            // The same screen showing another route (not expected: a new route is a new screen).
            .onChange(of: route) { _, route in slot = RouteStateSlot(store: store, tab: tab, route: route) }
    }
}
