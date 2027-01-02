import Foundation
import HydraModel
import HydraNetwork
import HydraShared

/// The Hydra account session: tokens from the hosted sign-in page, kept in `SessionStore` and
/// refreshed through `POST auth/refresh`, the same contract as the desktop launcher. Ending the
/// session also forgets the account's offline copies. Android's `SessionManager`.
///
/// An actor: every token read and refresh goes through it. Refreshes run one at a time; a request
/// that finds one in flight waits for it and then uses its token, so a burst of requests with an
/// expired token makes one call.
public actor SessionManager: SessionRepository, AuthTokenProvider {
    private let environment: HydraEnvironment
    private let store: any SessionStore
    private let authAPI: HydraAuthAPI
    private let onboarding: any OnboardingRepository
    private let offline: OfflineStore
    private let now: @Sendable () -> Int64

    private nonisolated let signedInState: ValueBroadcast<Bool>
    private nonisolated let restoredState: ValueBroadcast<Bool>

    /// Reads the stored session once, off the caller's thread.
    private let restoring: Task<AuthSession?, Never>
    private var restoredHere = false
    private var current: AuthSession?
    /// The refresh in flight, if any. It clears itself on the actor before it finishes.
    private var refreshing: Task<String?, Never>?

    public init(
        environment: HydraEnvironment,
        store: any SessionStore,
        authAPI: HydraAuthAPI,
        onboarding: any OnboardingRepository,
        offline: OfflineStore,
        now: @escaping @Sendable () -> Int64 = { Int64((Date().timeIntervalSince1970 * 1000).rounded()) }
    ) {
        self.environment = environment
        self.store = store
        self.authAPI = authAPI
        self.onboarding = onboarding
        self.offline = offline
        self.now = now
        let signedIn = ValueBroadcast(false)
        let restored = ValueBroadcast(false)
        signedInState = signedIn
        restoredState = restored
        // The app builds this on the main thread; the Keychain read must not run there.
        restoring = Task.detached {
            let stored = store.read()
            if stored != nil { signedIn.send(true) }
            if stored == nil { await onboarding.reset() }
            restored.send(true)
            return stored
        }
    }

    // MARK: SessionRepository

    public nonisolated var signedIn: AsyncStream<Bool> { signedInState.stream() }

    public nonisolated var currentSignedIn: Bool { signedInState.value }

    public nonisolated var restored: AsyncStream<Bool> { restoredState.stream() }

    public nonisolated func signInURL(language: String) -> URL {
        URL(string: "\(authBase)/?lng=\(Self.encodeQueryValue(language))") ?? environment.authURL
    }

    public func accountUpdateURL(page: AccountPage, language: String) async -> URL? {
        guard let token = await accessToken(), !token.isBlank else { return nil }
        let query = "lng=\(Self.encodeQueryValue(language))&token=\(Self.encodeQueryValue(token))"
        return URL(string: "\(authBase)\(page.path)?\(query)")
    }

    public nonisolated func isAccountUpdatedCallback(_ url: String) -> Bool {
        url.hasPrefix(Self.accountUpdated)
    }

    public nonisolated func isSignInHost(_ host: String) -> Bool {
        signInHosts.contains { allowed in
            host.compare(allowed, options: .caseInsensitive) == .orderedSame
                || host.lowercased().hasSuffix("." + allowed.lowercased())
        }
    }

    public nonisolated func isAuthCallback(_ url: String) -> Bool {
        AuthCallback.matches(url)
    }

    public func completeSignIn(callbackURL: String) async -> Bool {
        guard let session = AuthCallback.parse(callbackURL, nowMillis: now()) else { return false }
        await ensureRestored()
        publish(session)
        // If the Keychain refuses it, the session still lasts until the app is closed.
        try? store.write(session)
        return true
    }

    public func signOut() async {
        await ensureRestored()
        let accessToken = current?.accessToken
        end()
        if let accessToken {
            // Unstructured: the screen that asked is torn down as soon as onboarding shows.
            Task.detached { [authAPI] in
                try? await withTimeout(Self.logoutTimeout) {
                    try await authAPI.logout(authorization: Self.bearer + accessToken)
                }
            }
        }
        await onboarding.reset()
    }

    // MARK: AuthTokenProvider

    public func accessToken() async -> String? {
        await ensureRestored()
        guard let session = current else { return nil }
        if !isExpired(session) { return session.accessToken }
        // If refreshing fails for now, send the stale token: optional-auth routes then answer anonymously.
        if let fresh = await refresh(seen: session.accessToken) { return fresh }
        return current?.accessToken
    }

    public func refreshAfterRejection(_ rejected: String) async -> String? {
        await ensureRestored()
        return await refresh(seen: rejected)
    }

    // MARK: Refreshing

    private func refresh(seen: String) async -> String? {
        while let inFlight = refreshing {
            _ = await inFlight.value
        }
        guard let session = current else { return nil }
        // Another request refreshed while this one waited.
        if session.accessToken != seen, !isExpired(session) { return session.accessToken }
        let task = Task { await self.performRefresh(of: session) }
        refreshing = task
        return await task.value
    }

    private func performRefresh(of session: AuthSession) async -> String? {
        let outcome = await requestRefresh(session.refreshToken)
        refreshing = nil
        // Signed out, or into another account, while the call was in flight.
        guard current?.refreshToken == session.refreshToken else { return current?.accessToken }
        switch outcome {
        case let .refreshed(accessToken, expiresInSeconds):
            var next = session
            next.accessToken = accessToken
            next.expiresAtMillis = AuthCallback.expiresAt(nowMillis: now(), expiresInSeconds: expiresInSeconds)
            publish(next)
            try? store.write(next)
            return accessToken
        case .sessionEnded:
            end()
            await onboarding.reset()
            return nil
        case .failed:
            return nil
        }
    }

    private func requestRefresh(_ refreshToken: String) async -> RefreshOutcome {
        do {
            let body = try await authAPI.refresh(request: RefreshTokenRequestDTO(refreshToken: refreshToken))
            guard let accessToken = body?.accessToken, !accessToken.isBlank else { return .failed }
            return .refreshed(accessToken: accessToken, expiresInSeconds: body?.expiresIn ?? 0)
        } catch let error as APIError where error.isUnauthorized {
            return .sessionEnded
        } catch {
            return .failed
        }
    }

    // MARK: State

    private func ensureRestored() async {
        if restoredHere { return }
        let stored = await restoring.value
        if restoredHere { return }
        restoredHere = true
        current = stored
    }

    private func publish(_ session: AuthSession?) {
        current = session
        let signedIn = session != nil
        if signedInState.value != signedIn { signedInState.send(signedIn) }
    }

    private func end() {
        publish(nil)
        try? store.clear()
        offline.clear()
    }

    private func isExpired(_ session: AuthSession) -> Bool {
        now() >= session.expiresAtMillis
    }

    private enum RefreshOutcome {
        case refreshed(accessToken: String, expiresInSeconds: Int64)
        case sessionEnded
        case failed
    }

    // MARK: Constants

    private static let bearer = "Bearer "
    private static let accountUpdated = "hydralauncher://update-account"
    private static let logoutTimeout: Duration = .seconds(5)

    /// The auth site with no trailing slash, as Android's `HYDRA_AUTH_URL`.
    private nonisolated var authBase: String {
        let base = environment.authURL.absoluteString
        return base.hasSuffix("/") ? String(base.dropLast()) : base
    }

    /// Social sign-in goes auth page → API → provider → API → auth page, all in the same browser.
    private nonisolated var signInHosts: [String] {
        [environment.authURL.host(), environment.apiURL.host(), "steamcommunity.com"].compactMap { $0 }
    }

    /// Android's `Uri.encode`: everything but letters, digits and `_-!.~'()*` is percent-encoded.
    private static func encodeQueryValue(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: uriUnreserved) ?? value
    }

    private static let uriUnreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-!.~'()*"
    )
}

private struct TimeoutError: Error {}

/// Runs `body`, cancelling it once `duration` has passed.
private func withTimeout<T: Sendable>(_ duration: Duration, _ body: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await body() }
        group.addTask {
            try await Task.sleep(for: duration)
            throw TimeoutError()
        }
        defer { group.cancelAll() }
        guard let result = try await group.next() else { throw TimeoutError() }
        return result
    }
}
