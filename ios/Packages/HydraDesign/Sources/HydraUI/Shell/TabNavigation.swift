import Foundation

/// The tab shell's navigation state: the selected tab and each tab's stack. Android keeps one
/// NavHost over a tab shell; iOS gives each tab its own `NavigationStack` (see the "Tab bar spec"
/// artboard), so Android's stack edits become edits of the selected tab's path here.
///
/// A plain value with the rules in one place, so the app shell stays thin and the rules are tested.
public struct TabNavigation: Sendable {
    /// What's on screen: the tab, how deep its stack is, and the route on top (nil at the root).
    /// A new value for every push and pop, so the same screen twice in a row is two screen views.
    public struct Shown: Equatable, Sendable {
        public let tab: AppTab
        public let depth: Int
        public let route: AppRoute?
    }

    public private(set) var tab: AppTab
    private var paths: [AppTab: [AppRoute]] = [:]
    private var reselects: [AppTab: TabReselect] = [:]
    private var settle: NavigationSettleGate

    /// `paths`: each tab's pushed screens as saved when iOS last ended the app in the background
    /// (`SavedNavigation`), so the first frame already shows them. Android rebuilds its back stack.
    public init(tab: AppTab = .home, paths: [AppTab: [AppRoute]] = [:], settle: NavigationSettleGate = NavigationSettleGate()) {
        self.tab = tab
        self.paths = paths.filter { !$0.value.isEmpty }
        self.settle = settle
    }

    public func path(_ tab: AppTab) -> [AppRoute] { paths[tab] ?? [] }

    /// Every tab's pushed screens, for `SavedNavigation`; tabs at their root are left out.
    public var savedPaths: [AppTab: [AppRoute]] { paths.filter { !$0.value.isEmpty } }

    public func reselect(_ tab: AppTab) -> TabReselect { reselects[tab] ?? TabReselect() }

    public var shown: Shown {
        let path = path(tab)
        return Shown(tab: tab, depth: path.count, route: path.last)
    }

    // MARK: Tabs

    /// A tap on the tab bar. Another tab switches to it, as it was left. The selected tab again
    /// pops its stack to the root, or, already at the root, scrolls it to the top (Android's
    /// `LocalTabReselects`), as in Apple's own apps.
    public mutating func tapTab(_ next: AppTab) {
        reportedTaps += 1
        guard next == tab else {
            tab = next
            return
        }
        if path(next).isEmpty {
            reselects[next] = reselect(next).next()
        } else {
            paths[next] = []
        }
    }

    /// How many tab bar taps iOS has reported through `tapTab`, so a tap it didn't report can be
    /// told apart (`tapMinimizedBar`).
    public private(set) var reportedTaps = 0

    /// A tap on the tab bar that iOS reported no selection for: `reportedTaps` is still `before`,
    /// the count when the finger came down. The bar was minimized (`tabBarMinimizeBehavior
    /// (.onScrollDown)`), and iOS spends that tap on growing it back. The minimized bar shows only
    /// the selected tab, so at the tab's root this is a re-tap and scrolls to the top, as Android's
    /// first re-tap does. On a pushed stack it only grows the bar back: popping there would drop
    /// screens when the person most likely wants to reach another tab.
    public mutating func tapMinimizedBar(reportedBefore before: Int) {
        guard reportedTaps == before, path(tab).isEmpty else { return }
        reselects[tab] = reselect(tab).next()
    }

    /// A shortcut to a tab from content: Home's "See library", a profile's "Friends" or
    /// "Settings", a leaderboard's "Find friends". Android drops every screen over the tab shell
    /// (`popToOnce<TabsRoute>`) and then selects the tab, so its section shows. Here the
    /// destination goes back to its root, so its section shows; the tab you came from keeps its
    /// stack, as every iOS tab does (the user chose iOS tab conventions over Android's).
    public mutating func show(_ next: AppTab) {
        paths[next] = []
        tab = next
    }

    /// Ranking went away while selected (the leaderboards flag turned off): Home. Android's
    /// `if (destinationsKnown && currentTab !in destinations) currentTab = Home`.
    public mutating func keepSelection(in tabs: [AppTab], known: Bool) {
        if known, !tabs.contains(tab) { tab = .home }
    }

    // MARK: Stack edits

    /// A screen pushed from a screen on `tab`. Dropped when another push happened a moment ago (a
    /// double tap, Android's `navigateOnce`), and when it's the chat already on top (Android opens
    /// chats with `launchSingleTop`).
    public mutating func push(_ route: AppRoute, on tab: AppTab, now: ContinuousClock.Instant = .now) {
        if let top = path(tab).last, route.isSameChat(as: top) { return }
        guard settle.shouldPush(at: now) else { return }
        paths[tab, default: []].append(route)
    }

    /// The `NavigationStack(path:)` binding's setter: a `NavigationLink(value:)` push goes through
    /// the same settle gate; pops, from the back button or the edge swipe, always go through.
    public mutating func setPath(_ new: [AppRoute], on tab: AppTab, now: ContinuousClock.Instant = .now) {
        if NavigationSettleGate.isPush(from: path(tab), to: new), !settle.shouldPush(at: now) { return }
        paths[tab] = new
    }

    /// Swaps the screen on top of `tab` for `route`: the surprise game rolling again
    /// (`replaceWithSurpriseGame`), the next screenshot while browsing (`replaceScreenshot`). Both
    /// go through Android's `navigateOnce`, so this does too.
    public mutating func replaceTop(_ route: AppRoute, on tab: AppTab, now: ContinuousClock.Instant = .now) {
        guard settle.shouldPush(at: now) else { return }
        var path = path(tab)
        if !path.isEmpty { path.removeLast() }
        path.append(route)
        paths[tab] = path
    }

    /// Back to the screen under the top one when it `matches`, else a push of `route`. Android's
    /// `navigateBackToGame`. With one screen pushed, the one under it is the tab's root, which
    /// never matches.
    public mutating func back(on tab: AppTab, to matches: (AppRoute) -> Bool, orPush route: AppRoute, now: ContinuousClock.Instant = .now) {
        let path = path(tab)
        if path.count >= 2, matches(path[path.count - 2]) {
            paths[tab] = Array(path.dropLast())
        } else {
            push(route, on: tab, now: now)
        }
    }

    /// A tapped push's screen: its tab shows, and the screen goes on top of whatever that tab shows.
    /// Never dropped by the settle gate (Android waits for navigation to settle, then opens it); a
    /// chat already on top isn't opened twice.
    public mutating func open(_ route: AppRoute, on tab: AppTab) {
        self.tab = tab
        if let top = path(tab).last, route.isSameChat(as: top) { return }
        paths[tab, default: []].append(route)
    }

    /// The tab selected when the app was last on screen, restored after iOS ended it in the
    /// background (Android's `rememberSaveable`). Ignored when that tab isn't on the bar.
    public mutating func restore(_ saved: AppTab, in tabs: [AppTab]) {
        if tabs.contains(saved) { tab = saved }
    }

    /// Debug launches (`-HydraRoute`): `tab` with only `route` pushed.
    public mutating func reset(tab: AppTab, route: AppRoute?) {
        self.tab = tab
        paths[tab] = route.map { [$0] } ?? []
    }
}

extension AppRoute {
    /// Android opens these with `launchSingleTop`: the same one on top isn't pushed again.
    func isSameChat(as other: AppRoute) -> Bool {
        switch (self, other) {
        case let (.conversation(friendId, _, _, _), .conversation(otherFriendId, _, _, _)): friendId == otherFriendId
        case (.officialChat, .officialChat): true
        default: false
        }
    }
}
