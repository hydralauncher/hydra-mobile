import Foundation
import HydraModel

/// In-memory `FriendsRepository`: accepting a request makes the sender a friend, undoing a
/// friendship or blocking removes them.
public final class FakeFriendsRepository: FriendsRepository {
    private let friendList: ValueBroadcast<[Friend]>
    private let requestList: ValueBroadcast<[FriendRequest]>
    private let directory: [UserSummary]
    private let blocked: ValueBroadcast<[BlockedUser]>?

    /// `directory` is who `findByFriendCode` can find, by the code `FakeData.profile(for:)` gives them.
    private let faults: FakeFaults

    public init(
        friends: [Friend] = FakeData.friends,
        requests: [FriendRequest] = FakeData.friendRequests,
        directory: [UserSummary] = FakeData.users,
        graph: FakeSocialGraph? = nil,
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        // Over a graph, the lists are the graph's and blocking is recorded there too.
        friendList = graph?.friends ?? ValueBroadcast(friends)
        requestList = graph?.requests ?? ValueBroadcast(requests)
        blocked = graph?.blocked
        self.directory = directory
    }

    public func friends() -> AsyncStream<[Friend]> { faults.stream(.friends, friendList.stream()) }
    public var currentFriends: [Friend] { friendList.value }
    public func requests() -> AsyncStream<[FriendRequest]> { faults.stream(.friends, requestList.stream()) }
    public func refreshRequests() async throws { try await faults.check(.friends) }
    public func refresh() async throws { try await faults.check(.friends) }

    public func acceptRequest(requestId: String) async throws -> Bool {
        try await faults.check(.friends)
        // The live API keys a request by the other user's id; the fake data's own ids work too.
        guard let request = requestList.value.first(where: { Self.matches($0, requestId) && $0.direction == .received }) else { return false }
        requestList.update { $0.removeAll { Self.matches($0, requestId) } }
        friendList.update { $0.append(Friend(user: request.user, presence: .offline, currentGame: nil)) }
        return true
    }

    public func refuseRequest(requestId: String) async throws -> Bool { try await faults.check(.friends); return removeRequest(requestId) }
    public func cancelRequest(requestId: String) async throws -> Bool { try await faults.check(.friends); return removeRequest(requestId) }

    public func findByFriendCode(code: String) async throws -> UserSummary? {
        try await faults.check(.friends)
        return directory.first { FakeData.profile(for: $0).friendCode?.caseInsensitiveCompare(code) == .orderedSame }
    }

    public func sendRequest(userId: String) async throws -> Bool {
        try await faults.check(.friends)
        guard let user = directory.first(where: { $0.id == userId }) else { return false }
        requestList.update {
            $0.append(FriendRequest(id: "fr-\(UUID().uuidString.prefix(8))", user: user, direction: .sent, createdAt: FakeData.now))
        }
        return true
    }

    public func undoFriendship(userId: String) async throws -> Bool { try await faults.check(.friends); return removeFriend(userId) }
    public func blockUser(userId: String) async throws -> Bool {
        try await faults.check(.friends)
        guard let blocked else { return removeFriend(userId) }
        guard let user = friendList.value.first(where: { $0.user.id == userId })?.user
            ?? requestList.value.first(where: { $0.user.id == userId })?.user
            ?? directory.first(where: { $0.id == userId })
        else { return false }
        friendList.update { $0.removeAll { $0.user.id == userId } }
        requestList.update { $0.removeAll { $0.user.id == userId } }
        if !blocked.value.contains(where: { $0.user.id == userId }) {
            blocked.update { $0.insert(BlockedUser(user: user, blockedAt: FakeData.now), at: 0) }
        }
        return true
    }

    private func removeRequest(_ id: String) -> Bool {
        guard requestList.value.contains(where: { Self.matches($0, id) }) else { return false }
        requestList.update { $0.removeAll { Self.matches($0, id) } }
        return true
    }

    private static func matches(_ request: FriendRequest, _ id: String) -> Bool {
        request.id == id || request.user.id == id
    }

    private func removeFriend(_ userId: String) -> Bool {
        guard friendList.value.contains(where: { $0.user.id == userId }) else { return false }
        friendList.update { $0.removeAll { $0.user.id == userId } }
        return true
    }
}
