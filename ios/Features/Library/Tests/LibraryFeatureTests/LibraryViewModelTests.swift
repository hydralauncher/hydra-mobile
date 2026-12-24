import Foundation
import Testing
import HydraData
import HydraModel
@testable import LibraryFeature

@MainActor
struct LibraryViewModelTests {
    private struct Rig {
        let model: LibraryViewModel
        let library: FakeLibraryRepository
        let store: InMemoryKeyValueStore
        let network: FakeNetworkMonitor

        func owns(_ gameId: String) async -> Bool {
            await library.isInLibrary(gameId: gameId).first { _ in true } ?? false
        }
    }

    private static let hades = FakeData.hades.id

    private func rig(
        online: Bool = true,
        restoring saved: LibrarySavedFilters? = nil,
        library: FakeLibraryRepository = FakeLibraryRepository()
    ) async -> Rig {
        let store = InMemoryKeyValueStore()
        let network = FakeNetworkMonitor(online: online)
        let model = LibraryViewModel(
            library: library,
            searchHistory: PreferencesLibrarySearchHistoryRepository(store: store),
            profile: FakeProfileRepository(),
            networkMonitor: network,
            displayPreferences: PreferencesDisplayRepository(store: store)
        )
        if let saved { model.restore(saved) }
        Task { await model.start() }
        await until { !model.uiState.isLoading }
        return Rig(model: model, library: library, store: store, network: network)
    }

