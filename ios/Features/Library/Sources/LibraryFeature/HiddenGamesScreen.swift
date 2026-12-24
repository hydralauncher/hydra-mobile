import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

enum HiddenGamesUiState {
    case loading
    case error
    case success(games: [LibraryGame], restoring: Set<String> = [])
}

@MainActor @Observable
final class HiddenGamesViewModel {
    private(set) var uiState = HiddenGamesUiState.loading
    /// Toasts waiting to be shown; the screen drains them with `takeMessages()`.
    private(set) var messages: [LibraryMessage] = []
    private let library: any LibraryRepository

    /// Previews pin a state here so the screen doesn't load over it.
    private let pinned: Bool

    init(library: any LibraryRepository, pinned state: HiddenGamesUiState? = nil) {
        self.library = library
        pinned = state != nil
        if let state { uiState = state }
    }

    /// Tests put the model in a state the fake repository can't produce.
    func pinForTest(_ state: HiddenGamesUiState) { uiState = state }

    /// Whether a load has finished; the list loads once, as Android's view model does in `init`,
    /// not each time the screen comes back from a game page.
    private var loaded = false

    /// Loads the list the first time the screen shows (again if that first load was cut short).
    func start() async {
        if loaded { return }
        await load()
    }

    func load() async {
        if pinned { return }
        uiState = .loading
        do {
            let games = try await library.hiddenGames()
            uiState = .success(games: games.sorted { $0.game.title.lowercased() < $1.game.title.lowercased() })
            loaded = true
        } catch is CancellationError {
            return
        } catch {
            uiState = .error
            loaded = true
        }
    }

    func restore(_ game: LibraryGame) async {
        let id = game.game.id
        guard case let .success(games, restoring) = uiState, !restoring.contains(id) else { return }
        uiState = .success(games: games, restoring: restoring.union([id]))
        let restored = (try? await library.restoreFromHiddenGames(game: game)) ?? false
        if case let .success(latest, latestRestoring) = uiState {
            uiState = .success(
                games: restored ? latest.filter { $0.game.id != id } : latest,
                restoring: latestRestoring.subtracting([id])
            )
        }
        messages.append(restored
            ? LibraryMessage(text: String(localized: "\(game.game.title) is back in your library", bundle: #bundle), style: .success)
            : LibraryMessage(text: LibraryCopy.hideFailed, style: .failure))
    }

    func takeMessages() -> [LibraryMessage] {
        defer { messages = [] }
        return messages
    }
}

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct HiddenGamesScreen: View {
    @State private var model: HiddenGamesViewModel

    public init(dependencies: HydraDependencies) {
        #if DEBUG
        _model = State(initialValue: HiddenGamesViewModel(library: dependencies.library, pinned: LibraryDebug.hiddenGamesState))
        #else
        _model = State(initialValue: HiddenGamesViewModel(library: dependencies.library))
        #endif
    }

    public var body: some View {
        HiddenGamesContent(model: model)
            .task { await model.start() }
    }
}

struct HiddenGamesContent: View {
    let model: HiddenGamesViewModel
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast

    var body: some View {
        Group {
            switch model.uiState {
            case .loading:
                ProgressView().tint(HydraColors.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(String(localized: "Loading", bundle: #bundle))
            case .error:
                EmptyState(icon: .info, title: String(localized: "Couldn't load hidden games", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                    Button { Task { await model.load() } } label: { Label(String(localized: "Retry", bundle: #bundle), hydraIcon: .sync) }
                        .hydraButton(.outline, size: .regular)
                }
            case let .success(games, restoring):
                if games.isEmpty {
                    EmptyState(
                        icon: .lock, title: String(localized: "No hidden games", bundle: #bundle),
                        message: String(localized: "Games you move to Hidden games leave your library and show up here.", bundle: #bundle)
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(games, id: \.game.id) { game in
                                row(game, restoring: restoring.contains(game.game.id))
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .scrollToTopOnTabReselect()
                }
            }
        }
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Hidden games", bundle: #bundle))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: model.messages, initial: true) {
            for message in model.takeMessages() { toast(Toast(message.text, style: message.style)) }
        }
    }

    private func row(_ game: LibraryGame, restoring: Bool) -> some View {
        HStack(spacing: 14) {
            Button { navigate(.game(gameId: game.game.id)) } label: {
                HStack(spacing: 14) {
                    GameCover(url: game.game.coverUrl, width: 44, cornerRadius: HydraRadius.small, classic: game.hasClassicCover)
                    Text(game.game.title)
                        .font(HydraFont.bodyLarge)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button(String(localized: "Unhide", bundle: #bundle)) { Task { await model.restore(game) } }
                .hydraButton(.outline, size: .small)
                .disabled(restoring)
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Previews

@MainActor private func previewHidden(_ state: HiddenGamesUiState) -> some View {
    NavigationStack { HiddenGamesContent(model: HiddenGamesViewModel(library: FakeLibraryRepository(), pinned: state)) }
        .tint(HydraColors.muted)
        .preferredColorScheme(.dark)
}

#Preview("Hidden games") { previewHidden(.success(games: FakeData.libraryGames)) }
#Preview("Empty") { previewHidden(.success(games: [])) }
#Preview("Error") { previewHidden(.error) }
#Preview("Loading") { previewHidden(.loading) }
