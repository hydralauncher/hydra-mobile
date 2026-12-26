import Foundation
import HydraNetwork
import Synchronization

/// Push registration with the Hydra API, and who this device's pushes are for. Android's
/// `NetworkPushRepository`.
///
/// Android registers its Firebase installation ID, which is both the device's identity and what
/// FCM delivers to. iOS has no installation ID: the OS hands the app an APNs device token. So
/// `register(token:)` takes that token (its bytes as lowercase hex), and the request
/// pairs it with a stable per-install ID kept in preferences. Preferences go away
/// when the app is deleted, as a Firebase installation does; the Keychain would outlive it.
public final class NetworkPushRepository: PushRepository {
    /// The `platform` the API keys delivery on: APNs instead of FCM.
    public static let platform = "ios"
    /// The entitlement's `aps-environment`, which says which APNs host the token belongs to.
    public enum APNsEnvironment: String, Sendable {
        case development, production
    }

    static let keyInstallationID = "hydra_push.installation_id"
    /// How long `signedInUserId` waits for the saved account before asking the API.
    static let savedAccountWait: Duration = .milliseconds(1_500)

    private let api: HydraAPI
    private let session: any SessionRepository
    private let account: AccountRepository
    private let store: any KeyValueStore
    private let environment: APNsEnvironment
    private let locale: @Sendable () -> Locale
    private let state = ValueBroadcast<Bool?>(nil)
    private let installationLock = Mutex(())
    private let observation: Task<Void, Never>

    /// Follows the session and the feature flags for as long as the app runs, like Android's `@Singleton`.
    /// `locale` is the device's (`DeviceLocale.current`).
    public init(
        api: HydraAPI,
        session: any SessionRepository,
        account: AccountRepository,
        featureFlags: FeatureFlags,
        store: any KeyValueStore,
        environment: APNsEnvironment,
        locale: @escaping @Sendable () -> Locale = { DeviceLocale.current }
    ) {
        self.api = api
        self.session = session
        self.account = account
        self.store = store
        self.environment = environment
        self.locale = locale
        observation = Task { [state] in
            await Self.combine(session: session, featureFlags: featureFlags, into: state)
        }
    }

    deinit {
        observation.cancel()
    }

    /// Nil until it's known whether this account gets pushes: before the session is read, and
    /// while the feature flags of a new account load.
    public var availability: AsyncStream<Bool?> { state.stream() }

    public var currentAvailability: Bool? { state.value }

    /// `token` is what the OS addresses this device's pushes to: on iOS the APNs device token.
    public func register(token deviceToken: String) async throws -> Bool {
        let request = RegisterPushTokenRequestDTO(
            installationId: installationID(),
            platform: Self.platform,
            language: Self.language(locale()),
            token: deviceToken,
            apnsEnvironment: environment.rawValue
        )
        return try await attempt { [api] in
            try await api.registerPushToken(request: request)
        } != nil
    }

    public func signedInUserId() async throws -> String? {
        for await restored in session.restored where restored { break }
        try Task.checkCancellation()
        if !session.currentSignedIn { return nil }
        if let me = account.currentMe { return me.id }
        let saved = try await Self.withTimeout(Self.savedAccountWait) { [account] in
            for await me in account.me {
                if let me { return me }
            }
            return nil
        }
        if let saved { return saved.id }
        return try await account.current()?.id
    }

    public func isCurrentUser(userId: String) -> Bool {
        session.currentSignedIn && account.currentMe?.id == userId
    }

    // MARK: Support

    /// This install's ID: made on first use, then the same until the app is deleted.
    func installationID() -> String {
        installationLock.withLock { _ in
            if let saved = store.string(forKey: Self.keyInstallationID), !saved.isEmpty { return saved }
            let made = UUID().uuidString.lowercased()
            store.set(made, forKey: Self.keyInstallationID)
            return made
        }
    }

    /// The bare language code, as Android sends `Locale.getDefault().toLanguageTag()` up to the first `-`.
    static func language(_ locale: Locale) -> String {
        let code = locale.language.languageCode?.identifier ?? ""
        return code.isEmpty ? "en" : code
    }

    /// Android's `availability`: `combine(restored, signedIn, flags.known, flags.enabled)`, which
    /// emits once every input has a value.
    static func availability(restored: Bool?, signedIn: Bool?, known: Bool?, enabled: Set<String>?) -> Bool? {
        guard let restored, let signedIn, let known, let enabled else { return nil }
        if !restored { return nil }
        if !signedIn { return false }
        if !known { return nil }
        return enabled.contains(FeatureFlags.pushNotifications)
    }

    private final class Inputs: Sendable {
        struct Values {
            var restored: Bool?
            var signedIn: Bool?
            var known: Bool?
            var enabled: Set<String>?
        }

        private let values = Mutex(Values())

        /// Applies `change` and publishes the result under the same lock, so updates from the
        /// four streams reach `state` in the order they happened.
        func update(_ change: (inout Values) -> Void, publishTo state: ValueBroadcast<Bool?>) {
            values.withLock { values in
                change(&values)
                state.send(NetworkPushRepository.availability(
                    restored: values.restored,
                    signedIn: values.signedIn,
                    known: values.known,
                    enabled: values.enabled
                ))
            }
        }
    }

    private static func combine(session: any SessionRepository, featureFlags: FeatureFlags, into state: ValueBroadcast<Bool?>) async {
        let inputs = Inputs()
        await withDiscardingTaskGroup { group in
            group.addTask {
                for await restored in session.restored { inputs.update({ $0.restored = restored }, publishTo: state) }
            }
            group.addTask {
                for await signedIn in session.signedIn { inputs.update({ $0.signedIn = signedIn }, publishTo: state) }
            }
            group.addTask {
                for await known in featureFlags.known { inputs.update({ $0.known = known }, publishTo: state) }
            }
            group.addTask {
                for await enabled in featureFlags.enabled { inputs.update({ $0.enabled = enabled }, publishTo: state) }
            }
        }
    }

    /// Kotlin's `withTimeoutOrNull`: `body`'s result, or nil once `timeout` passes first.
    private static func withTimeout<T: Sendable>(
        _ timeout: Duration,
        _ body: @escaping @Sendable () async -> T?
    ) async throws -> T? {
        let result = await withTaskGroup(of: T?.self) { group in
            group.addTask { await body() }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        try Task.checkCancellation()
        return result
    }
}

