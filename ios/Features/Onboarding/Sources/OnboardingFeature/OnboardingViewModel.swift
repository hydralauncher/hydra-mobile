import Foundation
import Observation
import HydraData
import HydraDesign
import HydraModel
import HydraUI

struct OnboardingUiState: Equatable {
    var games: [Game] = []
    var classics: [Game] = []
    var signInOpen = false
    var signInFailed = false
}

@MainActor @Observable
final class OnboardingViewModel {
    private(set) var state = OnboardingUiState()

    var returning: Bool {
        finished || state.signInOpen && activePresenter?.returning == true
    }

    private(set) var finished = false

    let signInURL: URL

    var signInHost: String {
        signInURL.host() ?? ""
    }

    @ObservationIgnored private let hotGames: @Sendable () -> AsyncThrowingStream<[CatalogueEntry], any Error>
    @ObservationIgnored private let classicGames: @Sendable () async throws -> [Game]
    @ObservationIgnored private let classicsGrace: Duration
    @ObservationIgnored private let onFinished: @MainActor () -> Void
    private var activePresenter: SignInPresenter?

    static let gameCount = 19
    static let classicCount = 10
    static let defaultClassicsGrace: Duration = .milliseconds(1_000)

    convenience init(
        catalogue: any CatalogueRepository,
        session: any SessionRepository,
        onFinished: @escaping @MainActor () -> Void,
        language: String = DeviceLocale.languageCode
    ) {
        self.init(
            hotGames: { catalogue.catalogue(category: .hotNow, take: 24) },
            classics: {
                try await catalogue.searchPage(query: "", mode: .classics, filters: CatalogueFilters(), skip: 0).games
            },
            session: session,
            onFinished: onFinished,
            language: language
        )
    }

    init(
        hotGames: @escaping @Sendable () -> AsyncThrowingStream<[CatalogueEntry], any Error>,
        classics: @escaping @Sendable () async throws -> [Game],
        classicsGrace: Duration = OnboardingViewModel.defaultClassicsGrace,
        session: any SessionRepository,
        onFinished: @escaping @MainActor () -> Void,
        language: String = DeviceLocale.languageCode
    ) {
        self.hotGames = hotGames
        classicGames = classics
        self.classicsGrace = classicsGrace
        self.onFinished = onFinished
        signInURL = session.signInURL(language: language)
    }

    func start() async {
        let classics = Task { [classicGames] in
            do {
                return try await classicGames().withCovers(Self.classicCount)
            } catch {
                return []
            }
        }
        defer { classics.cancel() }
        let entries: [CatalogueEntry]
        do {
            entries = try await Self.first(of: hotGames())
        } catch is CancellationError {
            return
        } catch {
            entries = []
        }
        let games = Self.showcase(entries)
        let retro = await Self.value(of: classics, within: classicsGrace)
        guard !Task.isCancelled else { return }
        state.games = games
        state.classics = retro
    }

    func signIn(using presenter: SignInPresenter?) async {
        guard let presenter, !state.signInOpen, !finished else { return }
        activePresenter = presenter
        state.signInOpen = true
        state.signInFailed = false
        let outcome = await presenter.signIn()
        activePresenter = nil
        switch outcome {
        case .signedIn:
            finished = true
            onFinished()
        case .cancelled:
            state.signInOpen = false
        case .failed:
            state.signInOpen = false
            state.signInFailed = true
        }
    }

    static func showcase(_ entries: [CatalogueEntry]) -> [Game] {
        entries
            .map(\.game)
            .filter { game in !game.genres.contains { $0.caseInsensitiveCompare("Utilities") == .orderedSame } }
            .withCovers(gameCount)
    }

    nonisolated private static func value(of task: Task<[Game], Never>, within grace: Duration) async -> [Game] {
        await withTaskGroup(of: [Game]?.self) { group in
            group.addTask { await task.value }
            group.addTask {
                try? await Task.sleep(for: grace)
                return nil
            }
            let first = await group.next() ?? nil
            if first == nil { task.cancel() }
            group.cancelAll()
            return first ?? []
        }
    }

    nonisolated private static func first<T>(of stream: AsyncThrowingStream<T, any Error>) async throws -> T {
        for try await value in stream { return value }
        try Task.checkCancellation()
        throw EmptyStreamError()
    }

    private struct EmptyStreamError: Error {}
}

extension [Game] {
    func withCovers(_ count: Int) -> [Game] {
        var seen = Set<String>()
        return filter { !$0.coverUrl.trimmingCharacters(in: .whitespaces).isEmpty }
            .filter { seen.insert($0.id).inserted }
            .prefix(count)
            .map { $0 }
    }
}
