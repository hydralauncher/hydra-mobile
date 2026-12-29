import Foundation
import Synchronization

/// Android's `ImagePrefetcher`: downloads artwork into the disk cache while on an unmetered
/// connection, so it shows offline even for games you haven't scrolled to yet. A big library may
/// not fit: pass covers first, and prefetching stops at `prefetchShare` of the disk cache.
///
/// The app feeds it URL lists built with `order(_:)` (your avatar and banner, then every cover,
/// then heroes and logos) whenever the library or profile changes:
///
/// ```swift
/// Task { await RemoteImagePrefetcher.shared.run(urlUpdates) }
/// ```
public final class RemoteImagePrefetcher: Sendable {
    public static let shared = RemoteImagePrefetcher()

    /// How much of the disk cache prefetching may fill, leaving room for what you browse.
    public static let prefetchShare = 0.7

    private let loader: RemoteImageLoader
    private let settle: Duration
    private let clock: any Clock<Duration>
    private let isUnmetered: @Sendable () -> Bool
    /// URLs already on disk, so later library changes only fetch what's new.
    private let fetched = Mutex<Set<String>>([])

    /// - Parameters:
    ///   - settle: how long an update must stand before it's fetched. The library arrives in a
    ///     burst of updates on launch; this waits for it to settle (Android's debounce).
    ///   - clock: what `settle` is measured on.
    ///   - isUnmetered: whether downloading is allowed now.
    public init(
        loader: RemoteImageLoader = .shared,
        settle: Duration = .seconds(3),
        clock: any Clock<Duration> = ContinuousClock(),
        isUnmetered: @escaping @Sendable () -> Bool = { NetworkPath.shared.isUnmetered }
    ) {
        self.loader = loader
        self.settle = settle
        self.clock = clock
        self.isUnmetered = isUnmetered
    }

    /// Prefetches each URL list from `updates`, as Kotlin's `debounce(SETTLE_MILLIS)` followed by
    /// `collectLatest(::prefetch)`, in two stages:
    /// - settling: a list waits `settle`, and a newer list restarts the wait;
    /// - downloading: a list that has settled replaces the download in progress, which keeps going
    ///   until then. A list arriving mid-download doesn't stop it.
    ///
    /// Returns when `updates` ends, once the last download is done (a list still settling then
    /// goes at once, as `debounce` emits its last value when its flow completes), or when the
    /// calling task is cancelled.
    public func run(_ updates: AsyncStream<[String]>) async {
        let stages = PrefetchStages(
            wait: { [settle, clock] in try await clock.sleep(for: settle) },
            download: { [self] urls in await prefetch(urls) }
        )
        await withTaskCancellationHandler {
            for await urls in updates {
                stages.receive(urls)
            }
            await stages.finish()
        } onCancel: {
            stages.cancel()
        }
    }

    /// Downloads `urls` in order into the disk cache, stopping when the connection turns metered,
    /// the cache passes `prefetchShare`, or the task is cancelled.
    public func prefetch(_ urls: [String]) async {
        guard !urls.isEmpty, isUnmetered() else { return }
        let disk = loader.disk
        for url in urls {
            if Task.isCancelled || !isUnmetered() { return }
            if fetched.withLock({ $0.contains(url) }) { continue }
            if Double(disk.currentUsage) > Double(disk.capacity) * Self.prefetchShare { return }
            guard let request = RemoteImageRequest(url) else { continue }
            var done = loader.isOnDisk(request)
            if !done {
                done = (try? await loader.download(request)) != nil
            }
            if done { _ = fetched.withLock { $0.insert(url) } }
        }
    }

    public func forgetImages() {
        fetched.withLock { $0.removeAll() }
        loader.memory.removeAll()
        loader.disk.removeAll()
    }

    /// Flattens URL groups in priority order, dropping missing, blank and repeated URLs.
    public static func order(_ groups: [[String?]]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for url in groups.joined() {
            guard let url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, seen.insert(url).inserted else { continue }
            ordered.append(url)
        }
        return ordered
    }
}

/// `RemoteImagePrefetcher.run`'s two tasks. Every list gets a settle task, replacing the one before
/// (`debounce`); a list whose wait ends without a newer one behind it gets a download task,
/// replacing the one before (`collectLatest`).
private final class PrefetchStages: Sendable {
    private struct State {
        /// Counts lists, so a wait that ends just as a newer list arrives is dropped.
        var generation = 0
        /// The list settling now.
        var pending: [String]?
        var settling: Task<Void, Never>?
        var downloading: Task<Void, Never>?
        var cancelled = false
    }

    private let state = Mutex(State())
    private let wait: @Sendable () async throws -> Void
    private let download: @Sendable ([String]) async -> Void

    init(wait: @escaping @Sendable () async throws -> Void, download: @escaping @Sendable ([String]) async -> Void) {
        self.wait = wait
        self.download = download
    }

    /// A new list restarts the wait. The download in progress carries on.
    func receive(_ urls: [String]) {
        state.withLock { state in
            guard !state.cancelled else { return }
            state.generation += 1
            let generation = state.generation
            state.pending = urls
            state.settling?.cancel()
            state.settling = Task { [self] in
                do { try await wait() } catch { return }
                settled(generation)
            }
        }
    }

    /// `updates` ended: a list still settling goes now. Returns once the last download is done.
    func finish() async {
        let last = state.withLock { state -> Task<Void, Never>? in
            if !state.cancelled, let urls = state.pending {
                state.generation += 1
                state.settling?.cancel()
                state.settling = nil
                state.pending = nil
                Self.startDownload(urls, in: &state, download: download)
            }
            return state.downloading
        }
        await last?.value
    }

    func cancel() {
        state.withLock { state in
            state.cancelled = true
            state.settling?.cancel()
            state.downloading?.cancel()
        }
    }

    /// The wait for list `generation` is over: unless a newer list arrived meanwhile, it replaces
    /// the download.
    private func settled(_ generation: Int) {
        state.withLock { state in
            guard !state.cancelled, state.generation == generation, let urls = state.pending else { return }
            state.settling = nil
            state.pending = nil
            Self.startDownload(urls, in: &state, download: download)
        }
    }

    private static func startDownload(_ urls: [String], in state: inout State, download: @escaping @Sendable ([String]) async -> Void) {
        let replaced = state.downloading
        replaced?.cancel()
        state.downloading = Task {
            // One download at a time: the replaced one winds down first (`collectLatest` joins it).
            await replaced?.value
            guard !Task.isCancelled else { return }
            await download(urls)
        }
    }
}