    private func until(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    @Test func loadsEverythingBeforeLeavingTheLoadingState() async {
        let rig = await rig()
        #expect(!rig.model.uiState.isLoading)
        #expect(rig.model.uiState.games.count == FakeData.libraryGames.count)
        #expect(rig.model.uiState.me?.id == FakeData.me.id)
        #expect(rig.model.uiState.collections.count == 2)
    }

    @Test func favoritesComeFirstByDefault() async {
        let rig = await rig()
        #expect(rig.model.uiState.games.first?.isFavorite == true)
        rig.model.onFavoritesFirstToggle()
        await until { !rig.model.uiState.favoritesFirst }
        #expect(rig.model.uiState.games.map(\.game.title) == rig.model.uiState.games.map(\.game.title).sorted { $0.lowercased() < $1.lowercased() })
    }

    @Test func queryNarrowsTheGridAndClearFiltersRestoresIt() async {
        let rig = await rig()
        rig.model.onQueryChange("hades")
        #expect(rig.model.uiState.games.map(\.game.title) == ["Hades"])
        #expect(rig.model.uiState.hasActiveFilters)
        rig.model.clearFilters()
        #expect(rig.model.uiState.games.count == FakeData.libraryGames.count)
        #expect(!rig.model.uiState.hasActiveFilters)
    }

    @Test func filtersComeBackAfterIOSEndsTheApp() async throws {
        let before = await rig()
        let collection = try #require(before.model.uiState.collections.first)
        before.model.onQueryChange("ha")
        before.model.onCategorySelect(.pc)
        before.model.onSourcesChange([.epic, .steam])
        before.model.onCollectionSelect(.custom(id: collection.id, name: collection.name))
        before.model.onSortSelect(.custom)
        before.model.onViewModeSelect(.large)
        // What `@SceneStorage` keeps, through its bytes.
        let saved = try #require(LibrarySavedFilters.decoded(before.model.savedFilters.encoded))

        let after = await rig(restoring: saved)
        let state = after.model.uiState
        #expect(state.query == "ha")
        #expect(state.category == .pc)
        #expect(state.sources == [.epic, .steam])
        #expect(state.collectionFilter == .custom(id: collection.id, name: collection.name))
        #expect(state.sort == .custom)
        #expect(state.viewMode == .large)
        #expect(state.games.map(\.game.id) == before.model.uiState.games.map(\.game.id))
        #expect(after.model.savedFilters == before.model.savedFilters)
    }

    @Test func onlyTheFirstRestoreCounts() async {
        let rig = await rig(restoring: LibrarySavedFilters(query: "hades"))
        rig.model.onQueryChange("")
        rig.model.restore(LibrarySavedFilters(query: "hades"))
        #expect(rig.model.uiState.query.isEmpty)
    }

    @Test func unknownSavedValuesKeepTheirDefaults() async {
        let saved = LibrarySavedFilters(category: "gone", sources: ["gone"], sort: "gone", collection: "gone", viewMode: "gone")
        let rig = await rig(restoring: saved)
        #expect(rig.model.uiState.category == .all)
        #expect(rig.model.uiState.sources.isEmpty)
        #expect(rig.model.uiState.sort == .titleAsc)
        #expect(rig.model.uiState.collectionFilter == .all)
        #expect(rig.model.uiState.viewMode == .compact)
        #expect(LibrarySavedFilters.decoded(Data()) == nil)
        #expect(LibrarySavedFilters.decoded(Data("{".utf8)) == nil)
    }

    @Test func queryIsCappedAtTheDesktopsLimit() async {
        let rig = await rig()
        rig.model.onQueryChange(String(repeating: "a", count: 400))
        #expect(rig.model.uiState.query.count == 255)
    }

    @Test func choosingCategoryDropsFiltersItCannotShow() async {
        let rig = await rig()
        rig.model.onCategorySelect(.classics)
        rig.model.onSourcesChange([.steam])
        rig.model.onCategorySelect(.pc)
        rig.model.onConsolesChange(["Super Nintendo Entertainment System"])
        rig.model.onCategorySelect(.classics)
        #expect(rig.model.uiState.consoles.isEmpty == false || rig.model.uiState.category == .classics)
        rig.model.onCategorySelect(.pc)
        #expect(rig.model.uiState.consoles.isEmpty)
        rig.model.onCategorySelect(.classics)
        #expect(rig.model.uiState.sources.isEmpty)
    }

    @Test func customSortFallsBackToTitleWithoutACustomCollection() async {
        let rig = await rig()
        rig.model.onSortSelect(.custom)
        #expect(rig.model.uiState.sort == .titleAsc)
        rig.model.onCollectionSelect(.custom(id: "c-rpg", name: "RPGs"))
        #expect(rig.model.uiState.sort == .custom)
        rig.model.onCollectionSelect(.all)
        #expect(rig.model.uiState.sort == .titleAsc)
    }

    @Test func aDeletedCollectionFallsBackToAllGames() async {
        let rig = await rig()
        rig.model.onCollectionSelect(.custom(id: "c-rpg", name: "RPGs"))
        #expect(rig.model.uiState.games.count == 2)
        _ = try? await rig.library.deleteCollection(collectionId: "c-rpg")
        await until { rig.model.uiState.collectionFilter == .all }
        #expect(rig.model.uiState.collectionFilter == .all)
        #expect(rig.model.uiState.games.count == FakeData.libraryGames.count)
    }

    @Test func sortAndViewModeArePersistedAsPreferences() async {
        let rig = await rig()
        rig.model.onSortSelect(.mostPlayed)
        rig.model.onViewModeSelect(.large)
        let preferences = PreferencesDisplayRepository(store: rig.store).currentPreferences
        #expect(preferences.librarySort == "mostPlayed")
        #expect(preferences.libraryView == "large")
        rig.model.resetSortAndFilters()
        #expect(rig.model.uiState.sort == .titleAsc)
        #expect(rig.model.uiState.viewMode == .large)
    }

    @Test func togglingFavoriteEditsTheLibraryAndSaysSo() async {
        let rig = await rig()
        let id = FakeData.hades.id
        await rig.model.toggleFavorite(id)?.value
        #expect(rig.model.uiState.allGames.first { $0.game.id == id }?.isFavorite == true)
        #expect(rig.model.takeMessages().map(\.text) == ["Game added to favorites"])
    }

    @Test func offlineEditsAreNotTriedAndSayYoureOffline() async {
        let rig = await rig(online: false)
        await rig.model.togglePin(FakeData.hades.id)?.value
        #expect(rig.model.uiState.allGames.first { $0.game.id == FakeData.hades.id }?.isPinned == false)
        #expect(rig.model.takeMessages().map(\.text) == [LibraryCopy.offline])
    }

    @Test func collectionMembershipToggles() async {
        let rig = await rig()
        let id = FakeData.hades.id
        await rig.model.toggleCollection(gameId: id, collectionId: "c-backlog")?.value
        #expect(rig.model.uiState.allGames.first { $0.game.id == id }?.collectionIds == ["c-backlog"])
        await rig.model.toggleCollection(gameId: id, collectionId: "c-backlog")?.value
        #expect(rig.model.uiState.allGames.first { $0.game.id == id }?.collectionIds.isEmpty == true)
    }

    @Test func creatingACollectionCanAddTheGameToIt() async {
        let rig = await rig()
        let result = await rig.model.createCollection(name: "Co-op", addGameId: FakeData.hades.id)
        guard case let .saved(collection) = result else { Issue.record("not saved: \(result)"); return }
        await until { rig.model.uiState.collections.contains(collection) }
        #expect(rig.model.takeMessages().map(\.text) == ["Collection created"])
        await until { rig.model.uiState.allGames.first { $0.game.id == FakeData.hades.id }?.collectionIds.contains(collection.id) == true }
        #expect(rig.model.uiState.allGames.first { $0.game.id == FakeData.hades.id }?.collectionIds.contains(collection.id) == true)
    }

    @Test func aTakenNameComesBackInlineWithoutAToast() async {
        let rig = await rig()
        let result = await rig.model.createCollection(name: "rpgs", addGameId: nil)
        #expect(result == .nameInUse)
        #expect(rig.model.takeMessages().isEmpty)
    }

    @Test func offlineCollectionCreationFails() async {
        let rig = await rig(online: false)
        #expect(await rig.model.createCollection(name: "New", addGameId: nil) == .failed)
        #expect(rig.model.takeMessages().map(\.text) == [LibraryCopy.offline])
    }

    @Test func removeHidesAtOnceAndUndoBringsItBack() async throws {
        let rig = await rig()
        let removal = try #require(rig.model.requestRemove(Self.hades))
        await until { rig.model.gameFor(Self.hades) == nil }
        #expect(rig.model.gameFor(Self.hades) == nil)
        removal.undo()
        await until { rig.model.gameFor(Self.hades) != nil }
        #expect(rig.model.gameFor(Self.hades) != nil)
        await rig.model.commitRemove(removal)
        #expect(await rig.owns(Self.hades))
        #expect(rig.model.takeMessages().isEmpty)
    }

    /// The toast holds Undo for 4 s from when it shows; the removal must not commit while Undo is
    /// still on screen.
    @Test func theRemovalWaitsOutTheUndoToast() {
        #expect(LibraryViewModel.undoWindow > .seconds(4))
    }

    @Test func commitRemoveDeletesFromTheLibrary() async throws {
        let rig = await rig()
        let removal = try #require(rig.model.requestRemove(Self.hades))
        await rig.model.commitRemove(removal)
        #expect(!(await rig.owns(Self.hades)))
        #expect(!removal.undo())
        #expect(rig.model.takeMessages().isEmpty)
    }

    @Test func aFailedRemoveBringsTheGameBackWithAMessage() async throws {
        let rig = await rig(library: FakeLibraryRepository(faults: FakeFaults(failing: [.library])))
        let removal = try #require(rig.model.requestRemove(Self.hades))
        await rig.model.commitRemove(removal)
        #expect(rig.library.beginRemove(gameId: Self.hades) != nil)
        #expect(rig.model.takeMessages().map(\.text) == ["Failed to remove from library"])
    }

    @Test func anOfflineRemoveBringsTheGameBackAndSaysWhy() async throws {
        let rig = await rig(online: false)
        let removal = try #require(rig.model.requestRemove(Self.hades))
        #expect(!(await rig.owns(Self.hades)))
        await rig.model.commitRemove(removal)
        #expect(await rig.owns(Self.hades))
        #expect(rig.model.takeMessages().map(\.text) == [LibraryCopy.offline])
    }

    @Test func anUndoneRemoveSaysNothingWhenItsToastEndsOffline() async throws {
        let rig = await rig(online: false)
        let removal = try #require(rig.model.requestRemove(Self.hades))
        removal.undo()
        await rig.model.commitRemove(removal)
        #expect(rig.model.takeMessages().isEmpty)
    }

    @Test func removingAGameThatIsNotThereDoesNothing() async {
        let rig = await rig()
        #expect(rig.model.requestRemove("steam:missing") == nil)
        #expect(rig.model.takeMessages().isEmpty)
    }

    @Test func aStoreCopyFindsTheCardItIsMergedInto() async throws {
        var card = try #require(FakeData.libraryGames.first { $0.game.id == Self.hades })
        let epicCopy = "epic:hades"
        card.memberIds = [Self.hades, epicCopy]
        let rig = await rig(library: FakeLibraryRepository(games: [card]))
        #expect(rig.model.gameFor(epicCopy)?.game.id == Self.hades)
        await rig.model.togglePin(epicCopy)?.value
        await until { rig.model.gameFor(Self.hades)?.isPinned == true }
        #expect(rig.model.gameFor(Self.hades)?.isPinned == true)
    }

    @Test func savingTheOrderOfTheShownCollectionSwitchesToCustomSort() async {
        let rig = await rig()
        rig.model.onCollectionSelect(.custom(id: "c-rpg", name: "RPGs"))
        await rig.model.saveCollectionOrder(collectionId: "c-rpg", gameIds: [FakeData.eldenRing.id, FakeData.witcher.id]).value
        #expect(rig.model.uiState.sort == .custom)
        await until { rig.model.uiState.games.first?.game.id == FakeData.eldenRing.id }
        #expect(rig.model.uiState.games.map(\.game.id) == [FakeData.eldenRing.id, FakeData.witcher.id])
    }

    @Test func searchHistoryIsRememberedAndForgotten() async {
        let rig = await rig()
        await rig.model.rememberSearch("hades")
        await until { rig.model.uiState.recentSearches == ["hades"] }
        #expect(rig.model.uiState.recentSearches == ["hades"])
        await rig.model.forgetSearch("hades")
        await until { rig.model.uiState.recentSearches.isEmpty }
        #expect(rig.model.uiState.recentSearches.isEmpty)
    }

    @Test func syncSaysWhenItWorked() async {
        let rig = await rig()
        await rig.model.sync()
        #expect(rig.model.takeMessages().map(\.text) == ["Library synced"])
        #expect(!rig.model.uiState.isSyncing)
    }

    @Test func offlineSyncDoesNotRun() async {
        let rig = await rig(online: false)
        await rig.model.sync()
        #expect(rig.model.takeMessages().map(\.text) == [LibraryCopy.offline])
    }

    @Test func hidingFromOthersAndMovingToHiddenGames() async {
        let rig = await rig()
        let id = FakeData.hades.id
        await rig.model.toggleHiddenFromOthers(id)?.value
        #expect(rig.model.takeMessages().map(\.text) == ["Hidden from other people"])
        await rig.model.moveToHiddenGames(id).value
        await until { rig.model.uiState.allGames.contains { $0.game.id == id } == false }
        #expect(rig.model.uiState.allGames.contains { $0.game.id == id } == false)
    }

    @Test func playtimeEditsReportBack() async {
        let rig = await rig()
        let id = FakeData.hades.id
        await rig.model.updatePlaytime(gameId: id, hydraMinutes: 120).value
        await rig.model.resetPlaytime(id).value
        await rig.model.resetAchievements(id).value
        #expect(rig.model.takeMessages().map(\.text) == ["Playtime updated successfully", "Playtime reset successfully", "Achievements successfully reset"])
    }
}

@MainActor
struct HiddenGamesViewModelTests {
    /// Android loads in the view model's `init`; coming back from a game page doesn't reload.
    @Test func loadsOnceNotOnEveryAppearance() async {
        let model = HiddenGamesViewModel(library: FakeLibraryRepository(hiddenGames: [FakeData.libraryGames[0]]))
        await model.start()
        guard case .success = model.uiState else { Issue.record("not loaded"); return }
        model.pinForTest(.error)
        await model.start()
        guard case .error = model.uiState else { Issue.record("reloaded on the second appearance"); return }
        await model.load()
        guard case .success = model.uiState else { Issue.record("Retry should still reload"); return }
    }

