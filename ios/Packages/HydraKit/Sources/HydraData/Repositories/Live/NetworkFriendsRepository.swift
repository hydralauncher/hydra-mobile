import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// Your friends and friend requests (`/profile/friends`, `/profile/friend-requests`). Empty, and edits
/// do nothing, when signed out. A friend request is addressed by the other user's id, which is also
/// their friend code. The last copy is kept on the device; friends from it show no presence, since
/// that is out of date by then.
///
/// Port of Android's `NetworkFriendsRepository`. Follows the session for as long as the app runs,
/// like Android's `@Singleton`; everything it starts for a session ends at sign-out.
final class NetworkFriendsRepository: FriendsRepository {
    /// The API's largest page.
    static let pageSize = 100
    static let accepted = "ACCEPTED"
    static let refused = "REFUSED"
    static let friendsKey = OfflineStore.friendsKey
    static let gameSessionThrottleMillis: Int64 = 10_000
    static let requestsKey = "friend-requests"

    private let api: HydraAPI
    private let session: any SessionRepository
    private let offline: OfflineStore
    private let friendState = ValueBroadcast<[Friend]>([])
    private let requestState = ValueBroadcast<[FriendRequest]>([])

    init(
        api: HydraAPI,
        session: any SessionRepository,
        account: AccountRepository,
        offline: OfflineStore,
        network: any NetworkMonitor,
        friendSignals: FriendSignals = FriendSignals()
    ) {
        self.api = api
        self.session = session
        self.offline = offline
        Task { [self, session, network, friendSignals] in
            await StreamCombiner.latest(session.signedIn, account.showsAdultGames, transform: { ($0, $1) }).collectLatest { signedIn, showsAdultGames in
                self.friendState.send([])
                self.requestState.send([])
                if !signedIn || showsAdultGames == nil { return }
                await self.restore()
                // Subscribed here, before anything can send a signal this session should see.
                let signals = friendSignals.signals()
                await withDiscardingTaskGroup { group in
                    group.addTask { await self.followSignals(signals) }
                    await self.loadBoth()
                    await network.whenBackOnline { await self.loadBoth() }
                }
            }
        }
    }

    func friends() -> AsyncStream<[Friend]> { friendState.stream() }
    var currentFriends: [Friend] { friendState.value }

    func requests() -> AsyncStream<[FriendRequest]> { requestState.stream() }

    func refreshRequests() async throws {
        try await loadRequests()
    }

    func refresh() async throws {
        try await withThrowingDiscardingTaskGroup { group in
            group.addTask { try await self.loadFriends() }
            group.addTask { try await self.loadRequests() }
        }
    }

    func acceptRequest(requestId: String) async throws -> Bool {
        guard session.currentSignedIn else { return false }
        requestState.update { $0.removeAll { $0.id == requestId } }
        let accepted = try await attempt {
            try await api.answerFriendRequest(userId: requestId, request: AnswerFriendRequestDTO(requestState: Self.accepted))
        } != nil
        try await loadFriends()
        try await loadRequests()
        return accepted
    }

    func refuseRequest(requestId: String) async throws -> Bool {
        guard session.currentSignedIn else { return false }
        requestState.update { $0.removeAll { $0.id == requestId } }
        let refused = try await attempt {
            try await api.answerFriendRequest(userId: requestId, request: AnswerFriendRequestDTO(requestState: Self.refused))
        } != nil
        if !refused { try await loadRequests() }
        return refused
    }

    func cancelRequest(requestId: String) async throws -> Bool {
        guard session.currentSignedIn else { return false }
        requestState.update { $0.removeAll { $0.id == requestId } }
        let cancelled = try await attempt { try await api.deleteFriendship(userId: requestId) } != nil
        if !cancelled { try await loadRequests() }
        return cancelled
    }

