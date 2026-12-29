import Foundation
import HydraNetwork
import Synchronization

/// The last copy of what the API sent, kept on disk so screens have something to show offline.
/// Copies are the wire models, so they go through the same mappers as fresh responses.
/// Android's `OfflineStore`.
///
/// `Shelf.account` holds your own data (profile, library, friends) in Application Support, the
/// role of Android's `filesDir`, kept out of backups like Android's backup rules do. `Shelf.browse`
/// holds pages you've visited in Caches (`cacheDir`), trimmed to `maxBrowseBytes`. Both go on
/// sign-out.
public final class OfflineStore: Sendable {
    public enum Shelf: Sendable {
        case account, browse
    }

    /// A value that may be nil, boxed so a saved nil reads back as a copy, not as no copy at all.
    private struct Saved<T: Codable & Sendable>: Codable, Sendable {
        let value: T?
    }

    private struct State {
        /// Bumped by `clear()`, so a response that arrives after sign-out isn't saved.
        var generation: Int64 = 0
        var gamesGeneration: Int64 = 0
        var trimmed = false
    }

    private let accountDirectory: URL
    private let browseDirectory: URL
    private let maxBrowseBytes: Int64
    /// Guards writes against `clear()`.
    private let state = Mutex(State())

    public static let maxBrowseBytesDefault: Int64 = 30 * 1024 * 1024

    public init(accountDirectory: URL, browseDirectory: URL, maxBrowseBytes: Int64 = OfflineStore.maxBrowseBytesDefault) {
        self.accountDirectory = accountDirectory
        self.browseDirectory = browseDirectory
        self.maxBrowseBytes = maxBrowseBytes
    }

    /// The app's store: `Application Support/offline` and `Caches/offline`.
    public static func live(fileManager: FileManager = .default) -> OfflineStore {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return OfflineStore(
            accountDirectory: support.appending(path: directoryName, directoryHint: .isDirectory),
            browseDirectory: caches.appending(path: directoryName, directoryHint: .isDirectory)
        )
    }

    private static let directoryName = "offline"

    static let libraryGamesKey = "library/games"
    static let libraryCollectionsKey = "library/collections"
    static let libraryHiddenAdultGamesKey = "library/hidden-adult-games"
    static let friendsKey = "friends"

    private static let accountKeysWithGames: Set = [libraryGamesKey, libraryCollectionsKey, libraryHiddenAdultGamesKey, friendsKey]

    /// The saved copy, or nil if there's none or it no longer decodes.
    @concurrent
    public func read<T: Decodable>(_ shelf: Shelf, key: String, as type: T.Type = T.self) async -> T? {
        let file = file(shelf, key)
        guard let data = try? Data(contentsOf: file) else { return nil }
        do {
            let value = try HydraJSON.decoder().decode(T.self, from: data)
            // Reads count as use, so trimming drops what you haven't opened in longest.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
            return value
        } catch {
            // Saved by an older app whose models no longer decode.
            try? FileManager.default.removeItem(at: file)
            return nil
        }
    }

    public func write<T: Encodable & Sendable>(_ shelf: Shelf, key: String, value: T) async {
        let since = generation(shelf, key: key)
        await write(shelf, key: key, value: value, since: since)
    }

    /// Runs `request` and saves the result. When the network fails, returns the saved copy
    /// instead and calls `onFallback`; with no copy, the failure is rethrown. HTTP errors are
    /// always rethrown: a 404 means gone, not offline.
    public func fetch<T: Codable & Sendable>(
        _ shelf: Shelf,
        key: String,
        as type: T.Type = T.self,
        onFallback: @Sendable () -> Void = {},
        request: @Sendable () async throws -> T
    ) async throws -> T {
        let since = generation(shelf, key: key)
        let fresh: T
        do {
            fresh = try await request()
        } catch let error where Self.isOffline(error) {
            guard let saved = await read(shelf, key: key, as: T.self) else { throw error }
            onFallback()
            return saved
        }
        await write(shelf, key: key, value: fresh, since: since)
        return fresh
    }

