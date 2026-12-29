import Foundation
import HydraNetwork
import Synchronization

/// The signed-in user as `GET profile/me` reports them, shared by the profile and settings.
/// The last copy is kept on the device, so it shows at once and offline. Android's `AccountRepository`.
public final class AccountRepository: Sendable {
    private static let key = "me"
    private static let languageKey = "profile-language"

    private let api: HydraAPI
    private let session: any SessionRepository
    private let offline: OfflineStore
    private let locale: @Sendable () -> Locale
    private let state = ValueBroadcast<MeDTO?>(nil)
    private let confirmedMembershipState = ValueBroadcast<Bool?>(nil)
    private let showsAdultGamesState = ValueBroadcast<Bool?>(nil)
    private let applying = AsyncLock()
    private let requests = Mutex((asked: 0, applied: 0))
    private let languageSynced = Mutex(false)

    /// Follows the session for as long as the app runs, like Android's `@Singleton`.
    /// `locale` is the device's (`DeviceLocale.current`).
    public init(
        api: HydraAPI,
        session: any SessionRepository,
        offline: OfflineStore,
        network: any NetworkMonitor,
        locale: @escaping @Sendable () -> Locale = { DeviceLocale.current }
    ) {
        self.api = api
        self.session = session
        self.offline = offline
        self.locale = locale
        Task { [self, session] in
            for await restored in session.restored where restored { break }
            await session.signedIn.collectLatest { signedIn in
                await self.applying.withLock { await self.restore(signedIn: signedIn) }
                if !signedIn { return }
                _ = try? await self.refresh()
                await network.whenBackOnline { _ = try? await self.refresh() }
            }
        }
    }

    private func restore(signedIn: Bool) async {
        state.send(nil)
        confirmedMembershipState.send(nil)
        languageSynced.withLock { $0 = false }
        let saved = signedIn ? await offline.read(.account, key: Self.key, as: MeDTO.self) : nil
        if let saved, saved.showAdultGames == nil { await offline.forgetGames() }
        state.send(saved)
        showsAdultGamesState.send(saved?.showAdultGames == true)
    }

    /// Nil when signed out, or signed in but never loaded on this device. The current value, then every change.
    public var me: AsyncStream<MeDTO?> { state.stream() }

    public var currentMe: MeDTO? { state.value }

    public var confirmedMembership: AsyncStream<Bool?> { confirmedMembershipState.stream() }

    public var showsAdultGames: AsyncStream<Bool?> { showsAdultGamesState.stream() }

    public var currentShowsAdultGames: Bool? { showsAdultGamesState.value }

    public var signedIn: AsyncStream<Bool> { session.signedIn }

    /// The account, loading it first if it hasn't been yet; nil when that fails or signed out.
    /// Throws only `CancellationError`.
    public func current() async throws -> MeDTO? {
        if let me = state.value { return me }
        return session.currentSignedIn ? try await refresh() : nil
    }

    /// The account from the API, or the saved copy when offline. Throws only `CancellationError`.
    @discardableResult
    public func refresh() async throws -> MeDTO? {
        if !session.currentSignedIn { return nil }
        let number = requests.withLock { requests in
            requests.asked += 1
            return requests.asked
        }
        let since = offline.generation(.account, key: Self.key)
        switch try await attemptResult({ try await api.me() }) {
        case let .success(answer):
            return await applying.withLock { await apply(answer, number: number, since: since) }
        case let .failure(error):
            guard OfflineStore.isOffline(error) else { return nil }
            if let me = state.value { return me }
            return await offline.read(.account, key: Self.key, as: MeDTO.self)
        }
    }

    private func apply(_ answer: MeDTO, number: Int, since: Int64) async -> MeDTO? {
        let outdated = number < requests.withLock { $0.applied }
            || since != offline.generation(.account, key: Self.key)
            || !session.currentSignedIn
        if outdated { return state.value }
        requests.withLock { $0.applied = number }
        let shows = answer.showAdultGames == true
        if shows != showsAdultGamesState.value { await offline.forgetGames() }
        let me = answer.with(showAdultGames: shows)
        state.send(me)
        showsAdultGamesState.send(shows)
        confirmedMembershipState.send(me.cloudSubscription()?.active == true)
        await offline.write(.account, key: Self.key, value: me, since: since)
        syncLanguage(me)
        return me
    }

    /// Changes the loaded account (after an edit the API accepted) and saves the new copy.
    public func update(_ transform: (MeDTO) -> MeDTO) {
        var updated: MeDTO?
        state.update { me in
            guard let current = me else { return }
            me = transform(current)
            updated = me
        }
        guard let updated else { return }
        Task { [offline] in await offline.write(.account, key: Self.key, value: updated) }
    }

    /// Tells the API the device language once per sign-in, unless the account already chose one
    /// on another device and this one never sent its own.
    private func syncLanguage(_ me: MeDTO) {
        let alreadySynced = languageSynced.withLock { synced in
            defer { synced = true }
            return synced
        }
        if alreadySynced { return }
        let language = Self.profileLanguage(locale())
        Task { [self, api, offline] in
            let lastSent = await offline.read(.account, key: Self.languageKey, as: String.self)
            let keepServerChoice = lastSent == nil && !(me.language ?? "").isBlank
            if me.language == language || lastSent == language || keepServerChoice {
                await offline.write(.account, key: Self.languageKey, value: language)
                return
            }
            let result = try? await attemptResult { try await api.updateProfile(request: UpdateProfileRequestDTO(language: language)) }
            switch result {
            case .success:
                update { $0.with(language: language) }
                await offline.write(.account, key: Self.languageKey, value: language)
            case let .failure(error) where Self.isRejection(error):
                await offline.write(.account, key: Self.languageKey, value: language)
            case .failure:
                languageSynced.withLock { $0 = false }
            case nil:
                return
            }
        }
    }

    /// The API refused the request itself (4xx other than timeout and rate limit): don't retry.
    static func isRejection(_ error: any Error) -> Bool {
        guard let status = (error as? APIError)?.status else { return false }
        return (400...499).contains(status) && status != 408 && status != 429
    }

    /// The language as the profile stores it: `pt-PT` or `pt-BR` for Portuguese, else the bare code.
    static func profileLanguage(_ locale: Locale) -> String {
        let language = locale.language.languageCode?.identifier ?? ""
        switch language {
        case "pt": return locale.region?.identifier == "PT" ? "pt-PT" : "pt-BR"
        case "": return "en"
        default: return language
        }
    }
}
