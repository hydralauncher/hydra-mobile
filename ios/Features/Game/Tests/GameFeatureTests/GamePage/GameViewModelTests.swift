import Foundation
import Testing
import HydraData
import HydraModel
import HydraUI
@testable import GameFeature

/// Waits for `condition`, giving the view model's tasks a chance to run; false on timeout.
@MainActor
func eventually(timeout: Duration = .seconds(2), _ condition: @MainActor () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while !condition() {
        if clock.now >= deadline { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

@MainActor
private func makeModel(
    gameId: String = FakeData.witcher.id,
    fromSurprise: Bool = false,
    catalogue: any CatalogueRepository = FakeCatalogueRepository(),
    library: FakeLibraryRepository = FakeLibraryRepository(games: []),
    network: FakeNetworkMonitor = FakeNetworkMonitor(),
    screenshots: any ScreenshotsRepository = FakeScreenshotsRepository()
) -> GameViewModel {
    let preferences = InMemoryKeyValueStore()
    return GameViewModel(
        gameId: gameId,
        fromSurprise: fromSurprise,
        catalogue: catalogue,
        library: library,
        networkMonitor: network,
        screenshots: screenshots,
        displayPreferences: PreferencesDisplayRepository(store: preferences),
        cloud: FakeCloudRepository()
    )
}

@MainActor
@Suite struct GameViewModelTests {
    @Test func loadsTheGame() async {
        let model = makeModel()
        #expect(model.uiState.details == nil)
        model.start()
        #expect(await eventually { model.uiState.details?.game.id == FakeData.witcher.id })
    }

    @Test func unknownGameIsNotFound() async {
        let model = makeModel(gameId: "steam:0")
        model.start()
        #expect(await eventually {
            if case .notFound = model.uiState { true } else { false }
        })
    }

    @Test func failureShowsTheErrorAndRetryReloads() async {
        let calls = Counter()
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), gameDetails: { _, base in
            calls.increment() == 1 ? AsyncThrowingStream { $0.finish(throwing: URLError(.timedOut)) } : base
        })
        let model = makeModel(catalogue: catalogue)
        model.start()
        #expect(await eventually {
            if case .error = model.uiState { true } else { false }
        })
        model.retry()
        #expect(await eventually { model.uiState.details != nil })
    }

    @Test func onlyOneLibraryEditRunsAtATime() async {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        #expect(model.addToLibrary())
        // Still running: other taps are dropped.
        #expect(!model.addToLibrary())
        #expect(!model.toggleFavorite())
        #expect(await eventually { !model.libraryBusy })
        let games = await firstValue(library.games())
        #expect(games.contains { $0.includes(gameId: FakeData.witcher.id) })
    }

    @Test func undoTappedMidEditRunsAfterIt() async {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        #expect(model.addToLibrary())
        model.undoAdd()
        #expect(await eventually { !model.libraryBusy })
        let games = await firstValue(library.games())
        #expect(!games.contains { $0.includes(gameId: FakeData.witcher.id) })
    }

    @Test func resettingAchievementsReloadsThePageOnce() async {
        let library = FakeLibraryRepository()
        let calls = Counter()
        let callsAfterOneReload = 2
        let timeForAnotherReload: Duration = .milliseconds(100)
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), gameDetails: { _, base in
            calls.increment()
            return base
        })
        let model = makeModel(catalogue: catalogue, library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        #expect((try? await library.setPinned(gameId: FakeData.witcher.id, pinned: true)) == true)
        #expect((try? await library.resetAchievements(gameId: FakeData.witcher.id)) == true)
        #expect(await eventually { calls.value == callsAfterOneReload })
        #expect(model.uiState.details != nil)
        #expect((try? await library.setPinned(gameId: FakeData.witcher.id, pinned: false)) == true)
        try? await Task.sleep(for: timeForAnotherReload)
        #expect(calls.value == callsAfterOneReload)
    }

    @Test func heartOnAGameNotInTheLibraryAddsItAsAFavorite() async {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        #expect(model.addToLibrary(favorite: true))
        #expect(await eventually { !model.libraryBusy })
        let games = await firstValue(library.games())
        #expect(games.first { $0.includes(gameId: FakeData.witcher.id) }?.isFavorite == true)
    }

    @Test func heartOnAGameBeingRemovedKeepsItAFavorite() async throws {
        let library = FakeLibraryRepository()
        let model = makeModel(library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        let removal = try #require(library.beginRemove(gameId: FakeData.witcher.id))
        #expect(model.addToLibrary(favorite: true))
        #expect(await eventually { !model.libraryBusy })
        #expect(!removal.undo())
        let entry = await firstValue(library.games()).first { $0.includes(gameId: FakeData.witcher.id) }
        #expect(entry?.isFavorite == true)
        #expect(entry?.playtimeMinutes == 5_400)
    }

    @Test func offlineIsReadFromTheNetwork() {
        let network = FakeNetworkMonitor(online: false)
        let model = makeModel(network: network)
        #expect(model.isOffline)
        network.setOnline(true)
        #expect(!model.isOffline)
    }

    @Test func suggestionSkipsTheCurrentGame() async {
        let picks = Picks([FakeData.witcher.id, FakeData.hades.id])
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), surpriseGameId: { picks.next() })
        let model = makeModel(fromSurprise: true, catalogue: catalogue)
        model.start()
        var picked: String?
        #expect(await eventually {
            model.takeSuggestion { picked = $0 }
            return picked != nil
        })
        #expect(picked == FakeData.hades.id)
    }

    @Test func suggestionGivesUpAfterThreeTries() async {
        let picks = Picks(Array(repeating: FakeData.witcher.id, count: 10))
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), surpriseGameId: { picks.next() })
        let model = makeModel(catalogue: catalogue)
        var picked: String?
        model.takeSuggestion { picked = $0 }
        #expect(await eventually { picks.taken == 3 })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(picked == nil)
        #expect(picks.taken == 3)
    }

    @Test func screenshotPreviewPrefersYourOwn() async {
        let model = makeModel()
        model.start()
        #expect(await eventually { model.screenshots != nil })
        #expect(model.screenshots?.mine == true)
        #expect((model.screenshots?.screenshots.count ?? 0) <= GameViewModel.screenshotPreviewSize)
    }

    @Test func screenshotPreviewFallsBackToTheCommunity() async {
        let mineless = FakeData.screenshots.filter { $0.owner.id != FakeData.me.id }
        let model = makeModel(screenshots: FakeScreenshotsRepository(screenshots: mineless))
        model.start()
        #expect(await eventually { model.screenshots != nil })
        #expect(model.screenshots?.mine == false)
    }

    @Test func noScreenshotPreviewWhenTheFeatureIsOff() async {
        let model = makeModel(screenshots: FakeScreenshotsRepository(features: ScreenshotFeatures(enabled: false, comments: false)))
        model.start()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(model.screenshots == nil)
    }

    @Test func reviewedIsUnknownSignedOut() async {
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), hasReviewed: { _ in true })
        let model = makeModel(catalogue: catalogue)
        model.loadReviewed(signedIn: true)
        #expect(await eventually { model.hasReviewed == true })
        model.loadReviewed(signedIn: false)
        #expect(model.hasReviewed == nil)
    }

    @Test func postedReviewMarksTheGameReviewed() async {
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), submitReview: { _, _, _ in true })
        let model = makeModel(catalogue: catalogue)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        model.openReview(score: 5)
        model.setReviewText("Great game")
        #expect(await model.submitReview() == true)
        #expect(model.hasReviewed == true)
        #expect(!model.composer.draft.isOpen)
        #expect(model.composer.draft.text.isEmpty)
    }

    @Test func failedReviewKeepsTheDraft() async {
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), submitReview: { _, _, _ in throw URLError(.timedOut) })
        let model = makeModel(catalogue: catalogue)
        model.openReview(score: 2)
        model.setReviewText("Meh")
        #expect(await model.submitReview() == false)
        #expect(model.hasReviewed == nil)
        #expect(model.composer.draft.text == "Meh")
        #expect(model.composer.draft.isOpen)
    }

    @Test func unreadyDraftIsNotSent() async {
        let model = makeModel()
        model.openReview(score: 0)
        #expect(await model.submitReview() == nil)
    }

    @Test func aStaleReviewedAnswerNeverWins() async {
        // The first check answers late: the second, asked after it, is the one that counts.
        let calls = Counter()
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), hasReviewed: { _ in
            if calls.increment() == 1 {
                try? await Task.sleep(for: .milliseconds(150))
                return true
            }
            return false
        })
        let model = makeModel(catalogue: catalogue)
        model.loadReviewed(signedIn: true)
        model.loadReviewed(signedIn: true)
        #expect(await eventually { model.hasReviewed == false })
        try? await Task.sleep(for: .milliseconds(250))
        #expect(model.hasReviewed == false)
    }

    @Test func signingOutDropsAReviewedCheckOnItsWay() async {
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), hasReviewed: { _ in
            try? await Task.sleep(for: .milliseconds(100))
            return true
        })
        let model = makeModel(catalogue: catalogue)
        model.loadReviewed(signedIn: true)
        model.loadReviewed(signedIn: false)
        try? await Task.sleep(for: .milliseconds(250))
        #expect(model.hasReviewed == nil)
    }

    @Test func comingBackFromAPushedScreenDoesNotReload() async {
        // SwiftUI starts the page's `.task` again on the way back; the game stays as it was.
        let calls = Counter()
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), gameDetails: { _, base in
            _ = calls.increment()
            return base
        })
        let model = makeModel(catalogue: catalogue)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        model.start()
        model.loadReviewed(signedIn: true)
        #expect(model.uiState.details != nil)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(calls.value == 1)
        #expect(model.uiState.details != nil)
    }

    @Test func nextSuggestionReplacesThisPage() async {
        let picks = Picks([FakeData.hades.id])
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), surpriseGameId: { picks.next() })
        let model = makeModel(fromSurprise: true, catalogue: catalogue)
        let routes = Routes()
        let stack = StackAction(replaceTop: { routes.replaced.append($0) }, backOrPush: { _, route in routes.pushed.append(route) })
        model.rollSuggestion(on: stack)
        #expect(await eventually { !routes.replaced.isEmpty })
        #expect(routes.replaced == [.game(gameId: FakeData.hades.id, fromSurprise: true)])
        #expect(routes.pushed.isEmpty)
    }
}

