import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// Direct messages, as desktop handles them: pages from `/profile/chats/{friendId}/messages`, and
/// the realtime socket for arriving messages, reactions, typing and moderation while Hydra is in the
/// foreground. Messages are sent optimistically under a client nonce, which the delivered copy and the
/// socket's echo of it both carry, so the three collapse into one. The socket never replays what it
/// missed, so every time it opens the unread counts and the loaded conversations are fetched again.
///
/// Images go up first, each to its own presigned URL through `client`, which carries no Hydra
/// credentials. The API then holds the message while it checks them: the socket says when it's
/// delivered or turned away, and the conversation is looked up again when it doesn't.
///
/// The Messages list comes from `/profile/chats`, a page at a time, and is kept on the device so it
/// shows offline; live messages update it in between.
///
/// Port of Android's `NetworkChatRepository`, split by concern: sending in `+Sending`, the socket's
/// events in `+Realtime`, the Messages list and unread counts in `+Conversations`. Kotlin's
/// application-scope jobs run in `tasks`, which sign-out cancels.
final class NetworkChatRepository: ChatRepository {
    static let pageSize = 50
    static let markReadDelayMillis: Int64 = 500
    static let typingPingMillis: Int64 = 3_000
    static let typingShownMillis: Int64 = 5_000
    static let conversationsPageSize = 50
    static let pendingLookupMillis: Int64 = 20_000
    static let pendingLookups = 6
    static let progressStep: Float = 0.02
    static let reportDetailsMaxLength = 500
    static let chatImages = "CHAT_IMAGES"
    static let indexSize = 100
    static let indexKey = "chat-conversations"
    static let trustedHostsKey = "chat-trusted-hosts"

    let api: HydraAPI
    let session: any SessionRepository
    let account: AccountRepository
    let offline: OfflineStore
    let network: any NetworkMonitor
    /// Uploads images to their presigned URLs (and, in the app, opens the socket): Kotlin's `client`.
    let client: URLSession
    let imagePreparer: any ChatImagePreparer
    let friendSignals: FriendSignals
    let realtime: RealtimeConnection

    /// Kotlin's application scope for this session's jobs.
    let tasks = SessionTasks()

    let incoming = SharedSignal<String>(buffer: 8)
    let notificationSignal = SharedSignal<Void>(buffer: 8)
    /// Kotlin's `friends.friends.stateIn(scope, Eagerly, emptyList())`.
    let friendList = ValueBroadcast<[Friend]>([])

    let threads = Mutex<[String: ValueBroadcast<ChatThread>]>([:])
    let index = ValueBroadcast<[String: ChatIndexEntry]>([:])
    let unread = ValueBroadcast<[String: Unread]>([:])
    let typingState = ValueBroadcast<Set<String>>([])
    let foreground = ValueBroadcast(false)
    let trustedHosts = ValueBroadcast<Set<String>>([])
    let imagesFlag = ValueBroadcast(false)
    let paging = ValueBroadcast(ConversationPaging())
    let sendWindow = SendWindow()

    /// Your messages with images not delivered yet, by client nonce.
    let outgoing = Mutex<[String: Outgoing]>([:])

    /// Held messages waiting for the socket's answer, by client nonce. A job leaves once it ends,
    /// so being here means Kotlin's `isActive`.
    let checks = Mutex<[String: Job]>([:])

    /// The conversation on screen; Kotlin's `@Volatile visible`, which sign-out leaves alone.
    let visible = Mutex<String?>(nil)

    /// Everything else Kotlin keeps in maps and `@Volatile` fields, reset at sign-out.
    let jobs = Mutex(Jobs())

    struct Jobs {
        /// Where the next page of conversations starts; nil once they're all loaded.
        var conversationsCursor: String?
        /// The running conversations page, if any.
        var conversationsJob: UUID?
        var markJobs: [String: Task<Void, Never>] = [:]
        var missedWhileLoading = Set<String>()
        var markedSeq: [String: Int] = [:]
        var typingJobs: [String: Task<Void, Never>] = [:]
        var lastTypingPing: [String: Int64] = [:]
    }

