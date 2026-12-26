import Foundation
import HydraData
import HydraModel
import HydraUI

/// What the Friends tab shows. Port of Android's `FriendsUiState`.
enum FriendsUiState: Equatable, Sendable {
    case loading
    case success(FriendsSuccess)

    var success: FriendsSuccess? {
        if case let .success(value) = self { value } else { nil }
    }
}

struct FriendsSuccess: Equatable, Sendable {
    var me: UserSummary
    var myFriendCode: String
    var totalFriends: Int
    var received: [FriendRequest]
    var sent: [FriendRequest]
    var online: [Friend]
    var offline: [Friend]
    var isFiltering: Bool
    var unread: [String: Int] = [:]

    var hasRequests: Bool { !received.isEmpty || !sent.isEmpty }
    var isEmpty: Bool { !hasRequests && online.isEmpty && offline.isEmpty }
}

/// Result of looking a friend code up in the Add friend sheet.
enum FriendLookup: Equatable, Sendable {
    case idle
    case searching
    case notFound
    /// Kotlin's `Self`.
    case myself
    case found(user: UserSummary, relation: FoundRelation)
}

/// Kotlin's `FoundRelation.None` is `unrelated`: `.none` clashes with `Optional`.
enum FoundRelation: Equatable, Sendable { case unrelated, friends, pending }

struct AddFriendUiState: Equatable, Sendable {
    var code = ""
    var lookup: FriendLookup = .idle
    var requestSent = false
}

enum FriendsEvent: Equatable, Sendable { case accepted, refused, cancelled, removed, blocked, failed, offline }

let friendCodeLength = 8

@MainActor @Observable
final class FriendsViewModel {
    /// The search text; set it through `onQueryChange`.
    private(set) var query = ""
    private(set) var state: FriendsUiState = .loading
    private(set) var addFriendState = AddFriendUiState()
    private(set) var refreshing = false
    /// One-off results to tell the person about (Android's `events` channel).
    let events = EventQueue<FriendsEvent>()

    private let friendsRepository: any FriendsRepository
    private let profileRepository: any ProfileRepository
    private let networkMonitor: any NetworkMonitor
    private let chatRepository: any ChatRepository

    private var friends: [Friend]?
    private var requests: [FriendRequest]?
    private var me: UserProfile?
    private var conversations: [ChatConversation]?

    private var lookupTask: Task<Void, Never>?
    private(set) var actionTask: Task<Void, Never>?
    private var actionRunning = false

    init(
        friends: any FriendsRepository,
        profile: any ProfileRepository,
        networkMonitor: any NetworkMonitor,
        chat: any ChatRepository
    ) {
        friendsRepository = friends
        profileRepository = profile
        self.networkMonitor = networkMonitor
        chatRepository = chat
    }

