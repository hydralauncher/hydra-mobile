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
            await session.signedIn.collectLatest { signedIn in
                self.state.send(nil)
                self.confirmedMembershipState.send(nil)
                self.languageSynced.withLock { $0 = false }
                if !signedIn { return }
                if let saved = await self.offline.read(.account, key: Self.key, as: MeDTO.self) {
                    self.state.send(saved)
                }
                _ = try? await self.refresh()
                await network.whenBackOnline { _ = try? await self.refresh() }
            }
        }
    }

    /// Nil when signed out, or signed in but never loaded on this device. The current value, then every change.
    public var me: AsyncStream<MeDTO?> { state.stream() }

    public var currentMe: MeDTO? { state.value }

    public var confirmedMembership: AsyncStream<Bool?> { confirmedMembershipState.stream() }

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
        let fresh = Mutex(true)
        let me = try await attempt { [api, offline] in
            try await offline.fetch(.account, key: Self.key, as: MeDTO.self, onFallback: { fresh.withLock { $0 = false } }) {
                try await api.me()
            }
        }
        guard let me else { return nil }
        state.send(me)
        if fresh.withLock({ $0 }) { confirmedMembershipState.send(me.cloudSubscription()?.active == true) }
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
