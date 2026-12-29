import SwiftUI
import HydraData
import HydraDesign
import HydraUI
import OnboardingFeature

/// Android's `HydraApp`: onboarding until it's done, then the tabs.
struct RootView: View {
    let dependencies: HydraDependencies
    @State private var model: AppShellModel
    /// Each tab's pushed screens and their saved state, kept when iOS ends the app in the background
    /// (Android rebuilds its back stack). Read once at launch, written by `TabShell`; never read in
    /// `body`, so writes don't redraw the app.
    @SceneStorage(SavedNavigation.storageKey) private var savedNavigation = Data()
    @SceneStorage("hydra.showsAdultGames") private var savedShowsAdultGames: Bool?
    @State private var restoration = Restoration.pending
    @Environment(\.scenePhase) private var scenePhase

    init(dependencies: HydraDependencies, services: AppServices = .shared) {
        self.dependencies = dependencies
        _model = State(initialValue: AppShellModel(dependencies: dependencies) { launch in
            // Android's `launchState.collect { … }`: the first screen counts as the app's start.
            if launch != .loading { services.analytics.started() }
            if launch == .onboarding { services.showScreen(Self.onboardingScreen) }
        })
    }

    private static let onboardingScreen = "onboarding"

    var body: some View {
        ZStack {
            switch model.launch {
            case .loading:
                // The launch screen has the same colour, so this frame doesn't show.
                HydraColors.surfaceLowest.ignoresSafeArea()
            case .onboarding:
                OnboardingScreen(onFinished: { model.finishOnboarding() }, dependencies: dependencies)
                    .transition(Self.launchTransition)
            case .main:
                if case let .decided(restored, startsFresh, showsAdultGames) = restoration, showsAdultGames == model.showsAdultGames {
                    TabShell(dependencies: dependencies, model: model, restored: restored, startsFresh: startsFresh) { savedNavigation = $0 }
                        .id(showsAdultGames)
                        .transition(Self.launchTransition)
                } else {
                    // Deciding what to restore: a frame or two, longer only while a saved user's id
                    // loads (at most `SavedNavigation.restoring`'s timeout).
                    HydraColors.surfaceLowest.ignoresSafeArea()
                }
            }
        }
        .animation(.default, value: model.launch)
        // Onboarding only gives way to the app once sign-in completes: welcome them in.
        .onChange(of: model.launch) { previous, launch in
            if previous == .onboarding && launch == .main { HydraHaptics.celebrate() }
        }
        // Android's `LifecycleStartEffect`: on screen from start to stop. An inactive app (Control
        // Center, the app switcher) still counts, as a started activity does.
        .onChange(of: model.launch == .main && scenePhase != .background, initial: true) { _, foreground in
            model.setForeground(foreground)
        }
        .hydraHapticsHost()
        // Onboarding and Settings present the hosted sign-in and account pages through this.
        .environment(\.signInPresenter, model.signInPresenter)
        .task { await model.start() }
        .task(id: RestorationKey(launch: model.launch, showsAdultGames: model.showsAdultGames)) { await decideRestoration() }
        .task(id: scenePhase == .active ? model.displayPreferences.appIcon : nil) {
            guard scenePhase == .active else { return }
            await LauncherIcon.apply(model.displayPreferences.appIcon, preferences: dependencies.displayPreferences)
        }
    }

    /// What the tabs start with: decided once, when the app first reaches them.
    private enum Restoration: Equatable {
        case pending
        case decided(SavedNavigation?, startsFresh: Bool, showsAdultGames: Bool?)
    }

    private struct RestorationKey: Equatable {
        let launch: AppShellModel.Launch
        let showsAdultGames: Bool?
    }

    /// Restores the saved stacks only when this launch goes straight to the tabs, for the same
    /// session that saved them (`SavedNavigation.restoring`). Onboarding means a new session
    /// (first run, signed out, or a guest asking to sign in): the save is dropped, and the tabs
    /// start fresh after it.
    private func decideRestoration() async {
        switch model.launch {
        case .loading:
            return
        case .onboarding:
            savedNavigation = Data()
            restoration = .decided(nil, startsFresh: false, showsAdultGames: model.showsAdultGames)
        case .main:
            let showsAdultGames = model.showsAdultGames
            if case let .decided(_, _, decidedFor) = restoration, decidedFor == showsAdultGames { break }
            let startsFresh = restoration != .pending || (savedShowsAdultGames ?? showsAdultGames) != showsAdultGames
            if startsFresh { savedNavigation = Data() }
            let restored = await restorable()
            guard !Task.isCancelled else { return }
            restoration = .decided(restored, startsFresh: startsFresh, showsAdultGames: showsAdultGames)
        }
        savedShowsAdultGames = model.showsAdultGames
    }

    private func restorable() async -> SavedNavigation? {
        #if DEBUG
        // `-HydraRoute` opens its own screen; fake runs start where their arguments say, unless
        // `-HydraRestore YES` asks to test restoring.
        let defaults = UserDefaults.standard
        if DebugRoutes.requested != nil { return nil }
        if defaults.bool(forKey: "HydraFakes"), !defaults.bool(forKey: "HydraRestore") { return nil }
        #endif
        return await SavedNavigation.restoring(savedNavigation, session: dependencies.session, push: dependencies.push)
    }

    /// Android's `fadeIn(tween(400)) togetherWith fadeOut(tween(300))`; tween's default easing is
    /// FastOutSlowIn, cubic-bezier(0.4, 0, 0.2, 1).
    private static let launchTransition = AnyTransition.asymmetric(
        insertion: .opacity.animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.4)),
        removal: .opacity.animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.3))
    )
}
