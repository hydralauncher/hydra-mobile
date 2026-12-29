import Foundation
import Synchronization
import UIKit

/// Downloads bytes for the loader.
public protocol RemoteImageFetching: Sendable {
    func data(from url: URL) async throws -> (Data, URLResponse)
}

/// Plain `URLSession` fetching. Its own HTTP cache is off: `RemoteImageLoader` keeps the bytes in
/// its disk cache itself, so they're served offline whatever the server's cache headers say.
public struct URLSessionImageFetcher: RemoteImageFetching {
    private let session: URLSession

    public init(session: URLSession = URLSessionImageFetcher.defaultSession) {
        self.session = session
    }

    public static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpMaximumConnectionsPerHost = 6
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    public func data(from url: URL) async throws -> (Data, URLResponse) {
        try await session.data(from: url)
    }
}

public enum RemoteImageError: Error, Equatable, Sendable {
    /// The server answered with a non-2xx status.
    case status(Int)
    /// The bytes aren't an image UIKit can decode.
    case undecodable
}

/// How a failed load waits before its one retry: Android waits 2 s, then up to 30 s more for a
/// connection.
public struct RemoteImageRetry: Sendable {
    public let wait: @Sendable () async -> Void

    public init(wait: @escaping @Sendable () async -> Void) {
        self.wait = wait
    }

    public static let standard = RemoteImageRetry {
        try? await Task.sleep(for: .seconds(2))
        await NetworkPath.shared.waitUntilOnline(timeout: .seconds(30), poll: .seconds(2))
    }
}

/// Hydra's image pipeline (Coil's role on Android): memory cache → disk cache → network, with
/// concurrent requests for one image sharing a single download and decode.
///
/// Every picture first decodes as a still (an animation's first frame). A view that plays
/// animations then asks `animation(for:longSide:)` for the frames, at its own size, when
/// `isAnimated` says the bytes hold more than one.
public final class RemoteImageLoader: Sendable {
    public static let shared = RemoteImageLoader()

    public let memory: RemoteImageMemoryCache
    public let disk: any RemoteImageDiskCache
    private let fetcher: any RemoteImageFetching
    private let images = RequestCoalescer<String, UIImage>()
    private let downloads = RequestCoalescer<String, Bool>()
    private let animations = RequestCoalescer<String, RemoteAnimatedImage?>()
    /// Disk keys whose bytes turned out to be an animation when their still decoded.
    private let animatedKeys = Mutex<Set<String>>([])
    private let timesCleared = Mutex(0)

    public init(
        memory: RemoteImageMemoryCache = RemoteImageMemoryCache(),
        disk: any RemoteImageDiskCache = URLCacheImageStore.shared,
        fetcher: any RemoteImageFetching = URLSessionImageFetcher()
    ) {
        self.memory = memory
        self.disk = disk
        self.fetcher = fetcher
    }

    public func clearCaches() {
        timesCleared.withLock { count in
            count += 1
            memory.removeAll()
            disk.removeAll()
        }
    }

    private func store(unlessClearedSince count: Int, _ write: () -> Void) {
        timesCleared.withLock { if $0 == count { write() } }
    }

    /// The decoded image if it's in memory: lets a view show it on its first frame.
    public func cachedImage(for request: RemoteImageRequest) -> UIImage? {
        memory.image(forKey: request.memoryKey)
    }

    /// The image from memory, disk or the network, in that order. An animation comes back as its
    /// first frame.
    public func image(for request: RemoteImageRequest) async throws -> UIImage {
        let key = request.memoryKey
        if let image = memory.image(forKey: key) { return image }
        return try await images.value(for: key) { [self] in
            let cleared = timesCleared.withLock { $0 }
            if let image = memory.image(forKey: key) { return image }
            if let data = disk.data(for: request), let image = await decodeStill(data, for: request) {
                store(unlessClearedSince: cleared) { memory.insert(image, forKey: key) }
                return image
            }
            let (data, response) = try await fetch(request.url)
            guard let image = await decodeStill(data, for: request) else { throw RemoteImageError.undecodable }
            store(unlessClearedSince: cleared) {
                disk.store(data, response: response, for: request)
                memory.insert(image, forKey: key)
            }
            return image
        }
    }

    /// Tries `requests` in order and returns the first that loads (Android's `fallbackUrls`). A
    /// temporary failure (offline, timeout, 408, 429, 5xx) is retried once per URL after `retry`
    /// waits. Nil when all fail or the task is cancelled.
    public func firstImage(from requests: [RemoteImageRequest], retry: RemoteImageRetry = .standard) async -> UIImage? {
        await firstLoaded(from: requests, retry: retry)?.image
    }