    /// Keeps `state` current until cancelled.
    func start() async {
        let friends = friendsRepository.friends()
        let requests = friendsRepository.requests()
        let me = profileRepository.me()
        let conversations = chatRepository.conversations()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await observe(friends) { self.friends = $0; self.recompute() } }
            group.addTask { await observe(requests) { self.requests = $0; self.recompute() } }
            group.addTask { await observe(me) { self.me = $0; self.recompute() } }
            group.addTask { await observe(conversations) { self.conversations = $0; self.recompute() } }
        }
    }

    func onQueryChange(_ value: String) {
        guard value != query else { return }
        query = value
        recompute()
    }

    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        try? await friendsRepository.refresh()
    }

    // Each action says so, without trying, while offline.

    func acceptRequest(_ requestId: String) {
        act(.accepted) { try await $0.acceptRequest(requestId: requestId) }
    }

    func refuseRequest(_ requestId: String) {
        act(.refused) { try await $0.refuseRequest(requestId: requestId) }
    }

    func cancelRequest(_ requestId: String) {
        act(.cancelled) { try await $0.cancelRequest(requestId: requestId) }
    }

    func undoFriendship(_ userId: String) {
        act(.removed) { try await $0.undoFriendship(userId: userId) }
    }

    func blockUser(_ userId: String) {
        act(.blocked) { try await $0.blockUser(userId: userId) }
    }

    /// Friend codes are user ids, which are case-sensitive.
    nonisolated static func sanitizeFriendCode(_ raw: String) -> String {
        String(raw.filter { $0.isLetter || $0.isNumber }.prefix(friendCodeLength))
    }

    func onFriendCodeChange(_ raw: String) {
        let code = Self.sanitizeFriendCode(raw)
        if code == addFriendState.code { return }
        lookupTask?.cancel()
        addFriendState = AddFriendUiState(code: code)
        if code.count == friendCodeLength { lookUpFriendCode() }
    }

    func lookUpFriendCode() {
        let code = addFriendState.code
        guard code.count == friendCodeLength else { return }
        lookupTask?.cancel()
        // Set before the task runs, as Android's immediate dispatch does: a task cancelled before
        // it starts would otherwise mark a reset sheet as searching.
        addFriendState.lookup = .searching
        addFriendState.requestSent = false
        lookupTask = Task { [friendsRepository, profileRepository] in
            let user = try? await friendsRepository.findByFriendCode(code: code)
            let myId = await Self.first(of: profileRepository.me())?.user.id
            let friends = await Self.first(of: friendsRepository.friends()) ?? []
            let requests = await Self.first(of: friendsRepository.requests()) ?? []
            guard !Task.isCancelled else { return }
            let lookup: FriendLookup
            if let user {
                if user.id == myId {
                    lookup = .myself
                } else if friends.contains(where: { $0.user.id == user.id }) {
                    lookup = .found(user: user, relation: .friends)
                } else if requests.contains(where: { $0.user.id == user.id }) {
                    lookup = .found(user: user, relation: .pending)
                } else {
                    lookup = .found(user: user, relation: .unrelated)
                }
            } else {
                lookup = .notFound
            }
            addFriendState.lookup = lookup
        }
    }

    func sendFriendRequest() {
        guard case let .found(user, relation) = addFriendState.lookup, relation == .unrelated else { return }
        guard networkMonitor.currentIsOnline else {
            events.send(.offline)
            return
        }
        guard !actionRunning else { return }
        actionRunning = true
        actionTask = Task { [friendsRepository] in
            defer { actionRunning = false }
            let sent = (try? await friendsRepository.sendRequest(userId: user.id)) ?? false
            if sent {
                // Only onto the lookup it was sent from: the sheet may have closed or moved on.
                guard case let .found(shown, _) = addFriendState.lookup, shown.id == user.id else { return }
                addFriendState.requestSent = true
                addFriendState.lookup = .found(user: user, relation: .pending)
            } else if !Task.isCancelled {
                events.send(.failed)
            }
        }
    }

    func resetAddFriend() {
        lookupTask?.cancel()
        addFriendState = AddFriendUiState()
    }

    private func act(_ success: FriendsEvent, _ action: @escaping @Sendable (any FriendsRepository) async throws -> Bool) {
        guard networkMonitor.currentIsOnline else {
            events.send(.offline)
            return
        }
        guard !actionRunning else { return }
        actionRunning = true
        actionTask = Task { [friendsRepository] in
            defer { actionRunning = false }
            let done = (try? await action(friendsRepository)) ?? false
            if !Task.isCancelled { events.send(done ? success : .failed) }
        }
    }

    private func recompute() {
        guard let friends, let requests, let me, let conversations else { return }
        state = .success(Self.makeState(
            friends: friends, requests: requests, me: me, conversations: conversations, query: query
        ))
    }

    /// Android's `combine` in `FriendsViewModel.uiState`: filter by name, then put friends you have
    /// unread messages from first, and the ones in a game ahead of the rest of those online.
    nonisolated static func makeState(
        friends: [Friend],
        requests: [FriendRequest],
        me: UserProfile,
        conversations: [ChatConversation],
        query rawQuery: String
    ) -> FriendsSuccess {
        var unread: [String: Int] = [:]
        var lastMessageAt: [String: Int64] = [:]
        for conversation in conversations {
            if conversation.unreadCount > 0 { unread[conversation.friend.id] = conversation.unreadCount }
            lastMessageAt[conversation.friend.id] = conversation.lastMessageAt
        }
        let q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        func matches(_ user: UserSummary) -> Bool { nameMatches(user.displayName, q) }
        func hasUnread(_ friend: Friend) -> Bool { (unread[friend.user.id] ?? 0) > 0 }
        /// Unread first, newest message first among them. Nil when neither is ahead.
        func byUnread(_ a: Friend, _ b: Friend) -> Bool? {
            if hasUnread(a) != hasUnread(b) { return hasUnread(a) }
            guard hasUnread(a) else { return nil }
            let (x, y) = (lastMessageAt[a.user.id] ?? 0, lastMessageAt[b.user.id] ?? 0)
            return x == y ? nil : x > y
        }
        let visibleRequests = requests.filter { matches($0.user) }
        let visibleFriends = friends.filter { matches($0.user) }
        let (onlineFriends, offlineFriends) = visibleFriends.partitioned { $0.presence.isOnline }
        return FriendsSuccess(
            me: me.user,
            myFriendCode: me.friendCode ?? "",
            totalFriends: friends.count,
            received: visibleRequests.filter { $0.direction == .received },
            sent: visibleRequests.filter { $0.direction == .sent },
            online: onlineFriends.stablySorted { a, b in
                if let ahead = byUnread(a, b) { return ahead }
                let (x, y) = (a.presence == .inGame ? 0 : 1, b.presence == .inGame ? 0 : 1)
                return x < y
            },
            // Also friends whose presence is unknown, as when the list comes from the offline copy.
            offline: offlineFriends.stablySorted { a, b in
                if let ahead = byUnread(a, b) { return ahead }
                return a.user.displayName.lowercased() < b.user.displayName.lowercased()
            },
            isFiltering: !q.isEmpty,
            unread: unread
        )
    }

    /// The search filter for one name, `needle` already trimmed: Kotlin's
    /// `contains(needle, ignoreCase = true)`, so case doesn't count but accents do.
    nonisolated static func nameMatches(_ name: String, _ needle: String) -> Bool {
        needle.isEmpty || name.range(of: needle, options: .caseInsensitive) != nil
    }

    private static func first<Value: Sendable>(of stream: AsyncStream<Value>) async -> Value? {
        for await value in stream { return value }
        return nil
    }
}

extension Presence {
    var isOnline: Bool { self == .online || self == .inGame }
}

extension Array {
    func partitioned(_ isFirst: (Element) -> Bool) -> ([Element], [Element]) {
        var first: [Element] = [], second: [Element] = []
        for element in self { if isFirst(element) { first.append(element) } else { second.append(element) } }
        return (first, second)
    }

    /// Kotlin's `sortedWith`: equal elements keep their order.
    func stablySorted(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
        enumerated()
            .sorted { a, b in
                if areInIncreasingOrder(a.element, b.element) { return true }
                if areInIncreasingOrder(b.element, a.element) { return false }
                return a.offset < b.offset
            }
            .map(\.element)
    }
}
