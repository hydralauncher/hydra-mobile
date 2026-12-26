import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// The read-only "Hydra" conversation (`/profile/official-messages`), polled while Hydra is in the
/// foreground and online, as often as the API's `nextPollSeconds` allows (at least a minute apart).
///
/// Port of Android's `NetworkOfficialChatRepository`. `language` is the device's language tag
/// (Kotlin's `Locale.getDefault().toLanguageTag()`).
final class NetworkOfficialChatRepository: OfficialChatRepository {
    static let pageSize = 30
    static let minPollSeconds = 60
    static let markReadDelayMillis: Int64 = 600

    private struct State {
        var nextRefreshAt: Int64 = 0
        var markJob: Task<Void, Never>?
        var markedSeq = 0
    }

    private let api: HydraAPI
    private let session: any SessionRepository
    private let language: String
    private let now: @Sendable () -> Int64
    private let sleep: @Sendable (_ millis: Int64) async throws -> Void
    private let state = ValueBroadcast(NetworkOfficialChatRepository.emptyThread())
    private let unread = ValueBroadcast(0)
    private let foreground = ValueBroadcast(false)
    private let refreshLock = AsyncLock()
    private let mutable = Mutex(State())

    init(
        api: HydraAPI,
        session: any SessionRepository,
        network: any NetworkMonitor,
        language: String,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
        sleep: @escaping @Sendable (_ millis: Int64) async throws -> Void = { try await Task.sleep(for: .milliseconds($0)) }
    ) {
        self.api = api
        self.session = session
        self.language = language
        self.now = now
        self.sleep = sleep
        Task { [self, session, network] in
            await session.signedIn.collectLatest { previous, signedIn in
                // Kotlin resets on the first value too, synchronously at construction; here it arrives
                // a moment later, when there's nothing to reset but what was opened in between.
                if previous != nil { self.reset() }
                if !signedIn { return }
                await combineLatest(self.foreground.stream(), network.isOnline) { $0 && $1 }
                    .removingDuplicates()
                    .collectLatest { live in
                        while live {
                            let wait = self.mutable.withLock { $0.nextRefreshAt } - self.now()
                            do {
                                if wait > 0 { try await self.sleep(wait) }
                                _ = try await self.refresh()
                            } catch {
                                return
                            }
                        }
                    }
            }
        }
    }

    var thread: AsyncStream<ChatThread> { state.stream() }

    var currentThread: ChatThread { state.value }

    var unreadCount: AsyncStream<Int> { unread.stream() }

    var currentUnreadCount: Int { unread.value }

    func open() async throws {
        guard session.currentSignedIn else { return }
        state.update { thread in
            if thread.load != .loaded { thread.load = .loading }
        }
        let refreshed = try await refresh()
        if !refreshed {
            state.update { thread in
                if thread.load == .loading { thread.load = .error }
            }
        }
    }

    func loadOlder() async throws {
        // Checked and set in one step: calls can run side by side here, so a page loads once.
        var oldest: Int?
        state.update { current in
            guard !current.loadingOlder, current.hasMoreBefore, let seq = current.messages.first?.seq else { return }
            oldest = seq
            current.loadingOlder = true
        }
        guard let oldest else { return }
        defer { state.update { $0.loadingOlder = false } }
        let page = try await attempt { [api, language] in
            try await api.officialMessages(language: language, beforeSeq: oldest, limit: Self.pageSize)
        }
        guard let page else { return }
        state.update { thread in
            thread.messages = Self.merge(thread.messages, (page.messages ?? []).map { $0.toMessage() })
            thread.hasMoreBefore = page.hasMoreBefore ?? false
        }
    }

    func markRead() {
        let job = Task { [self] in
            do {
                try await sleep(Self.markReadDelayMillis)
            } catch {
                return
            }
            let seq = state.value.latestSeq
            let markedSeq = mutable.withLock { $0.markedSeq }
            if seq == 0 || (seq <= markedSeq && unread.value == 0) { return }
            let marked: Void? = try? await attempt { [api] in
                try await api.markOfficialMessagesRead(request: OfficialMarkReadRequestDTO(upToSeq: seq))
            }
            guard marked != nil else { return }
            mutable.withLock { $0.markedSeq = seq }
            unread.send(0)
            state.update { $0.lastReadSeq = max($0.lastReadSeq, seq) }
        }
        let previous = mutable.withLock { state in
            defer { state.markJob = job }
            return state.markJob
        }
        previous?.cancel()
    }

    func setForeground(foreground: Bool) {
        self.foreground.send(foreground)
    }

    // MARK: Private

    private func refresh() async throws -> Bool {
        try await refreshLock.withLock {
            let page = try await attempt { [api, language] in
                try await api.officialMessages(language: language, limit: Self.pageSize)
            }
            let pollSeconds = max(page?.nextPollSeconds ?? 0, Self.minPollSeconds)
            let nextRefreshAt = now() + Int64(pollSeconds) * 1_000
            mutable.withLock { $0.nextRefreshAt = nextRefreshAt }
            guard let page else { return false }
            let dtos = page.messages ?? []
            let latest = dtos.map { $0.toMessage() }
            let latestSeq = latest.last?.seq ?? 0
            let readOnServer = dtos.first(where: { $0.isUnread == true }).map { $0.seq - 1 } ?? latestSeq
            state.update { thread in
                let firstLoad = thread.load != .loaded
                let firstLatestSeq = latest.first?.seq ?? 0
                thread.messages = firstLoad
                    ? latest
                    : Self.merge(thread.messages.filter { ($0.seq ?? 0) < firstLatestSeq }, latest)
                thread.load = .loaded
                thread.hasMoreBefore = firstLoad ? page.hasMoreBefore ?? false : thread.hasMoreBefore || page.hasMoreBefore ?? false
                thread.lastReadSeq = firstLoad ? readOnServer : max(thread.lastReadSeq, readOnServer)
            }
            let markedSeq = mutable.withLock { $0.markedSeq }
            unread.send(latestSeq <= markedSeq ? 0 : page.unreadCount ?? 0)
            return true
        }
    }

    private func reset() {
        let job = mutable.withLock { state in
            defer { state = State() }
            return state.markJob
        }
        job?.cancel()
        unread.send(0)
        state.send(Self.emptyThread())
    }

    /// Kotlin's `(older + newer).distinctBy { it.id }.sortedBy { it.seq ?: 0 }`: the first copy of
    /// each id wins, and equal seqs keep their order.
    private static func merge(_ older: [ChatMessage], _ newer: [ChatMessage]) -> [ChatMessage] {
        var seen = Set<String>()
        let distinct = (older + newer).filter { seen.insert($0.id).inserted }
        return distinct.enumerated()
            .sorted { ($0.element.seq ?? 0, $0.offset) < ($1.element.seq ?? 0, $1.offset) }
            .map(\.element)
    }

    private static func emptyThread() -> ChatThread {
        ChatThread(friendId: OfficialChatRepositoryConstants.senderId, canSend: false)
    }
}

private extension OfficialMessageDTO {
    func toMessage() -> ChatMessage {
        ChatMessage(
            id: id,
            seq: seq,
            fromMe: false,
            text: body ?? "",
            createdAt: parseInstant(createdAt),
            images: (attachments ?? []).map { $0.toImage() }
        )
    }
}