    /// `firstImage`, with the request that loaded.
    func firstLoaded(from requests: [RemoteImageRequest], retry: RemoteImageRetry = .standard) async -> (request: RemoteImageRequest, image: UIImage)? {
        for request in requests {
            var retried = false
            while !Task.isCancelled {
                do {
                    return (request, try await image(for: request))
                } catch {
                    if error is CancellationError || Task.isCancelled { return nil }
                    guard !retried, Self.isTemporary(error) else { break }
                    retried = true
                    await retry.wait()
                }
            }
            if Task.isCancelled { return nil }
        }
        return nil
    }

    /// Whether `request`'s bytes, once its still has loaded, turned out to be an animation Android
    /// plays: a GIF, WebP or HEIF sequence with more than one frame. Never for a still request.
    public func isAnimated(_ request: RemoteImageRequest) -> Bool {
        !request.still && animatedKeys.withLock { $0.contains(request.key) }
    }

    /// The animation in memory for `request`, whatever size it was decoded at: lets a view play it
    /// on its first frame.
    public func cachedAnimation(for request: RemoteImageRequest) -> RemoteAnimatedImage? {
        request.still ? nil : memory.animation(forKey: request.memoryKey)
    }

    /// `request`'s animation, with frames decoded for `longSide` pixels on their longest side (fewer
    /// when the picture is smaller, or when all its frames wouldn't fit `memory.animationBudget`).
    /// From memory when what's there is sharp enough, else decoded from the bytes on disk, or the
    /// network when they've gone. Nil for a still request or a picture with one frame.
    public func animation(for request: RemoteImageRequest, longSide: Int) async throws -> RemoteAnimatedImage? {
        guard !request.still else { return nil }
        let key = request.memoryKey
        if let cached = memory.animation(forKey: key), cached.covers(longSide) { return cached }
        return try await animations.value(for: "\(key)@\(longSide)") { [self] in
            let cleared = timesCleared.withLock { $0 }
            if let cached = memory.animation(forKey: key), cached.covers(longSide) { return cached }
            let data: Data
            if let onDisk = disk.data(for: request) {
                data = onDisk
            } else {
                let (fetched, response) = try await fetch(request.url)
                store(unlessClearedSince: cleared) { disk.store(fetched, response: response, for: request) }
                data = fetched
            }
            guard let animation = await Self.decodeAnimation(data, longSide: longSide, budget: memory.animationBudget) else {
                try Task.checkCancellation()
                return nil
            }
            store(unlessClearedSince: cleared) { memory.insert(animation, forKey: key) }
            return animation
        }
    }

    /// Whether the bytes for `request` are on disk.
    public func isOnDisk(_ request: RemoteImageRequest) -> Bool {
        disk.contains(request)
    }

    /// Downloads `request` into the disk cache without decoding it or keeping it in memory: the
    /// prefetcher's "only the download matters".
    public func download(_ request: RemoteImageRequest) async throws {
        if disk.contains(request) { return }
        _ = try await downloads.value(for: request.key) { [self] in
            let cleared = timesCleared.withLock { $0 }
            if disk.contains(request) { return true }
            let (data, response) = try await fetch(request.url)
            store(unlessClearedSince: cleared) { disk.store(data, response: response, for: request) }
            return true
        }
    }

    private func fetch(_ url: URL) async throws -> (Data, URLResponse) {
        let (data, response) = try await fetcher.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RemoteImageError.status(http.statusCode)
        }
        return (data, response)
    }

    /// Decodes off the main thread, ready to draw.
    static func decode(_ data: Data) async -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        return await image.byPreparingForDisplay() ?? image
    }

    /// `decode`, noting whether the bytes hold an animation.
    private func decodeStill(_ data: Data, for request: RemoteImageRequest) async -> UIImage? {
        guard let image = await Self.decode(data) else { return nil }
        if AnimatedImageDecoding.frameCount(data) > 1 { _ = animatedKeys.withLock { $0.insert(request.key) } }
        return image
    }

    /// Decodes every frame on the concurrent pool: a long animation takes a while.
    @concurrent
    static func decodeAnimation(_ data: Data, longSide: Int, budget: Int) async -> RemoteAnimatedImage? {
        AnimatedImageDecoding.decode(data, longSide: longSide, budget: budget)
    }

    /// Android's `isTemporaryNetworkError`: I/O failures, request timeout, too many requests, and
    /// server errors are worth one retry; bad URLs, 4xx and undecodable bytes aren't.
    public static func isTemporary(_ error: any Error) -> Bool {
        switch error {
        case let RemoteImageError.status(code):
            return code == 408 || code == 429 || code >= 500
        case RemoteImageError.undecodable:
            return false
        case let error as URLError:
            switch error.code {
            case .cancelled, .badURL, .unsupportedURL, .fileDoesNotExist, .noPermissionsToReadFile,
                 .cannotDecodeContentData, .cannotDecodeRawData, .userAuthenticationRequired:
                return false
            default:
                return true
            }
        default:
            return false
        }
    }
}