    @Test func loadsHiddenGamesSortedByTitle() async {
        let model = HiddenGamesViewModel(library: FakeLibraryRepository(hiddenGames: [FakeData.libraryGames[1], FakeData.libraryGames[0]]))
        await model.load()
        guard case let .success(games, _) = model.uiState else { Issue.record("not loaded"); return }
        #expect(games.map(\.game.title) == ["ELDEN RING", "The Witcher 3: Wild Hunt"])
    }

    @Test func unhidingRemovesTheRowAndSaysSo() async {
        let hidden = FakeData.libraryGames[2]
        let model = HiddenGamesViewModel(library: FakeLibraryRepository(hiddenGames: [hidden]))
        await model.load()
        await model.restore(hidden)
        guard case let .success(games, restoring) = model.uiState else { Issue.record("not loaded"); return }
        #expect(games.isEmpty && restoring.isEmpty)
        #expect(model.takeMessages().map(\.text) == ["Hades is back in your library"])
    }

    @Test func aRefusedUnhideKeepsTheRow() async {
        let model = HiddenGamesViewModel(library: FakeLibraryRepository(hiddenGames: []))
        let stranger = FakeData.libraryGames[2]
        await model.load()
        // Not in the fake's hidden list, so the repository refuses.
        model.pinForTest(.success(games: [stranger]))
        await model.restore(stranger)
        guard case let .success(games, _) = model.uiState else { Issue.record("lost state"); return }
        #expect(games.count == 1)
        #expect(model.takeMessages().map(\.text) == [LibraryCopy.hideFailed])
    }
}

@MainActor
struct GamePropertiesViewModelTests {
    private func model(subscriber: Bool = true) async -> GamePropertiesViewModel {
        let me = UserSummary(id: "u", displayName: "U", avatarUrl: nil, isCloudSubscriber: subscriber)
        let model = GamePropertiesViewModel(library: FakeLibraryRepository(), profile: FakeProfileRepository(me: me))
        Task { await model.start() }
        for _ in 0..<400 where model.canSaveArtwork != subscriber { try? await Task.sleep(for: .milliseconds(5)) }
        return model
    }