    /// `fetch` for an answer that may be nil (Retrofit's `Dto?`: an empty or `null` body). A nil is
    /// saved too, so going offline later still knows the API had nothing, instead of finding no copy.
    public func fetchOptional<T: Codable & Sendable>(
        _ shelf: Shelf,
        key: String,
        as type: T.Type = T.self,
        onFallback: @Sendable () -> Void = {},
        request: @Sendable () async throws -> T?
    ) async throws -> T? {
        try await fetch(shelf, key: key, as: Saved<T>.self, onFallback: onFallback) {
            Saved(value: try await request())
        }.value
    }

    /// Forgets everything. Blocks on disk briefly.
    public func clear() {
        state.withLock { state in
            state.generation += 1
            state.gamesGeneration += 1
            try? FileManager.default.removeItem(at: accountDirectory)
            try? FileManager.default.removeItem(at: browseDirectory)
        }
    }

    @concurrent
    func forgetGames() async {
        state.withLock { state in
            state.gamesGeneration += 1
            for key in Self.accountKeysWithGames { try? FileManager.default.removeItem(at: file(.account, key)) }
            try? FileManager.default.removeItem(at: browseDirectory)
        }
    }

    func generation(_ shelf: Shelf, key: String) -> Int64 {
        state.withLock { Self.generation(of: $0, shelf, key) }
    }

    private static func generation(of state: State, _ shelf: Shelf, _ key: String) -> Int64 {
        shelf == .browse || accountKeysWithGames.contains(key) ? state.gamesGeneration : state.generation
    }

    /// The failures Android's `IOException` covers: no connection and other transport errors.
    /// Server answers (`APIError.http`), bad bodies and cancellation are not.
    static func isOffline(_ error: any Error) -> Bool {
        switch error {
        case let error as APIError:
            switch error {
            case .offline, .transport: true
            case .http, .decoding, .invalidRequest: false
            }
        case let error as URLError:
            error.code != .cancelled
        default:
            false
        }
    }

    @concurrent
    func write<T: Encodable & Sendable>(_ shelf: Shelf, key: String, value: T, since: Int64) async {
        guard let data = try? HydraJSON.encoder().encode(value) else { return }
        let directory = directory(shelf)
        let file = file(shelf, key)
        let trim = state.withLock { state -> Bool in
            guard Self.generation(of: state, shelf, key) == since else { return false }
            do {
                try Self.makeDirectory(directory)
                // Written aside and moved into place, so a reader never sees half a file.
                try data.write(to: file, options: .atomic)
            } catch {
                // A full disk only costs the offline copy.
            }
            guard shelf == .browse, !state.trimmed else { return false }
            state.trimmed = true
            return true
        }
        if trim { self.trim() }
    }

    /// Drops the least recently used browse copies until they fit.
    private func trim() {
        state.withLock { _ in
            let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
            guard let urls = try? FileManager.default.contentsOfDirectory(
                at: browseDirectory,
                includingPropertiesForKeys: keys
            ) else { return }
            let files = urls.compactMap { url -> (url: URL, size: Int64, modified: Date)? in
                guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { return nil }
                return (url, Int64(values.fileSize ?? 0), values.contentModificationDate ?? .distantPast)
            }
            var total = files.reduce(0) { $0 + $1.size }
            for file in files.sorted(by: { $0.modified < $1.modified }) {
                if total <= maxBrowseBytes { break }
                total -= file.size
                try? FileManager.default.removeItem(at: file.url)
            }
        }
    }

    private static func makeDirectory(_ directory: URL) throws {
        guard !FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Offline copies of the account stay on this device, as Android's backup rules keep them.
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        var url = directory
        try? url.setResourceValues(excluded)
    }

    private func directory(_ shelf: Shelf) -> URL {
        switch shelf {
        case .account: accountDirectory
        case .browse: browseDirectory
        }
    }

    private func file(_ shelf: Shelf, _ key: String) -> URL {
        directory(shelf).appending(path: Self.fileName(key), directoryHint: .notDirectory)
    }

    /// The key as one safe file name: Java's `URLEncoder` (letters, digits and `.-_` kept, space as
    /// `+`, the rest as UTF-8 `%XX`), with `*` encoded too.
    static func fileName(_ key: String) -> String {
        var name = ""
        for byte in key.utf8 {
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
                 UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "."), UInt8(ascii: "-"), UInt8(ascii: "_"):
                name.append(Character(Unicode.Scalar(byte)))
            case UInt8(ascii: " "):
                name.append("+")
            default:
                name += String(format: "%%%02X", byte)
            }
        }
        return name + ".json"
    }
}
