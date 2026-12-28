import Foundation
import HydraModel

/// The signed-in user's friends and requests; empty when signed out.
///
/// Port of Android's `FriendsRepository` in core/data/.../repository/Repositories.kt.
public protocol FriendsRepository: Sendable {
    /// Kotlin's `friends: Flow`; replays the current list.
    func friends() -> AsyncStream<[Friend]>
    var currentFriends: [Friend] { get }
    /// Kotlin's `requests: Flow`; replays the current list.
    func requests() -> AsyncStream<[FriendRequest]>
    func refreshRequests() async throws
    func refresh() async throws
    func acceptRequest(requestId: String) async throws -> Bool
    func refuseRequest(requestId: String) async throws -> Bool
    func cancelRequest(requestId: String) async throws -> Bool
    /// Looks a user up by friend code; nil when the code matches nobody.
    func findByFriendCode(code: String) async throws -> UserSummary?
    func sendRequest(userId: String) async throws -> Bool
    func undoFriendship(userId: String) async throws -> Bool
    func blockUser(userId: String) async throws -> Bool
}
