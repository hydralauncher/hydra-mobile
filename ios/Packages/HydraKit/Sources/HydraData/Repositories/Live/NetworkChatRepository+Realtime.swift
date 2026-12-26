import Foundation
import HydraModel
import HydraNetwork

// The realtime socket's events in `NetworkChatRepository`, and catching up on what it missed.

extension NetworkChatRepository {
    /// Keeps the socket open until cancelled (Hydra left the foreground, went offline or signed out).
    func stayConnected() async {
        // Subscribed before the socket runs, as Kotlin's `CoroutineStart.UNDISPATCHED` does.
        let opens = realtime.opens()
        let events = realtime.events()
        await withDiscardingTaskGroup { group in
            group.addTask { [self] in
                for await _ in opens {
                    notificationSignal.emit(())
                    try? await catchUpAll()
                }
            }
            group.addTask { [self] in
                for await envelope in events { try? await handle(envelope) }
            }
            await realtime.run()
            group.cancelAll()
        }
    }

    /// One realtime event.
    func handle(_ envelope: RealtimeEnvelopeDTO) async throws {
        switch envelope.event {
        case "notification":
            notificationSignal.emit(())
            return
        case "friendPresence":
            if let presence = envelope.decode(FriendPresenceEventDTO.self) {
                friendSignals.emit(.presence(friendId: presence.friendId, online: presence.isOnline))
            }
            return
        case "friendGameSession":
            friendSignals.emit(.gameSession)
            return
        case "friendRequest":
            friendSignals.emit(.requests)
            notificationSignal.emit(())
            return
        default:
            break
        }
        guard let me = try await myId() else { return }
        switch envelope.event {
        case "chatMessage": envelope.decode(ChatMessageEventDTO.self).map { onMessage($0, me) }
        case "chatReaction": envelope.decode(ChatReactionEventDTO.self).map { onReaction($0, me) }
        case "chatTyping": envelope.decode(ChatTypingEventDTO.self).map { showTyping($0.senderId) }
        case "chatMessageHidden": envelope.decode(ChatMessageVisibilityEventDTO.self).map { onHidden($0, me) }
        case "chatMessageRestored": envelope.decode(ChatMessageVisibilityEventDTO.self).map { onRestored($0, me) }
        case "chatMessageRejected": envelope.decode(ChatMessageRejectedEventDTO.self).map { onRejected($0, me) }
        default: break
        }
    }

    private func onMessage(_ event: ChatMessageEventDTO, _ me: String) {
        let fromMe = event.senderId == me
        let friendId = fromMe ? event.recipientId : event.senderId
        let message = event.toMessage(myId: me)
        let holder = existingHolder(friendId)
        var isNew = true
        if holder?.value.load == .loading { jobs.withLock { _ = $0.missedWhileLoading.insert(friendId) } }
        if let holder, holder.value.load == .loaded {
            let thread = holder.value
            isNew = !thread.messages.contains { $0.id == message.id && $0.seq != nil }
            let gap = thread.latestSeq > 0 && event.seq > thread.latestSeq + 1
            holder.update { $0.messages = $0.messages.mergedWith([message], keepReactions: true) }
            if gap { tasks.launch { [self] in try? await catchUp(friendId) } }
        }
        rememberLast(friendId, latest: message)
        if fromMe { settled(message.id) }
        if fromMe {
            // Sent from another device: that moved your read pointer too.
            setUnread(friendId, 0)
        } else if isNew {
            stopTyping(friendId)
            if visible.withLock({ $0 }) == friendId && foreground.value {
                markRead(friendId: friendId)
            } else {
                addUnread(friendId, message.createdAt)
                incoming.emit(friendId)
            }
        }
    }

    private func onReaction(_ event: ChatReactionEventDTO, _ me: String) {
        let fromMe = event.senderId == me
        let friendId = fromMe ? event.recipientId : event.senderId
        existingHolder(friendId)?.update { $0.messages = $0.messages.withReaction(seq: event.seq, fromMe: fromMe, emoji: event.emoji) }
    }

