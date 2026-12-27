#if DEBUG
import Foundation
import HydraData
import HydraModel
import HydraUI

/// `-HydraOpen library.<state>` (Debug only): opens a state that needs taps (a sheet, an alert,
/// the Properties page, the search) so it can be screenshot. The list is at the top of
/// `LibraryScreen.swift`.
enum LibraryDebug {
    static var state: String? { open(prefix: "library.") }

    /// `hiddenGames.<loading|error>`.
    static var hiddenGamesState: HiddenGamesUiState? {
        switch open(prefix: "hiddenGames.") {
        case "loading": .loading
        case "error": .error
        default: nil
        }
    }

    private static func open(prefix: String) -> String? {
        DebugOpen.state(in: String(prefix.dropLast()))
    }

    /// `library.restored`: what scene storage would hand back after iOS ended the app mid-search.
    static var restoredFilters: LibrarySavedFilters? {
        guard state == "restored" else { return nil }
        return LibrarySavedFilters(query: "ha", category: LibraryCategory.all.rawValue, sort: LibrarySort.titleAsc.rawValue, viewMode: LibraryViewMode.grid.rawValue)
    }

    /// The artwork kind `library.properties.<kind>` asks for.
    static var artworkKind: ArtworkKind? {
        guard let state, state.hasPrefix("properties.") else { return nil }
        return ArtworkKind.allCases.first { "properties.\($0.rawValue)" == state }
    }

    /// Puts the tab in the requested state once the library has loaded.
    @MainActor static func open(model: LibraryViewModel, nav: LibraryNav, search: (String) -> Void, toast: ToastAction) async {
        guard let state else { return }
        while model.uiState.isLoading {
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return }
        }
        let games = model.uiState.allGames
        guard let game = games.first?.game.id, let collection = model.uiState.collections.first?.id else { return }
        let classic = games.first { $0.isClassic }?.game.id ?? game
        /// Pushes Properties, then opens `sheet` over it once the push has settled.
        func overProperties(_ gameId: String, _ open: @escaping () -> Void) async {
            nav.properties = gameId
            try? await Task.sleep(for: .milliseconds(900))
            open()
        }
        switch state {
        case "sortFilter": nav.sheet = .sortFilter
        case "sortFilterCustom":
            model.onCollectionSelect(.custom(id: collection, name: model.uiState.collections[0].name))
            nav.sheet = .sortFilter
        case "gameCollection": nav.sheet = .gameCollection(game)
        case "collectionOptions": nav.sheet = .collectionOptions(collection)
        case "reorder": nav.sheet = .reorderCollection(collection)
        case "createCollection": nav.sheet = .createCollection(addGameId: nil)
        case "renameCollection": nav.sheet = .renameCollection(collection)
        case "deleteCollection": nav.alert = .deleteCollection(collection)
        case "resetOrder": nav.alert = .resetCollectionOrder(collection)
        case "removeGame": nav.alert = .removeGame(game)
        case "removed": removeWithUndo(game, model: model, nav: nav, toast: toast)
        case "updatePlaytime": await overProperties(game) { nav.sheet = .updatePlaytime(game) }
        case "resetPlaytime": await overProperties(game) { nav.sheet = .resetPlaytime(game) }
        case "resetAchievements": await overProperties(game) { nav.sheet = .resetAchievements(game) }
        case "resetAchievementsRA": await overProperties(classic) { nav.sheet = .resetAchievements(classic) }
        case "propertiesRemove": await overProperties(game) { nav.alert = .removeGame(game) }
        case "search":
            for query in ["hades", "elden"] { await model.rememberSearch(query) }
            search("")
        case "suggestions", "searchSubmitted":
            await model.rememberSearch("elden")
            search("el")
        case "noResults": model.onQueryChange("zzz")
        case "emptyCollection": model.onCollectionSelect(.custom(id: "c-backlog", name: "Backlog"))
        default:
            if state.hasPrefix("properties") { nav.properties = game }
        }
    }
}
#endif
