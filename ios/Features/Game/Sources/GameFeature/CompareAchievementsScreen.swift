import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` sample data (Debug): `subpages.fixtures` (a ready comparison),
/// `compare.needsCloud`, `compare.hidden`, `compare.guest`, `subpages.failed`, `subpages.loading`.
public struct CompareAchievementsScreen: View {
    @State private var model: CompareAchievementsViewModel
    /// The filter, sort, query and reveals, kept when iOS ends the app (Android's
    /// `SavedStateHandle`).
    @RouteSaved("compare") private var saved: CompareSavedState?
    @Environment(\.navigate) private var navigate

    public init(gameId: String, userId: String, dependencies: HydraDependencies) {
        #if DEBUG
        let dependencies = dependencies.withDebugFixtures()
        #endif
        _model = State(initialValue: CompareAchievementsViewModel(
            gameId: gameId,
            userId: userId,
            catalogue: dependencies.catalogue,
            displayPreferences: dependencies.displayPreferences
        ))
    }

    public var body: some View {
        CompareAchievementsContent(model: model) { navigate(.game(gameId: model.gameId)) }
            .task(id: model.attempt) {
                model.restore(saved)
                await model.loadComparison()
            }
            .task { await model.loadGame() }
            .task { await model.observePreferences() }
            .onChange(of: model.savedState) { _, state in saved = state }
    }
}