    @Test func onlyCloudSubscribersCanSaveArtwork() async {
        #expect(await model(subscriber: true).canSaveArtwork)
        #expect(await model(subscriber: false).canSaveArtwork == false)
    }

    @Test func loadsOptionsOncePerKind() async {
        let model = await model()
        await model.load(gameId: FakeData.hades.id, kind: .cover)?.value
        guard case let .loaded(options)? = model.options[.cover] else { Issue.record("not loaded"); return }
        #expect(options.count == 1)
        #expect(model.options[.hero] == nil)
        #expect(model.load(gameId: FakeData.hades.id, kind: .cover) == nil)
    }

    /// Switching kinds cancels the view's task; that must not leave the kind marked failed.
    @Test func aLoadOutlivesTheTaskThatAskedForIt() async {
        let model = await model()
        let caller = Task { model.load(gameId: FakeData.hades.id, kind: .logo) }
        caller.cancel()
        await caller.value?.value
        guard case .loaded? = model.options[.logo] else { Issue.record("expected loaded, got \(String(describing: model.options[.logo]))"); return }
    }

    @Test func selectingResettingAndFailingSaysSo() async {
        let model = await model()
        let id = FakeData.hades.id
        await model.select(gameId: id, kind: .cover, option: ArtworkOption(id: 1, url: "u", thumbnailUrl: "t"))
        await model.reset(gameId: id, kind: .cover)
        await model.select(gameId: "steam:missing", kind: .cover, option: ArtworkOption(id: 1, url: "u", thumbnailUrl: "t"))
        model.reportUploadFailed()
        #expect(model.takeMessages().map(\.text) == ["Artwork updated", "Artwork reset to default", "Failed to update assets", "Failed to update assets"])
        #expect(!model.isBusy)
    }
}

@MainActor
struct LibraryNavTests {
    @Test func theFollowUpRunsOnceTheSheetHasGone() {
        let nav = LibraryNav()
        nav.sheet = .sortFilter
        var ran = 0
        nav.closeSheet { ran += 1 }
        #expect(nav.sheet == nil)
        #expect(ran == 0)
        nav.sheetDismissed()
        #expect(ran == 1)
    }

