import CloudFeature
import Combine
import SwiftUI
import UIKit
import HydraData
import HydraDesign
import HydraUI
import FriendsFeature
import HomeFeature
import LeaderboardsFeature
import LibraryFeature
import SettingsFeature

/// The tabs, each with its own NavigationStack (`TabNavigation` holds the rules). iOS conventions
/// over Android's: the bar stays on pushed screens (screens that must hide it, chat and
/// full-screen media, do so themselves with `.toolbarVisibility(.hidden, for: .tabBar)`), there is
/// no "back returns to Home", and tapping the selected tab pops it to its root. See the "Tab bar
/// spec" artboard. Android's `HydraMainContent` + `HydraTabsShell`.
///
/// Each tab's stack, and each pushed screen's own state (`@RouteSaved`), comes back when iOS ends
/// the app in the background, as Android rebuilds its back stack: `RootView` restores the save
/// (`SavedNavigation`) and this writes it on every push and pop and as the app leaves the screen.
///
/// Debug states (`-HydraOpen`): `shell.toast` shows a toast with an action; `shell.toastOverSheet`
/// opens a sheet, then shows that toast over it; `shell.scrollToEnd` scrolls the screen to its end
/// (with `-HydraOffline YES`, to see the last row rest on the banner); `shell.scrollThroughToEnd`
/// waits for a page of ten screens or more and goes there through all of it, as quick swipes do.
struct TabShell: View {
    let dependencies: HydraDependencies
    let model: AppShellModel
    /// Writes `SavedNavigation` to the scene storage `RootView` restored it from.
    let save: @MainActor (Data) -> Void