    func findByFriendCode(code: String) async throws -> UserSummary? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        return try await attempt { try await api.user(userId: trimmed) }.map {
            UserSummary(id: $0.id, displayName: $0.displayName, avatarUrl: $0.profileImageUrl, isCloudSubscriber: $0.hasActiveSubscription ?? false)
        }
    }

    func sendRequest(userId: String) async throws -> Bool {
        guard session.currentSignedIn else { return false }
        let sent = try await attempt { try await api.sendFriendRequest(request: SendFriendRequestDTO(friendCode: userId)) } != nil
        try await loadRequests()
        return sent
    }

    func undoFriendship(userId: String) async throws -> Bool {
        guard session.currentSignedIn else { return false }
        friendState.update { $0.removeAll { $0.user.id == userId } }
        let removed = try await attempt { try await api.deleteFriendship(userId: userId) } != nil
        if !removed { try await loadFriends() }
        return removed
    }

    func blockUser(userId: String) async throws -> Bool {
        guard session.currentSignedIn else { return false }
        friendState.update { $0.removeAll { $0.user.id == userId } }
        requestState.update { $0.removeAll { $0.user.id == userId } }
        let blocked = try await attempt { try await api.blockUser(userId: userId) } != nil
        if !blocked {
            try await loadFriends()
            try await loadRequests()
        }
        return blocked
    }

    // MARK: Private

    /// Kotlin's `coroutineScope { launch { loadFriends() }; launch { loadRequests() } }` for the
    /// session's own loads, which only cancellation (sign-out) interrupts.
    private func loadBoth() async {
        await withDiscardingTaskGroup { group in
            group.addTask { try? await self.loadFriends() }
            group.addTask { try? await self.loadRequests() }
        }
    }

    private func followSignals(_ signals: AsyncStream<FriendSignal>) async {
        let reload = ReloadGate()
        await withDiscardingTaskGroup { group in
            for await signal in signals {
                switch signal {
                case let .presence(friendId, online):
                    friendState.update { list in
                        list = list.map { friend in
                            guard friend.user.id == friendId else { return friend }
                            var changed = friend
                            if online {
                                changed.presence = friend.currentGame != nil ? .inGame : .online
                            } else {
                                changed.presence = .offline
                                changed.currentGame = nil
                            }
                            return changed
                        }
                    }
                case .gameSession:
                    guard reload.request() else { continue }
                    group.addTask {
                        // A burst of game sessions reloads the list at most every 10 seconds.
                        while reload.takePending() {
                            try? await self.loadFriends()
                            do {
                                try await Task.sleep(for: .milliseconds(Self.gameSessionThrottleMillis))
                            } catch {
                                return
                            }
                        }
                    }
                case .requests:
                    group.addTask { try? await self.loadRequests() }
                    group.addTask { try? await self.loadFriends() }
                }
            }
            // The session ended: the reload loop and request loads go with it.
            group.cancelAll()
        }
    }

    /// Shows the saved copy, if any, while the API answers.
    private func restore() async {
        if let list = await offline.read(.account, key: Self.friendsKey, as: [UserFriendDTO].self) {
            friendState.send(list.map { $0.toFriend().saved() })
        }
        if let list = await offline.read(.account, key: Self.requestsKey, as: [FriendRequestDTO].self) {
            requestState.send(list.map { $0.toModel() })
        }
    }

    private func loadFriends() async throws {
        guard session.currentSignedIn else { return }
        let fresh = Mutex(true)
        let list = try await attempt { [api, offline] in
            try await offline.fetch(
                .account,
                key: Self.friendsKey,
                as: [UserFriendDTO].self,
                onFallback: { fresh.withLock { $0 = false } }
            ) {
                try await Self.allFriends(api)
            }
        }
        guard let list else { return }
        let isFresh = fresh.withLock { $0 }
        friendState.send(list.map { isFresh ? $0.toFriend() : $0.toFriend().saved() })
    }

    private static func allFriends(_ api: HydraAPI) async throws -> [UserFriendDTO] {
        var friends: [UserFriendDTO] = []
        while true {
            let page = try await api.myFriends(take: pageSize, skip: friends.count)
            let pageFriends = page.friends ?? []
            friends += pageFriends
            if pageFriends.count < pageSize || friends.count >= page.totalFriends ?? 0 { return friends }
        }
    }

    private func loadRequests() async throws {
        guard session.currentSignedIn else { return }
        let list = try await attempt { [api, offline] in
            try await offline.fetch(.account, key: Self.requestsKey, as: [FriendRequestDTO].self) {
                try await api.friendRequests()
            }
        }
        guard let list else { return }
        requestState.send(list.map { $0.toModel() })
    }
}

private extension Friend {
    /// A friend from the saved copy: whether they're online or playing was true then, not now.
    func saved() -> Friend {
        var copy = self
        copy.presence = .unknown
        copy.currentGame = nil
        return copy
    }
}

/// Kotlin's `reload?.isActive` and `pending` for game-session signals: at most one reload loop,
/// which runs again while signals keep arriving.
private final class ReloadGate: Sendable {
    private let state = Mutex((pending: false, running: false))

    /// Notes a signal; true when no loop is running, so the caller starts one.
    func request() -> Bool {
        state.withLock { state in
            state.pending = true
            if state.running { return false }
            state.running = true
            return true
        }
    }

    /// Kotlin's `pending.getAndSet(false)`; ends the loop (atomically) when nothing is pending.
    func takePending() -> Bool {
        state.withLock { state in
            if state.pending {
                state.pending = false
                return true
            }
            state.running = false
            return false
        }
    }
}