// MARK: - Library taps

@MainActor
@Suite struct GameLibraryActionsTests {
    private func actions(_ model: GameViewModel, signedIn: Bool = true) -> (GameLibraryActions, Toasts) {
        let toasts = Toasts()
        let toast = ToastAction { toasts.shown.append($0) }
        let account = AccountAccess(signedIn: signedIn, requestSignIn: { toasts.signInRequests += 1 })
        let actions = GameLibraryActions(model: model, signedIn: signedIn, toast: toast, promptSignIn: SignInSnackbarAction(toast: toast, account: account))
        return (actions, toasts)
    }

    @Test func guestsAreAskedToSignIn() async {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        let (actions, toasts) = actions(model, signedIn: false)
        actions.add()
        actions.addAsFavorite()
        #expect(toasts.shown.map(\.message) == ["Sign in to add games to your library", "Sign in to favorite games"])
        toasts.shown.last?.action?.perform()
        #expect(toasts.signInRequests == 1)
        #expect(!model.libraryBusy)
    }

    @Test func offlineTapsChangeNothing() async {
        let model = makeModel(network: FakeNetworkMonitor(online: false))
        let (actions, toasts) = actions(model)
        actions.add()
        actions.toggleFavorite()
        #expect(toasts.shown.count == 2)
        #expect(toasts.shown.allSatisfy { $0.message == "You're offline. Try again once you're connected." && $0.action == nil })
        #expect(!model.libraryBusy)
    }