    @State private var navigation: TabNavigation
    /// The pushed screens' own saved state (`@RouteSaved`), saved with the paths.
    @State private var routeStates: RouteStateStore
    /// Whose navigation this is; nil until known, and nothing is saved until then.
    @State private var owner: NavigationOwner?
    /// The selected tab, kept when iOS ends the app in the background (Android's `rememberSaveable`).
    @SceneStorage("hydra.tab") private var savedTab = AppTab.home.rawValue
    @State private var toasts = ToastCenter()
    @State private var bannerHeight: CGFloat = 0
    /// The banner stays behind the keyboard, so screens don't make room for it while it's up.
    @State private var keyboardShown = false
    /// Each tab's bottom safe area (the tab bar's included while it shows) and the window's.
    @State private var contentBottom: [AppTab: CGFloat] = [:]
    @State private var windowBottom: CGFloat = 0
    @Environment(\.screen) private var screen
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PushCenter.self) private var push: PushCenter?
    #if DEBUG
    @State private var debugSheet = false
    #endif

    /// `restored`: the stacks iOS ended the app with, already checked by `RootView`, so the first
    /// frame shows them (Android rebuilds its back stack).
    init(dependencies: HydraDependencies, model: AppShellModel, restored: SavedNavigation?, save: @escaping @MainActor (Data) -> Void) {
        self.dependencies = dependencies
        self.model = model
        self.save = save
        let paths = restored?.paths ?? [:]
        _navigation = State(initialValue: TabNavigation(paths: paths))
        _routeStates = State(initialValue: RouteStateStore(paths: paths, states: restored?.states ?? [:]))
        _owner = State(initialValue: restored?.owner)
    }

    var body: some View {
        TabView(selection: selection) {
            Tab(String(localized: "Home", bundle: #bundle), systemImage: "house", value: AppTab.home) {
                stack(.home) { HomeScreen(dependencies: dependencies) }
            }
            Tab(String(localized: "Library", bundle: #bundle), systemImage: "square.stack", value: AppTab.library) {
                stack(.library) { LibraryScreen(dependencies: dependencies) }
            }
            Tab(String(localized: "Friends", bundle: #bundle), systemImage: "person.2", value: AppTab.friends) {
                stack(.friends) { FriendsScreen(dependencies: dependencies) }
            }
            .badge(friendsBadge)
            // Only while leaderboards are on (Android's `destinations`).
            if model.tabs.contains(.ranking) {
                Tab(String(localized: "Ranking", bundle: #bundle), systemImage: "trophy", value: AppTab.ranking) {
                    stack(.ranking) { LeaderboardsScreen(dependencies: dependencies) }
                }
            }
            Tab(String(localized: "Settings", bundle: #bundle), systemImage: "gearshape", value: AppTab.settings) {
                stack(.settings) { SettingsScreen(dependencies: dependencies) }
            }
        }
        .tint(HydraColors.muted)
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { windowBottom = $0 }
        .tabBarMinimizeBehavior(.onScrollDown)
        // Android's CloudGiftPrompt sits above the tabs: an unclaimed gift asks once, on any tab.
        .cloudGiftPrompt(dependencies: dependencies)
        .overlay(alignment: .bottom) {
            OfflineBanner(isVisible: model.offline)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { bannerHeight = $0 }
                .padding(.bottom, insets.banner)
                .allowsHitTesting(false)
                // Android's banner stays put behind the keyboard rather than riding over the composer.
                .ignoresSafeArea(.keyboard)
                .animation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion), value: insets)
        }
        // Over sheets and full-screen covers too, in a window of their own.
        .toastWindow(toasts)
        // Toasts stack on the offline banner while it shows (Android's `bottomInset + bannerHeight`).
        .onChange(of: insets.toastBottom(offline: model.offline, bannerHeight: bannerHeight), initial: true) {
            toasts.bottomInset = $1
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardShown = false
        }
        .environment(\.selectTab, SelectTabAction { navigation.show($0) })
        .environment(\.navigate, NavigateAction { route in navigation.push(route, on: navigation.tab) })
        .environment(\.account, AccountAccess(signedIn: model.signedIn, requestSignIn: { model.requestSignIn() }))
        .environment(\.toast, toasts.action)
        .environment(toasts)
        .environment(\.openAppSettings, OpenAppSettingsAction {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        })
        .environment(\.isOffline, model.offline)
        .environment(\.notificationsBadge, model.notificationsBadge)
        .environment(\.displayPreferences, model.displayPreferences)
        .environment(\.hydraAPIURL, dependencies.environment.apiURL)
        // Android reports the shown back-stack entry: the tab on the tabs, else the route on top.
        .onChange(of: navigation.shown, initial: true) { screen(Self.screenName(navigation.shown)) }
        .onChange(of: navigation.tab) { savedTab = navigation.tab.rawValue }
        .onChange(of: navigation.savedPaths, initial: true) { _, paths in
            routeStates.update(paths: paths)
            saveNavigation()
        }
        // The screens' own state changes without a push or pop: saved as the app leaves the
        // screen, before iOS takes the scene's snapshot in the background.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { saveNavigation() }
        }
        // Whose stacks these are, for the next launch to check (`SavedNavigation.restoring`). An
        // owner that can't be found now (no saved account, offline) keeps the last one known.
        .task(id: model.signedIn) {
            let current = await NavigationOwner.current(session: dependencies.session, push: dependencies.push, expecting: owner)
            if let current, current != owner {
                owner = current
                saveNavigation()
            }
        }
        .onChange(of: push?.pending, initial: true) {
            if let pending = push?.pending { open(pending) }
        }
        .onAppear {
            #if DEBUG
            // Fake runs are for screenshots: each launch starts where its arguments say, unless
            // `-HydraRestore YES` asks to test restoring.
            let defaults = UserDefaults.standard
            if defaults.bool(forKey: "HydraFakes"), !defaults.bool(forKey: "HydraRestore") { return }
            #endif
            if let saved = AppTab(rawValue: savedTab) { navigation.restore(saved, in: model.tabs) }
        }
        .onChange(of: model.tabs, initial: true) { keepSelection() }
        .onChange(of: model.tabsKnown) { keepSelection() }
        // Android's `LifecycleStartEffect`: on screen from start to stop. An inactive app (Control
        // Center, the app switcher) still counts, as a started activity does.
        .onChange(of: scenePhase != .background, initial: true) { _, foreground in model.setForeground(foreground) }
        .onDisappear { model.setForeground(false) }
        .task {
            #if DEBUG
            // Fake runs are for screenshots: no system permission alert over them.
            if UserDefaults.standard.bool(forKey: "HydraFakes") { return }
            #endif
            await push?.notificationPermissionEffect()
        }
        // Android's HydraAppViewModel: every arriving friend message plays the chat sound.
        .task {
            let sound = ChatMessageSound()
            for await _ in dependencies.chat.incomingMessages() { sound.play() }
        }
        #if DEBUG
        .task {
            if let (debugTab, route) = DebugRoutes.requested { navigation.reset(tab: debugTab, route: route) }
            if DebugOpen.take("shell.toast") { toasts.show(Self.debugToast) }
            if DebugOpen.take("shell.toastOverSheet") {
                try? await Task.sleep(for: .milliseconds(600))
                debugSheet = true
                try? await Task.sleep(for: .milliseconds(900))
                toasts.show(Self.debugToast)
            }
            if DebugOpen.take("shell.scrollToEnd") {
                // Twice: lazy grids grow their content size as the end comes into view.
                for _ in 0..<2 {
                    try? await Task.sleep(for: .milliseconds(1_200))
                    DebugScroll.toEnd()
                }
            }
            if DebugOpen.take("shell.scrollThroughToEnd") { await DebugScroll.throughToEnd() }
        }
        .sheet(isPresented: $debugSheet) { DebugSheet() }
        #endif
    }

    /// On the tab bar while the selected tab shows it, else on the safe area (Android's `bottomInset`).
    private var insets: ShellInsets {
        ShellInsets.resting(contentBottom: contentBottom[navigation.tab] ?? windowBottom, windowBottom: windowBottom)
    }

    /// How much bottom safe area `tab`'s screens get for the offline banner, so their last row and
    /// their own bottom bar rest on it.
    private func bannerClearance(_ tab: AppTab) -> CGFloat {
        ShellInsets.bannerClearance(
            offline: model.offline,
            keyboardShown: keyboardShown,
            bannerHeight: bannerHeight,
            contentBottom: contentBottom[tab] ?? windowBottom,
            windowBottom: windowBottom
        )
    }

    #if DEBUG
    private static let debugToast = Toast("Added to your library", style: .success, action: Toast.Action("Undo") {})
    #endif

    private var friendsBadge: Text? {
        let count = model.friendsBadge
        return AppShellModel.badgeText(count).map { Text($0).accessibilityLabel(AppShellModel.badgeAccessibilityLabel(count)) }
    }

    private static func screenName(_ shown: TabNavigation.Shown) -> String {
        shown.route.map(RouteDestination.screenName(for:)) ?? shown.tab.rawValue
    }

    /// Every tab's pushed screens and their saved state, for `RootView`'s scene storage.
    private func saveNavigation() {
        guard let owner else { return }
        save(SavedNavigation(owner: owner, paths: navigation.savedPaths, states: routeStates.states).encoded)
    }

    private func keepSelection() {
        navigation.keepSelection(in: model.tabs, known: model.tabsKnown)
    }

    /// A tapped push: its screen on top of what shows. Android's `PushNavigationEffect`.
    private func open(_ pending: PushCenter.Pending) {
        navigation.open(pending.target.route, on: navigation.tab)
        push?.consume(pending)
    }

    private var selection: Binding<AppTab> {
        // Reselecting taps too: it scrolls the tab back to the top.
        Binding(get: { navigation.tab }, set: { tab in
            HydraHaptics.tap()
            navigation.tapTab(tab)
        })
    }

    private func stack(_ tab: AppTab, @ViewBuilder root: () -> some View) -> some View {
        NavigationStack(path: path(for: tab)) {
            root()
                .modifier(BannerClearance())
                .navigationDestination(for: AppRoute.self) { route in
                    RouteDestination(route: route, dependencies: dependencies)
                        .modifier(BannerClearance())
                        .routeState(routeStates, tab: tab, route: route)
                        .id(route)
                }
        }
        // In every tab, since a tab's screens load when it's first shown; the bar gets one observer.
        .background(MinimizedTabBarTaps(
            reportedTaps: { navigation.reportedTaps },
            onUnreportedTap: { navigation.tapMinimizedBar(reportedBefore: $0) }
        ))
        .environment(\.bannerClearance, bannerClearance(tab))
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { contentBottom[tab] = $0 }
        .environment(\.navigate, NavigateAction { route in navigation.push(route, on: tab) })
        .environment(\.tabReselect, navigation.reselect(tab))
        .environment(\.stack, StackAction(
            replaceTop: { route in navigation.replaceTop(route, on: tab) },
            backOrPush: { matches, route in navigation.back(on: tab, to: matches, orPush: route) }
        ))
    }

    /// A `NavigationLink(value:)` push goes through the same settle gate as `navigate`.
    private func path(for tab: AppTab) -> Binding<[AppRoute]> {
        Binding(get: { navigation.path(tab) }, set: { navigation.setPath($0, on: tab) })
    }
}

/// Gives a screen the bottom safe area the offline banner takes (`ShellInsets.bannerClearance`), so
/// its last row and its own bottom bar rest on the banner. On each screen in the stack: safe area
/// added outside a `NavigationStack` doesn't reach the screens in it.
private struct BannerClearance: ViewModifier {
    @Environment(\.bannerClearance) private var height

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: height).allowsHitTesting(false)
        }
    }
}

