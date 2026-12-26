import Foundation
import Synchronization

/// Small values that outlive the process: Android's SharedPreferences / DataStore. `UserDefaults`
/// in the app (`UserDefaultsKeyValueStore`), memory in previews and fake runs (`InMemoryKeyValueStore`).
/// Keys are namespaced by the Android preferences file they came from: `hydra_display.library_sort`.
public protocol KeyValueStore: Sendable {
    func string(forKey key: String) -> String?
    func bool(forKey key: String) -> Bool?
    func int64(forKey key: String) -> Int64?
    func strings(forKey key: String) -> [String]?

    func set(_ value: String?, forKey key: String)
    func set(_ value: Bool, forKey key: String)
    func set(_ value: Int64, forKey key: String)
    func set(_ value: [String], forKey key: String)
    func removeValue(forKey key: String)
}

/// The app's preferences, in the `gg.hydralauncher.mobile` defaults domain.
/// `UserDefaults` is documented as thread-safe but isn't marked `Sendable` in every SDK.
public final class UserDefaultsKeyValueStore: KeyValueStore, @unchecked Sendable {
    public static let suiteName = "gg.hydralauncher.mobile"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = UserDefaultsKeyValueStore.appDefaults()) {
        self.defaults = defaults
    }

    /// `UserDefaults(suiteName: "gg.hydralauncher.mobile")`. That is also the app's bundle ID, which
    /// Foundation refuses as a suite name ("does not make sense and will not work"), so in the app
    /// it's `.standard`: the same domain, the same plist.
    public static func appDefaults() -> UserDefaults {
        if Bundle.main.bundleIdentifier == suiteName { return .standard }
        return UserDefaults(suiteName: suiteName) ?? .standard
    }

    public func string(forKey key: String) -> String? {
        defaults.string(forKey: key)
    }

    public func bool(forKey key: String) -> Bool? {
        defaults.object(forKey: key) as? Bool
    }

    public func int64(forKey key: String) -> Int64? {
        (defaults.object(forKey: key) as? NSNumber)?.int64Value
    }

    public func strings(forKey key: String) -> [String]? {
        defaults.stringArray(forKey: key)
    }

    public func set(_ value: String?, forKey key: String) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
    }

    public func set(_ value: Bool, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func set(_ value: Int64, forKey key: String) {
        defaults.set(NSNumber(value: value), forKey: key)
    }

    public func set(_ value: [String], forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func removeValue(forKey key: String) {
        defaults.removeObject(forKey: key)
    }
}

/// Preferences that last as long as the object: for previews and fake runs.
public final class InMemoryKeyValueStore: KeyValueStore {
    private enum Value: Sendable {
        case string(String), bool(Bool), int64(Int64), strings([String])
    }

    private let values = Mutex<[String: Value]>([:])

    public init() {}

    public func string(forKey key: String) -> String? {
        if case let .string(value) = values.withLock({ $0[key] }) { value } else { nil }
    }

    public func bool(forKey key: String) -> Bool? {
        if case let .bool(value) = values.withLock({ $0[key] }) { value } else { nil }
    }

    public func int64(forKey key: String) -> Int64? {
        if case let .int64(value) = values.withLock({ $0[key] }) { value } else { nil }
    }

    public func strings(forKey key: String) -> [String]? {
        if case let .strings(value) = values.withLock({ $0[key] }) { value } else { nil }
    }

    public func set(_ value: String?, forKey key: String) {
        values.withLock { $0[key] = value.map(Value.string) }
    }

    public func set(_ value: Bool, forKey key: String) {
        values.withLock { $0[key] = .bool(value) }
    }

    public func set(_ value: Int64, forKey key: String) {
        values.withLock { $0[key] = .int64(value) }
    }

    public func set(_ value: [String], forKey key: String) {
        values.withLock { $0[key] = .strings(value) }
    }

    public func removeValue(forKey key: String) {
        values.withLock { _ = $0.removeValue(forKey: key) }
    }
}
