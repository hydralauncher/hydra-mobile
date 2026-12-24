// Debug screenshot states (see ios/AGENTS.md), with `-HydraFakes YES -HydraRoute game`:
//
// `-HydraOpen <state>` opens a tap-only state once the page has loaded:
// - `game.reviewSheet`: the review composer (signed in).
// - `game.options`: the game options sheet (games in the library, e.g. `-HydraGameFixture full`).
// - `game.pegi`: the PEGI rating sheet.
// - `game.fullscreen`: the full-screen media viewer.
// - `game.requirements`: system requirements expanded (`-HydraGameFixture full`).
// - `game.about`: the description expanded (`-HydraGameFixture full`).
// - `game.cover`: the classics cover viewer, lifted out of the hero (`-HydraGameFixture classic`);
//   add `game.coverTilt` to hold it tilted toward the top right, or `game.coverBack` to open it turned over.
// Android's game page has no collections or share actions, so there's no `game.collections`.
//
// `-HydraGameFixture <name>` reshapes the fake game: `full` (trailer, logo, languages,
// requirements, in the library), `bare` (nothing optional), `mature`, `classic`, `prompt` (the
// review prompt), `loading`, `error`, `notFound`. The fake details follow the fake library and
// session, so "Add to library" is `-HydraSignedOut YES` (nothing is in a guest's library) or removing
// the game in the options. Add `-HydraOffline YES` for no network, `-HydraGameScroll <points>` to see further
// down the page, and `-HydraGameSurprise YES` to open it as Surprise me does ("Next suggestion").

import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct GameScreen: View {
    @State private var model: GameViewModel
    @State private var ranking: GameRankingViewModel
    @State private var recompilations: GameRecompilationsViewModel
    @State private var reviewActions: ReviewActions

    public init(gameId: String, fromSurprise: Bool, dependencies: HydraDependencies) {
        var catalogue = dependencies.catalogue
        var fromSurprise = fromSurprise
        #if DEBUG
        if let fixture = GameDebugFixture.current { catalogue = fixture.catalogue(wrapping: catalogue) }
        if UserDefaults.standard.bool(forKey: "HydraGameSurprise") { fromSurprise = true }
        #endif
        let model = GameViewModel(
            gameId: gameId,
            fromSurprise: fromSurprise,
            catalogue: catalogue,
            library: dependencies.library,
            networkMonitor: dependencies.networkMonitor,
            screenshots: dependencies.screenshots,
            displayPreferences: dependencies.displayPreferences,
            cloud: dependencies.cloud
        )
        _model = State(initialValue: model)
        _ranking = State(initialValue: GameRankingViewModel(gameId: gameId, dependencies: dependencies))
        _recompilations = State(initialValue: GameRecompilationsViewModel(gameId: gameId, dependencies: dependencies))
        _reviewActions = State(initialValue: ReviewActions(
            onVote: { [model] in await model.voteReview($0, $1) },
            onDelete: { [model] in await model.deleteReview($0) },
            onReport: { [model] in await model.reportReview($0, $1, $2) }
        ))
    }

    public var body: some View {
        GamePage(model: model, ranking: ranking, recompilations: recompilations, reviewActions: reviewActions)
    }
}
