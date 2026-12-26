import Foundation
import HydraModel

/// Where the session outlives the process. Android's `SessionStore`. Blocking; the session
/// manager calls it off the main thread.
public protocol SessionStore: Sendable {
    /// The stored session, or nil when there's none or it can't be read right now.
    func read() -> AuthSession?
    func write(_ session: AuthSession) throws
    func clear() throws
}

/// One secret blob that outlives the process: the Keychain (`KeychainItem`). It plays the part of
/// Android's prefs plus `SessionCipher`: the Keychain encrypts at rest, so no cipher of our own sits
/// on top.
public protocol SecureItemStorage: Sendable {
    /// The stored bytes, or nil when there are none. Throws when they exist but can't be read
    /// right now (e.g. before the first unlock after a restart).
    func load() throws -> Data?
    func save(_ data: Data) throws
    func delete() throws
}

/// The session as one JSON blob in secure storage. Android's `EncryptedSessionStore`.
public final class SecureSessionStore: SessionStore {
    /// Set once this install has looked at the stored session.
    static let installMarkerKey = "hydra_auth.installed"

    private let storage: any SecureItemStorage
    private let preferences: any KeyValueStore

    public init(storage: any SecureItemStorage, preferences: any KeyValueStore) {
        self.storage = storage
        self.preferences = preferences
    }

    public func read() -> AuthSession? {
        switch openSession(loading: storage) {
        case let .readable(session):
            // Keychain items outlive the app, but on Android the session goes with it: a reinstall
            // starts signed out. Preferences don't survive a reinstall, so a missing marker means
            // this blob belongs to an earlier install.
            guard markInstalled() else {
                try? storage.delete()
                return nil
            }
            return session
        case .unreadable:
            _ = markInstalled()
            try? clear()
            return nil
        case .unavailable:
            // A Keychain hiccup: signed out for now, but the blob may open next launch.
            return nil
        case .missing:
            _ = markInstalled()
            return nil
        }
    }

    public func write(_ session: AuthSession) throws {
        _ = markInstalled()
        try storage.save(sealSession(session))
    }

    public func clear() throws {
        try storage.delete()
    }

    /// True when this install had already been marked.
    private func markInstalled() -> Bool {
        if preferences.bool(forKey: Self.installMarkerKey) == true { return true }
        preferences.set(true, forKey: Self.installMarkerKey)
        return false
    }
}

enum OpenedSession: Equatable {
    case readable(AuthSession)
    /// Can never be read (garbage, an old format): drop it.
    case unreadable
    /// Couldn't be read this time; keep it.
    case unavailable
    /// Nothing stored.
    case missing
}

private struct StoredSession: Codable {
    let accessToken: String
    let refreshToken: String
    let expiresAtMillis: Int64
}

func sealSession(_ session: AuthSession) throws -> Data {
    try JSONEncoder().encode(
        StoredSession(accessToken: session.accessToken, refreshToken: session.refreshToken, expiresAtMillis: session.expiresAtMillis)
    )
}

func openSession(_ blob: Data) -> OpenedSession {
    guard let stored = try? JSONDecoder().decode(StoredSession.self, from: blob) else { return .unreadable }
    return .readable(AuthSession(accessToken: stored.accessToken, refreshToken: stored.refreshToken, expiresAtMillis: stored.expiresAtMillis))
}

func openSession(loading storage: any SecureItemStorage) -> OpenedSession {
    let blob: Data?
    do {
        blob = try storage.load()
    } catch {
        return .unavailable
    }
    guard let blob else { return .missing }
    return openSession(blob)
}
