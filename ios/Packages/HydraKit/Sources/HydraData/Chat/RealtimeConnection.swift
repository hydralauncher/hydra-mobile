import Foundation
import HydraNetwork
import Synchronization

/// What a realtime socket reports, in order: OkHttp's `WebSocketListener` callbacks.
enum RealtimeSocketEvent: Sendable, Equatable {
    /// The handshake succeeded (`onOpen`).
    case opened
    /// A text frame (`onMessage(text)`); binary frames are ignored, as on Android.
    case message(String)
    /// Both sides closed the socket (`onClosed`).
    case closed(code: Int)
    /// The socket broke, or the handshake was refused (`onFailure`). `status` and `retryAfter`
    /// come from the handshake's HTTP response, when there was one.
    case failed(status: Int?, retryAfter: String?)
}

/// One socket. `events` ends after `.closed` or `.failed`.
protocol RealtimeSocket: Sendable {
    var events: AsyncStream<RealtimeSocketEvent> { get }
    /// OkHttp's `close(code, null)`.
    func close(code: Int)
}

/// Opens sockets: `URLSessionRealtimeTransport` in the app.
protocol RealtimeTransport: Sendable {
    func connect(_ request: URLRequest) -> any RealtimeSocket
}

/// Kotlin's `Random` as `RealtimeConnection` uses it.
protocol RealtimeRandom: Sendable {
    /// Kotlin's `nextLong(until)`: from 0 up to, not including, `until`.
    func nextLong(_ until: Int64) -> Int64
    /// Kotlin's `nextDouble()`: from 0 up to, not including, 1.
    func nextDouble() -> Double
}

/// `Random.Default`.
struct SystemRealtimeRandom: RealtimeRandom {
    func nextLong(_ until: Int64) -> Int64 { Int64.random(in: 0..<until) }
    func nextDouble() -> Double { Double.random(in: 0..<1) }
}

/// The realtime socket, open while `run()` is: a short-lived token from `POST /auth/realtime`, then a
/// WebSocket to the URL it names, signed with that token. Reconnects with jittered backoff like
/// desktop. Events are de-duplicated by id; ones sent while the socket was closed are never replayed,
/// so `opens()` tells the caller to catch up each time it opens.
///
/// Port of Android's `chat/RealtimeConnection.kt`. The clock, the random source and the wait
/// between attempts are injected.
final class RealtimeConnection: Sendable {
    static let pingSeconds: Int64 = 30
    static let tokenMarginMillis: Int64 = 30_000
    static let seenEvents = 1_000
    static let normalClosure = 1000

    private struct State {
        var token: RealtimeTokenDTO?
        var tokenExpiresAt: Int64 = 0
        /// Kotlin's insertion-ordered `LinkedHashMap` capped at `seenEvents`.
        var seen = Set<String>()
        var seenOrder: [String] = []
    }

    private let transport: any RealtimeTransport
    private let mintToken: @Sendable () async throws -> RealtimeTokenDTO
    private let now: @Sendable () -> Int64
    private let random: any RealtimeRandom
    private let sleep: @Sendable (_ millis: Int64) async throws -> Void
    private let state = Mutex(State())
    private let eventSignal = SharedSignal<RealtimeEnvelopeDTO>(buffer: 64)
    private let openSignal = SharedSignal<Void>(buffer: 1)

    init(
        transport: any RealtimeTransport,
        mintToken: @escaping @Sendable () async throws -> RealtimeTokenDTO,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
        random: any RealtimeRandom = SystemRealtimeRandom(),
        sleep: @escaping @Sendable (_ millis: Int64) async throws -> Void = { try await Task.sleep(for: .milliseconds($0)) }
    ) {
        self.transport = transport
        self.mintToken = mintToken
        self.now = now
        self.random = random
        self.sleep = sleep
    }

    /// Kotlin's `events: SharedFlow`. Subscribes when called.
    func events() -> AsyncStream<RealtimeEnvelopeDTO> { eventSignal.stream() }

    /// Each time the socket opens, the first time included. Kotlin's `opens: SharedFlow`.
    func opens() -> AsyncStream<Void> { openSignal.stream() }

    /// Keeps the socket open until cancelled, then closes it and returns.
    func run() async {
        var failures = 0
        while !Task.isCancelled {
            let outcome: Outcome
            do {
                outcome = await connectOnce(try await validToken())
            } catch is CancellationError {
                return
            } catch {
                outcome = Outcome(opened: false)
            }
            if Task.isCancelled { return }
            if outcome.unauthorized { state.withLock { $0.token = nil } }
            let wait: Int64
            if let retryAfter = outcome.retryAfterMillis {
                wait = retryAfter + 250 + random.nextLong(1_000)
            } else if outcome.opened {
                failures = 0
                wait = 1_000 + random.nextLong(5_000)
            } else {
                failures += 1
                let cap = min(Int64(1_000) << min(failures - 1, 5), 30_000)
                wait = 250 + Int64(random.nextDouble() * Double(cap))
            }
            do {
                try await sleep(wait)
            } catch {
                return
            }
        }
    }

    private func validToken() async throws -> RealtimeTokenDTO {
        let time = now()
        if let token = state.withLock({ state in state.token.flatMap { time < state.tokenExpiresAt ? $0 : nil } }) {
            return token
        }
        let fresh = try await mintToken()
        let expiresAt = now() + Int64(fresh.expiresIn ?? 300) * 1_000 - Self.tokenMarginMillis
        state.withLock { state in
            state.token = fresh
            state.tokenExpiresAt = expiresAt
        }
        return fresh
    }

    private func connectOnce(_ token: RealtimeTokenDTO) async -> Outcome {
        // OkHttp's `Request.Builder().url` throws on a bad URL; `run` treats it as a failed attempt.
        guard let url = URL(string: token.url), url.scheme != nil else { return Outcome(opened: false) }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token.token)", forHTTPHeaderField: "Authorization")
        let socket = transport.connect(request)
        return await withTaskCancellationHandler {
            var opened = false
            for await event in socket.events {
                switch event {
                case .opened:
                    opened = true
                    openSignal.emit(())
                case let .message(text):
                    receive(text)
                case .closed:
                    return Outcome(opened: opened)
                case let .failed(status, retryAfter):
                    let retryAfterMillis = retryAfter.flatMap { Int64($0) }.map { $0 * 1_000 }
                    return Outcome(opened: opened, retryAfterMillis: retryAfterMillis, unauthorized: status == 401 || status == 403)
                }
            }
            return Outcome(opened: opened)
        } onCancel: {
            socket.close(code: Self.normalClosure)
        }
    }

    private func receive(_ text: String) {
        if text == "pong" { return }
        guard let envelope = try? HydraJSON.decoder().decode(RealtimeEnvelopeDTO.self, from: Data(text.utf8)) else { return }
        let fresh = state.withLock { state -> Bool in
            guard state.seen.insert(envelope.eventId).inserted else { return false }
            state.seenOrder.append(envelope.eventId)
            if state.seenOrder.count > Self.seenEvents {
                state.seen.remove(state.seenOrder.removeFirst())
            }
            return true
        }
        if fresh { eventSignal.emit(envelope) }
    }

    private struct Outcome {
        var opened: Bool
        var retryAfterMillis: Int64?
        var unauthorized = false
    }
}