    struct Unread: Sendable, Hashable {
        var count: Int
        var lastAt: Int64
    }

    /// A launched job and the token it clears itself with.
    struct Job: Sendable {
        let token: UUID
        let task: Task<Void, Never>
    }

    /// The app's repository: the socket opens on `client`.
    convenience init(
        api: HydraAPI,
        session: any SessionRepository,
        account: AccountRepository,
        friends: any FriendsRepository,
        offline: OfflineStore,
        network: any NetworkMonitor,
        client: URLSession,
        imagePreparer: any ChatImagePreparer,
        friendSignals: FriendSignals = FriendSignals()
    ) {
        self.init(
            api: api,
            session: session,
            account: account,
            friends: friends,
            offline: offline,
            network: network,
            client: client,
            transport: URLSessionRealtimeTransport(session: client),
            imagePreparer: imagePreparer,
            friendSignals: friendSignals
        )
    }

    /// `transport` opens the realtime socket.
    init(
        api: HydraAPI,
        session: any SessionRepository,
        account: AccountRepository,
        friends: any FriendsRepository,
        offline: OfflineStore,
        network: any NetworkMonitor,
        client: URLSession,
        transport: any RealtimeTransport,
        imagePreparer: any ChatImagePreparer,
        friendSignals: FriendSignals = FriendSignals()
    ) {
        self.api = api
        self.session = session
        self.account = account
        self.offline = offline
        self.network = network
        self.client = client
        self.imagePreparer = imagePreparer
        self.friendSignals = friendSignals
        realtime = RealtimeConnection(transport: transport, mintToken: { [api] in try await api.realtimeToken() })

        Task { [friendList] in
            for await list in friends.friends() { friendList.send(list) }
        }
        Task { [self, session] in
            await session.signedIn.collectLatest { previous, signedIn in
                // Kotlin resets on the first value too, synchronously at construction. Here that value
                // arrives a moment later, so the first time only the leftover prepared images go: a
                // conversation opened in between stays.
                if previous == nil {
                    self.imagePreparer.clear()
                } else {
                    self.reset()
                }
                if !signedIn { return }
                await self.restoreIndex()
                await withDiscardingTaskGroup { group in
                    group.addTask { try? await self.refreshUnread() }
                    group.addTask { try? await self.refreshConversations() }
                    group.addTask { try? await self.refreshFeatures() }
                    await combineLatest(self.foreground.stream(), self.network.isOnline) { $0 && $1 }
                        .removingDuplicates()
                        .collectLatest { live in
                            if live { await self.stayConnected() }
                        }
                }
            }
        }
    }

    // MARK: ChatRepository streams

    func conversations() -> AsyncStream<[ChatConversation]> {
        combineLatest(index.stream(), unread.stream(), friendList.stream()) { entries, counts, friendList in
            let byId = Dictionary(friendList.map { ($0.user.id, $0) }, uniquingKeysWith: { _, last in last })
            // Kotlin's `entries.keys + counts.keys`: a set, the index's ids first.
            var ids = Array(entries.keys)
            ids += counts.keys.filter { entries[$0] == nil }
            let rows = ids.compactMap { id -> ChatConversation? in
                let entry = entries[id]
                let count = counts[id]
                let user = byId[id]?.user
                    ?? entry.map { UserSummary(id: id, displayName: $0.displayName, avatarUrl: $0.avatarUrl, isCloudSubscriber: $0.isCloudSubscriber) }
                guard let user else { return nil }
                return ChatConversation(
                    friend: user,
                    lastMessage: entry.map { ChatPreview(text: $0.text, fromMe: $0.fromMe, imageCount: $0.imageCount, hidden: $0.hidden) },
                    lastMessageAt: max(entry?.at ?? 0, count?.lastAt ?? 0),
                    unreadCount: count?.count ?? 0
                )
            }
            // Newest first; ties by id, since Swift dictionaries have no insertion order to fall back on.
            return rows.sorted { ($0.lastMessageAt, $1.friend.id) > ($1.lastMessageAt, $0.friend.id) }
        }
    }

