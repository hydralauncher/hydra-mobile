import Foundation
import HydraData
import HydraModel
import HydraUI

// MARK: - Cloud saves overview

struct CloudSavesUiState: Equatable {
    var active: Bool
    var games: CloudLoad<CloudGames> = .loading
    var subscription: CloudSubscription?
}

@MainActor @Observable
final class CloudSavesViewModel {
    private(set) var state: CloudSavesUiState
    private(set) var refreshing = false

    private let repository: any CloudRepository
    private let settings: any SettingsRepository
    private let refreshFailureQueue = EventQueue<Void>()
    private var refreshJob: Task<Void, Never>?
    /// Bumped by every refresh, so a job that was replaced can't touch the state.
    private var refreshGeneration = 0
    private var refreshRunning = false
    /// A refresh ran to the end (it wasn't cancelled by leaving the screen).
    private var loaded = false
    /// The last `cloudActive` value seen, kept while the screen is away.
    private var observedActive: Bool?

    init(repository: any CloudRepository, settings: any SettingsRepository) {
        self.repository = repository
        self.settings = settings
        state = CloudSavesUiState(active: repository.currentCloudActive)
    }

    /// Fires once when a pull to refresh couldn't load the games.
    func refreshFailures() -> AsyncStream<Void> { refreshFailureQueue.stream() }

    /// Observes the subscription, whether Hydra Cloud is active, and changes to the saves.
    func start() async {
        // Android's view model keeps listening while a game's page covers this one; here the
        // observation stops, so catch up on what changed meanwhile without blanking the list.
        if observedActive == true, state.active, loaded { refresh(quietly: true) }
        defer { refreshJob?.cancel() }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [settings] in
                for await value in settings.settings() {
                    await self.setSubscription(value.cloud)
                }
            }
            group.addTask { [repository] in
                for await active in repository.cloudActive {
                    await self.setActive(active)
                }
            }
            group.addTask { [repository] in
                for await _ in repository.changes {
                    await self.refreshIfActive()
                }
            }
        }
    }

    private func setSubscription(_ cloud: CloudSubscription?) {
        if state.subscription != cloud { state.subscription = cloud }
    }

    /// Android's `cloudActive.collect { if (active) refresh() }`: a StateFlow repeats nothing, so
    /// only a change (or the first value) reloads, not the replay when the screen comes back.
    private func setActive(_ active: Bool) {
        let wasActive = observedActive
        observedActive = active
        state.active = active
        if active && (wasActive != true || !loaded) { refresh() }
    }

    private func refreshIfActive() {
        if state.active { refresh(quietly: true) }
    }

    /// Pull to refresh: resolves when the reload is done.
    func pullToRefresh() async {
        guard !refreshing, !refreshRunning else { return }
        refreshing = true
        refresh(quietly: true)
        await refreshJob?.value
        refreshing = false
    }

    func refresh(quietly: Bool = false) {
        refreshJob?.cancel()
        refreshGeneration += 1
        let generation = refreshGeneration
        refreshRunning = true
        if !quietly || !state.games.isReady { state.games = .loading }
        refreshJob = Task { [weak self, repository] in
            let games = try? await cloudLoad { try await repository.cloudGames() }
            guard let self, generation == refreshGeneration else { return }
            refreshRunning = false
            guard let games, !Task.isCancelled else { return }
            loaded = true
            state.games = games.orKept(state.games, quietly: quietly)
            if games.isFailed && refreshing { refreshFailureQueue.send(()) }
        }
    }
}

// MARK: - A cloud gift

struct CloudGiftUiState: Equatable {
    var gift: CloudLoad<CloudGift> = .loading
    var accepting = false
}

enum CloudGiftEvent: Sendable {
    case accepted
    case acceptFailed

    var message: String {
        switch self {
        case .accepted: String(localized: "Hydra Cloud is active. Enjoy!", bundle: #bundle)
        case .acceptFailed: String(localized: "Couldn't accept the gift. Try again.", bundle: #bundle)
        }
    }
}

/// The gifts whose screen is open, so the gift prompt doesn't offer one the person is already looking at.
@MainActor
final class OpenCloudGifts {
    static let shared = OpenCloudGifts()

    private(set) var ids: Set<String> = []
    private var observers: [UUID: (Set<String>) -> Void] = [:]

    func open(_ id: String) { update { $0.insert(id) } }
    func close(_ id: String) { update { $0.remove(id) } }

    /// Calls `handler` with the open ids on every change until the returned token is removed.
    func observe(_ handler: @escaping (Set<String>) -> Void) -> UUID {
        let token = UUID()
        observers[token] = handler
        handler(ids)
        return token
    }

    func stopObserving(_ token: UUID) { observers[token] = nil }

    private func update(_ change: (inout Set<String>) -> Void) {
        var next = ids
        change(&next)
        guard next != ids else { return }
        ids = next
        for handler in observers.values { handler(next) }
    }
}

@MainActor @Observable
final class CloudGiftViewModel {
    private(set) var state = CloudGiftUiState()

    private let giftId: String
    private let repository: any CloudRepository
    private let openGifts: OpenCloudGifts
    private let eventQueue = EventQueue<CloudGiftEvent>()
    private var loaded = false

    init(giftId: String, repository: any CloudRepository, openGifts: OpenCloudGifts = .shared) {
        self.giftId = giftId
        self.repository = repository
        self.openGifts = openGifts
    }

    /// Snackbar messages, for the screen to collect while it's on screen.
    func events() -> AsyncStream<CloudGiftEvent> { eventQueue.stream() }

    /// The screen is showing: the gift prompt must not offer this gift too.
    func opened() { openGifts.open(giftId) }

    func closed() { openGifts.close(giftId) }

    /// The first load, Android's `init { load() }`: coming back from the buyer's profile doesn't
    /// load again. A load the screen left before it finished does run again.
    func start() async {
        guard !loaded else { return }
        await load()
    }

    func load() async {
        state.gift = .loading
        guard let gift = try? await cloudLoad({ try await repository.gift(giftId: giftId) }), !Task.isCancelled else { return }
        state.gift = gift
        loaded = true
    }

    func accept() {
        guard !state.accepting else { return }
        state.accepting = true
        Task { [weak self, repository, giftId] in
            let accepted = (try? await repository.acceptGift(giftId: giftId)) ?? false
            guard let self else { return }
            state.accepting = false
            eventQueue.send(accepted ? .accepted : .acceptFailed)
        }
    }
}