    @Test func addOffersUndo() async {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        let (actions, toasts) = actions(model)
        actions.add()
        // A second tap while the add runs is dropped, without a second toast.
        actions.add()
        #expect(toasts.shown.map(\.message) == ["Added to your library"])
        #expect(toasts.shown.first?.action?.title == "Undo")
        #expect(await eventually { !model.libraryBusy })
        #expect(await inLibrary(library))
        toasts.shown.first?.action?.perform()
        #expect(await eventually { !model.libraryBusy })
        #expect(!(await inLibrary(library)))
    }

    private func inLibrary(_ library: FakeLibraryRepository) async -> Bool {
        await firstValue(library.games()).contains { $0.includes(gameId: FakeData.witcher.id) }
    }
}

// MARK: - Support

private func firstValue<T: Sendable>(_ stream: AsyncStream<T>) async -> T {
    for await value in stream { return value }
    fatalError("Stream finished without a value")
}

private final class Counter: Sendable {
    private let count = Locked(0)

    var value: Int { count.update { $0 } }

    @discardableResult func increment() -> Int { count.update { $0 += 1; return $0 } }
}

@MainActor
private final class Routes {
    var replaced: [AppRoute] = []
    var pushed: [AppRoute] = []
}

@MainActor
private final class Toasts {
    var shown: [Toast] = []
    var signInRequests = 0
}

private final class Picks: Sendable {
    private let state: Locked<(ids: [String], taken: Int)>

    init(_ ids: [String]) { state = Locked((ids, 0)) }

    var taken: Int { state.update { $0.taken } }

    func next() -> String? {
        state.update { state in
            guard state.taken < state.ids.count else { return nil }
            defer { state.taken += 1 }
            return state.ids[state.taken]
        }
    }
}

private final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()

    init(_ value: Value) { self.value = value }

    func update<T>(_ body: (inout Value) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}