    func incomingMessages() -> AsyncStream<String> { incoming.stream() }

    /// Kotlin's `internal val notificationSignals`: the socket opened, or a notification arrived.
    /// Subscribes afresh each time it's read. For `NetworkNotificationsRepository`.
    var notificationSignals: AsyncStream<Void> { notificationSignal.stream() }

    var conversationPaging: AsyncStream<ConversationPaging> { paging.stream() }

    var currentConversationPaging: ConversationPaging { paging.value }

    var imagesEnabled: AsyncStream<Bool> { imagesFlag.stream() }

    var currentImagesEnabled: Bool { imagesFlag.value }

    var totalUnread: AsyncStream<Int> { unread.distinctStream(Self.total) }

    var currentTotalUnread: Int { Self.total(unread.value) }

    var typing: AsyncStream<Set<String>> { typingState.stream() }

    var currentTyping: Set<String> { typingState.value }

    var trustedLinkHosts: AsyncStream<Set<String>> { trustedHosts.stream() }

    var currentTrustedLinkHosts: Set<String> { trustedHosts.value }

    func thread(friendId: String) -> AsyncStream<ChatThread> { holder(friendId).stream() }

    func currentThread(friendId: String) -> ChatThread { holder(friendId).value }

    // MARK: Conversations

    func open(friend: UserSummary) async throws {
        guard session.currentSignedIn else { return }
        let holder = holder(friend.id)
        if holder.value.load == .loaded {
            try await catchUp(friend.id)
            return
        }
        holder.update { $0.load = .loading }
        let me = try await myId()
        var page: ChatMessagesPageDTO?
        if me != nil {
            page = try await attempt { [api] in try await api.chatMessages(friendId: friend.id, take: Self.pageSize) }
        }
        guard let me, let page else {
            holder.update { $0.load = .error }
            return
        }
        holder.update { thread in
            thread.messages = thread.messages.mergedWith(page.latest(me))
            thread.load = .loaded
            thread.hasMoreBefore = page.hasMore ?? false
            thread.canSend = page.canSend ?? true
            thread.lastReadSeq = page.lastReadSeq ?? 0
        }
        settleHeld(friend.id, page)
        setUnread(friend.id, page.unreadCount ?? 0)
        rememberLast(friend.id, user: friend)
        if jobs.withLock({ $0.missedWhileLoading.remove(friend.id) != nil }) { try await catchUp(friend.id) }
    }

    func loadOlder(friendId: String) async throws {
        guard let holder = existingHolder(friendId) else { return }
        guard let me = try await myId() else { return }
        // Kotlin checks `loadingOlder` and sets it with nothing in between on the main thread. Calls
        // here can run side by side, so the check and the set are one step: a page loads once.
        var oldest: Int?
        holder.update { thread in
            guard !thread.loadingOlder, thread.hasMoreBefore,
                  let seq = thread.messages.first(where: { $0.seq != nil })?.seq else { return }
            oldest = seq
            thread.loadingOlder = true
        }
        guard let oldest else { return }
        defer { holder.update { $0.loadingOlder = false } }
        let page = try await attempt { [api] in
            try await api.chatMessages(friendId: friendId, before: oldest, take: Self.pageSize)
        }
        guard let page else { return }
        holder.update { thread in
            thread.messages = thread.messages.mergedWith((page.messages ?? []).map { $0.toMessage(myId: me) })
            thread.hasMoreBefore = page.hasMore ?? false
        }
    }

    func dismiss(friendId: String, messageId: String) async throws -> Bool {
        guard let holder = existingHolder(friendId) else { return false }
        let message = holder.value.messages.first {
            $0.id == messageId && $0.seq == nil && ($0.status == .failed || $0.status == .blocked)
        }
        guard let message else { return false }
        if message.hasImages {
            // One that failed before it was posted isn't held, which is fine too.
            let result = try await attemptResult { [api] in try await api.dismissChatPending(friendId: friendId, clientNonce: messageId) }
            if case let .failure(error) = result, chatErrorCode(error) != ChatErrorCode.pendingMessageNotFound { return false }
        }
        holder.update { $0.messages.removeAll { $0.id == messageId } }
        settled(messageId)
        rememberLast(friendId)
        return true
    }