    /// Android's `dismissing` guard: a second tap while the sheet animates away does nothing, so
    /// an alert never tries to show over a sheet that is still leaving.
    @Test func aSecondTapWhileTheSheetLeavesIsIgnored() {
        let nav = LibraryNav()
        nav.sheet = .gameActions("g")
        var calls: [String] = []
        nav.closeSheet { calls.append("pin") }
        nav.closeSheet { calls.append("remove") }
        #expect(calls.isEmpty)
        nav.sheetDismissed()
        #expect(calls == ["pin"])
        nav.sheet = .gameActions("g")
        nav.closeSheet { calls.append("again") }
        nav.sheetDismissed()
        #expect(calls == ["pin", "again"])
    }

    @Test func withNoSheetTheFollowUpRunsAtOnce() {
        let nav = LibraryNav()
        var ran = false
        nav.closeSheet { ran = true }
        #expect(ran)
        #expect(!nav.dismissing)
    }

    @Test func aRequestedMenuWaitsForTheLibrary() async {
        let model = LibraryViewModel(dependencies: .fake())
        let nav = LibraryNav()
        nav.requestedMenu = FakeData.hades.id
        nav.openRequestedMenu(in: model)
        #expect(nav.sheet == nil)
        #expect(nav.requestedMenu == FakeData.hades.id)

        let observing = Task { await model.start() }
        defer { observing.cancel() }
        await loaded(model)
        nav.openRequestedMenu(in: model)
        #expect(nav.sheet == .gameActions(FakeData.hades.id))
        #expect(nav.requestedMenu == nil)
    }

    @Test func aRequestedMenuForAGameThatLeftTheLibraryOpensNothing() async {
        let model = LibraryViewModel(dependencies: .fake())
        let observing = Task { await model.start() }
        defer { observing.cancel() }
        await loaded(model)
        let nav = LibraryNav()
        nav.requestedMenu = "steam:missing"
        nav.openRequestedMenu(in: model)
        #expect(nav.sheet == nil)
        #expect(nav.requestedMenu == nil)
    }

    private func loaded(_ model: LibraryViewModel) async {
        let attempts = 400
        let pollInterval: Duration = .milliseconds(5)
        for _ in 0..<attempts where model.uiState.isLoading { try? await Task.sleep(for: pollInterval) }
    }

    @Test func swipingTheSheetAwayRunsNothing() {
        let nav = LibraryNav()
        nav.sheet = .sortFilter
        nav.sheet = nil
        nav.sheetDismissed()
        #expect(!nav.dismissing)
    }
}