    private func onHidden(_ event: ChatMessageVisibilityEventDTO, _ me: String) {
        let friendId = event.senderId == me ? event.recipientId : event.senderId
        existingHolder(friendId)?.update { $0.messages = $0.messages.withHidden(seq: event.seq) }
        rememberLast(friendId)
    }

    /// The event carries no text, so the message is fetched again.
    private func onRestored(_ event: ChatMessageVisibilityEventDTO, _ me: String) {
        let friendId = event.senderId == me ? event.recipientId : event.senderId
        guard let holder = existingHolder(friendId) else { return }
        tasks.launch { [self] in
            let page = try? await attempt { [api] in try await api.chatMessages(friendId: friendId, after: event.seq - 1, take: 1) }
            guard let page,
                  let restored = (page.messages ?? []).first(where: { $0.seq == event.seq && !($0.hidden ?? false) })
            else { return }
            holder.update { $0.messages = $0.messages.withHidden(seq: event.seq, restored: restored.toMessage(myId: me)) }
            rememberLast(friendId)
        }
    }

    private func onRejected(_ event: ChatMessageRejectedEventDTO, _ me: String) {
        if event.senderId != me { return }
        checks.withLock { $0.removeValue(forKey: event.clientNonce) }?.task.cancel()
        let status: ChatMessage.Status = event.reason == "blocked" ? .blocked : .failed
        existingHolder(event.recipientId)?.update { $0.messages = $0.messages.withStatus(event.clientNonce, status) }
    }

    private func showTyping(_ friendId: String) {
        typingState.update { _ = $0.insert(friendId) }
        let job = tasks.launch { [self] in
            do {
                try await Task.sleep(for: .milliseconds(Self.typingShownMillis))
            } catch {
                return
            }
            typingState.update { _ = $0.remove(friendId) }
        }
        let previous = jobs.withLock { jobs in
            defer { jobs.typingJobs[friendId] = job }
            return jobs.typingJobs[friendId]
        }
        previous?.cancel()
    }

    private func stopTyping(_ friendId: String) {
        jobs.withLock { $0.typingJobs.removeValue(forKey: friendId) }?.cancel()
        typingState.update { _ = $0.remove(friendId) }
    }

    /// The socket just opened: fetch what it may have missed.
    func catchUpAll() async throws {
        try await refreshUnread()
        try await refreshConversations()
        try await refreshFeatures()
        for friendId in threads.withLock({ Array($0.keys) }) { try await catchUp(friendId) }
    }

    /// Fetches the latest page of a loaded conversation, which also brings reactions up to date. If it
    /// doesn't reach what's loaded, the gap is too big to page through, so older messages are dropped.
    func catchUp(_ friendId: String) async throws {
        guard let holder = existingHolder(friendId), holder.value.load == .loaded else { return }
        guard let me = try await myId() else { return }
        let page = try await attempt { [api] in try await api.chatMessages(friendId: friendId, take: Self.pageSize) }
        guard let page else { return }
        let fresh = page.latest(me)
        holder.update { thread in
            let first = fresh.first(where: { $0.seq != nil })?.seq
            let gap = first.map { thread.latestSeq > 0 && $0 > thread.latestSeq + 1 } ?? false
            let kept = gap ? thread.messages.filter { $0.seq == nil } : thread.messages
            thread.messages = kept.mergedWith(fresh)
            thread.hasMoreBefore = gap ? page.hasMore ?? false : thread.hasMoreBefore
            thread.canSend = page.canSend ?? true
            thread.lastReadSeq = max(thread.lastReadSeq, page.lastReadSeq ?? 0)
        }
        settleHeld(friendId, page)
        setUnread(friendId, page.unreadCount ?? 0)
        rememberLast(friendId)
    }
}

extension RealtimeEnvelopeDTO {
    /// The payload as `T`; nil when it isn't one (Kotlin's `runCatching { decodeFromJsonElement }`).
    func decode<T: Decodable>(_ type: T.Type) -> T? {
        guard let data = try? HydraJSON.encoder().encode(payload ?? [:]) else { return nil }
        return try? HydraJSON.decoder().decode(T.self, from: data)
    }
}