    func prepareImages(uris: [String], held: [ChatDraftImage]) async throws -> ChatImagePick {
        try await imagePreparer.pick(uris: uris, held: held)
    }

    func discardImages(images: [ChatDraftImage]) {
        for image in images { imagePreparer.discard(image: image) }
    }

    func report(friendId: String, seq: Int, reason: ChatReportReason, details: String) async throws -> ChatReportResult {
        // Kotlin's `take(500)` counts UTF-16 units, as the API does; `prefix` would count characters.
        let description = details.trimmed.prefixUTF16(Self.reportDetailsMaxLength).nonEmpty
        let result = try await attemptResult { [api] in
            try await api.reportChatMessage(friendId: friendId, seq: seq, request: ChatReportRequestDTO(reason: reason.value, description: description))
        }
        switch result {
        case .success: return .sent
        case let .failure(error) where chatErrorCode(error) == ChatErrorCode.rateLimited: return .rateLimited
        case .failure: return .failed
        }
    }

    func react(friendId: String, seq: Int, emoji: String?) async throws -> ChatReactResult {
        guard let me = try await myId() else { return .failed }
        guard let holder = existingHolder(friendId) else { return .failed }
        guard let before = holder.value.messages.first(where: { $0.seq == seq })?.reactions else { return .failed }
        holder.update { $0.messages = $0.messages.withReaction(seq: seq, fromMe: true, emoji: emoji, pending: true) }
        return try await tasks.outliving { [api] in
            let result = try await attemptResult {
                if let emoji {
                    try await api.setChatReaction(friendId: friendId, seq: seq, request: ChatReactionRequestDTO(emoji: emoji))
                } else {
                    try await api.removeChatReaction(friendId: friendId, seq: seq)
                }
            }
            if case let .success(saved) = result {
                holder.update { $0.messages = $0.messages.withReactions(seq: seq, reactions: (saved.reactions ?? []).toReactions(myId: me)) }
                return .saved
            }
            holder.update { $0.messages = $0.messages.withReactions(seq: seq, reactions: before) }
            switch chatErrorCode(result) {
            case ChatErrorCode.rateLimited:
                return .rateLimited
            case ChatErrorCode.notFriends:
                holder.update { $0.canSend = false }
                return .failed
            default:
                return .failed
            }
        }
    }

    func markRead(friendId: String) {
        let job = tasks.launch { [self] in
            do {
                try await Task.sleep(for: .milliseconds(Self.markReadDelayMillis))
            } catch {
                return
            }
            guard let seq = existingHolder(friendId)?.value.latestSeq else { return }
            let marked = jobs.withLock { $0.markedSeq[friendId] ?? -1 }
            if seq == 0 || (marked >= seq && unread.value[friendId] == nil) { return }
            let result = try? await attempt { [api] in
                try await api.markChatRead(friendId: friendId, request: MarkChatReadRequestDTO(seq: seq))
            }
            guard let result else { return }
            jobs.withLock { $0.markedSeq[friendId] = seq }
            existingHolder(friendId)?.update { $0.lastReadSeq = max($0.lastReadSeq, seq) }
            setUnread(friendId, result.unreadCount ?? 0)
        }
        let previous = jobs.withLock { jobs in
            defer { jobs.markJobs[friendId] = job }
            return jobs.markJobs[friendId]
        }
        previous?.cancel()
    }