private extension EnvironmentValues {
    @Entry var bannerClearance: CGFloat = 0
}

/// Reports taps on the tab bar that iOS selects nothing for. Once scrolling has minimized the bar
/// (`tabBarMinimizeBehavior(.onScrollDown)`), iOS spends the next tap on growing it back and never
/// calls the TabView's selection, so a re-tap of the selected tab went unseen and only the second
/// one scrolled. A tap recognizer on the bar, beside the system's, sees every tap: one that iOS
/// hasn't reported a moment later is handed to `TabNavigation.tapMinimizedBar`.
private struct MinimizedTabBarTaps: UIViewControllerRepresentable {
    let reportedTaps: @MainActor () -> Int
    let onUnreportedTap: @MainActor (Int) -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.reportedTaps = reportedTaps
        controller.onUnreportedTap = onUnreportedTap
    }

    final class Controller: UIViewController {
        var reportedTaps: @MainActor () -> Int = { 0 }
        var onUnreportedTap: @MainActor (Int) -> Void = { _ in }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let bar = tabBarController?.tabBar,
                  !(bar.gestureRecognizers ?? []).contains(where: { $0 is BarTapRecognizer })
            else { return }
            bar.addGestureRecognizer(BarTapRecognizer(
                reportedTaps: { [weak self] in self?.reportedTaps() },
                onUnreportedTap: { [weak self] in self?.onUnreportedTap($0) }
            ))
        }
    }

    /// Never in the system's way: it neither delays nor cancels the touches the bar's buttons get.
    final class BarTapRecognizer: UITapGestureRecognizer, UIGestureRecognizerDelegate {
        private let reportedTaps: @MainActor () -> Int?
        private let onUnreportedTap: @MainActor (Int) -> Void
        private var reportedAtTouch: Int?

        init(reportedTaps: @escaping @MainActor () -> Int?, onUnreportedTap: @escaping @MainActor (Int) -> Void) {
            self.reportedTaps = reportedTaps
            self.onUnreportedTap = onUnreportedTap
            super.init(target: nil, action: nil)
            addTarget(self, action: #selector(tapped))
            cancelsTouchesInView = false
            delaysTouchesEnded = false
            delegate = self
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Only on the bar's drawn items: its own bounds are wider than the glass.
            guard let bar = view, let hit = touch.view, hit !== bar, hit.isDescendant(of: bar) else { return false }
            reportedAtTouch = reportedTaps()
            return true
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        @objc private func tapped() {
            guard state == .ended, let before = reportedAtTouch else { return }
            reportedAtTouch = nil
            // iOS reports a selection as the finger lifts, about when this fires: wait a beat.
            Task { @MainActor [onUnreportedTap] in
                try? await Task.sleep(for: .milliseconds(120))
                onUnreportedTap(before)
            }
        }
    }
}

#if DEBUG
/// `shell.toastOverSheet`: a sheet for the toast to show over.
private struct DebugSheet: View {
    var body: some View {
        NavigationStack {
            List {
                ForEach(["Sort by", "Filter", "Collections"], id: \.self) { Text($0) }
            }
            .navigationTitle("Sheet")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}
#endif