    func markRead(friendId: String, seq: Int) async throws -> Bool {
        for await restored in session.restored where restored { break }
        try Task.checkCancellation()
        return try await tasks.outliving { [self] in
            guard session.currentSignedIn else { return false }
            let result = try await attempt { [api] in
                try await api.markChatRead(friendId: friendId, request: MarkChatReadRequestDTO(seq: seq))
            }
            try Task.checkCancellation()
            guard let result else { return false }
            jobs.withLock { $0.markedSeq[friendId] = max($0.markedSeq[friendId] ?? seq, seq) }
            existingHolder(friendId)?.update { $0.lastReadSeq = max($0.lastReadSeq, seq) }
            setUnread(friendId, result.unreadCount ?? 0)
            return true
        }
    }

    func notifyTyping(friendId: String) {
        let now = currentTimeMillis()
        if now - (jobs.withLock { $0.lastTypingPing[friendId] } ?? 0) < Self.typingPingMillis { return }
        if existingHolder(friendId)?.value.canSend == false { return }
        jobs.withLock { $0.lastTypingPing[friendId] = now }
        tasks.launch { [api] in _ = try? await attempt { try await api.chatTyping(friendId: friendId) } }
    }

    func setVisibleConversation(friendId: String?) {
        visible.withLock { $0 = friendId }
    }

    func setForeground(foreground: Bool) {
        self.foreground.send(foreground)
    }

    func trustLinkHost(host: String) {
        var hosts: Set<String> = []
        trustedHosts.update { trusted in
            trusted.insert(host.lowercased())
            hosts = trusted
        }
        let saved = Array(hosts)
        tasks.launch { [offline] in await offline.write(.account, key: Self.trustedHostsKey, value: saved) }
    }

    // MARK: Shared helpers

    func myId() async throws -> String? {
        try await account.current()?.id
    }

    /// Kotlin's `threads.computeIfAbsent`.
    func holder(_ friendId: String) -> ValueBroadcast<ChatThread> {
        threads.withLock { threads in
            if let holder = threads[friendId] { return holder }
            let holder = ValueBroadcast(ChatThread(friendId: friendId))
            threads[friendId] = holder
            return holder
        }
    }

    /// Kotlin's `threads[friendId]`.
    func existingHolder(_ friendId: String) -> ValueBroadcast<ChatThread>? {
        threads.withLock { $0[friendId] }
    }

    func reset() {
        tasks.cancelAll()
        threads.withLock { $0.removeAll() }
        index.send([:])
        trustedHosts.send([])
        unread.send([:])
        typingState.send([])
        let stale = jobs.withLock { jobs in
            defer { jobs = Jobs() }
            return Array(jobs.markJobs.values) + Array(jobs.typingJobs.values)
        }
        for task in stale { task.cancel() }
        let held = checks.withLock { checks in
            defer { checks.removeAll() }
            return Array(checks.values)
        }
        for check in held { check.task.cancel() }
        outgoing.withLock { $0.removeAll() }
        paging.send(ConversationPaging())
        imagesFlag.send(false)
        imagePreparer.clear()
    }

    private static func total(_ counts: [String: Unread]) -> Int {
        counts.values.reduce(0) { $0 + $1.count }
    }
}

extension Array where Element == ChatMessage {
    func withStatus(_ id: String, _ status: ChatMessage.Status) -> [ChatMessage] {
        map { message in
            guard message.id == id else { return message }
            var changed = message
            changed.status = status
            changed.failure = nil
            return changed
        }
    }
}

extension String {
    /// Kotlin's `take(limit)`: at most `limit` UTF-16 units (JavaScript's `length`, what the API
    /// counts). A character that would cross the limit is left out whole rather than split.
    func prefixUTF16(_ limit: Int) -> String {
        var units = 0
        var scalars = String.UnicodeScalarView()
        for scalar in unicodeScalars {
            units += scalar.utf16.count
            if units > limit { break }
            scalars.append(scalar)
        }
        return String(scalars)
    }
}

extension ChatMessagesPageDTO {
    /// The latest page with your held messages after it, as the API lists them.
    func latest(_ me: String) -> [ChatMessage] {
        (messages ?? []).map { $0.toMessage(myId: me) } + (pendingMessages ?? []).map { $0.toMessage() }
    }
}
