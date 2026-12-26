import Foundation
import Observation
import HydraData
import HydraModel

/// Android's `ProfileFriendsUiState`.
struct ProfileFriendsUiState: Equatable {
    var friends: [Friend] = []
    var total = 0
    var loading = true
    var failed = false
}

/// Android's `ProfileFriendsEvent`.
enum ProfileFriendsEvent: Sendable {
    case requestSent, requestFailed

    var message: String {
        switch self {
        case .requestSent: String(localized: "Friend request sent", bundle: #bundle)
        case .requestFailed: String(localized: "That didn't go through. Try again.", bundle: #bundle)
        }
    }
}

extension Array where Element == Friend {
    /// The friends whose name contains `query`, ignoring case and surrounding spaces.
    func matching(_ query: String) -> [Friend] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if needle.isEmpty { return self }
        return filter { $0.user.displayName.range(of: needle, options: .caseInsensitive) != nil }
    }
}

/// Android's `ProfileFriendsViewModel`: everyone on someone's friend list, every page of it, and
/// a friend request to whoever you don't know yet.
@MainActor @Observable
final class ProfileFriendsViewModel {
    static let pageSize = 50

    let ownerName: String
    private(set) var state: ProfileFriendsUiState
    /// Feedback not shown yet; the screen takes it with `takeEvents()`.
    private(set) var events: [ProfileFriendsEvent] = []

    /// Each nil until its stream has answered: Android's `combine` waits for all of them.
    private var selfId: String?
    private var friendIds: Set<String>?
    private var requestIds: Set<String>?
    private var sending: Set<String> = []
    private var listsLoaded = false

    @ObservationIgnored private let userId: String
    @ObservationIgnored private let profileRepository: any ProfileRepository
    @ObservationIgnored private let friendsRepository: any FriendsRepository
    @ObservationIgnored private var loadRunning = false
    @ObservationIgnored private var started = false

    init(userId: String, displayName: String, total: Int, profile: any ProfileRepository, friends: any FriendsRepository) {
        self.userId = userId
        ownerName = displayName
        state = ProfileFriendsUiState(total: total)
        profileRepository = profile
        friendsRepository = friends
    }

    /// Who you can't send a request to (yourself, your friends, anyone with a request either way,
    /// requests on their way); nil until your lists have loaded.
    var unaddable: Set<String>? {
        guard listsLoaded, let selfId, let friendIds, let requestIds else { return nil }
        return Set([selfId]).union(friendIds).union(requestIds).union(sending)
    }

    func start() async {
        if !started {
            started = true
            load()
            Task {
                do {
                    try await self.friendsRepository.refresh()
                } catch is CancellationError {
                    return
                } catch {}
                self.listsLoaded = true
            }
        }
        await withDiscardingTaskGroup { group in
            group.addTask { await self.observeMe() }
            group.addTask { await self.observeFriends() }
            group.addTask { await self.observeRequests() }
        }
    }

    func load() {
        if loadRunning { return }
        loadRunning = true
        state.loading = true
        state.failed = false
        Task {
            defer { self.loadRunning = false }
            var skip: Int? = self.state.friends.count
            while let current = skip {
                let page: FriendPage
                do {
                    page = try await self.profileRepository.friendPage(userId: self.userId, skip: current, take: Self.pageSize)
                } catch {
                    guard !(error is CancellationError) else { return }
                    self.state.loading = false
                    self.state.failed = true
                    return
                }
                self.state.friends = (self.state.friends + page.friends).distinct(by: \.user.id)
                self.state.total = page.total
                skip = page.nextSkip
            }
            self.state.loading = false
        }
    }

    func sendRequest(_ friend: Friend) {
        let id = friend.user.id
        guard let unaddable, !unaddable.contains(id) else { return }
        sending.insert(id)
        Task {
            let sent = (try? await self.friendsRepository.sendRequest(userId: id)) ?? false
            if !sent { self.sending.remove(id) }
            self.events.append(sent ? .requestSent : .requestFailed)
        }
    }

    /// Takes the feedback not shown yet.
    func takeEvents() -> [ProfileFriendsEvent] {
        defer { events = [] }
        return events
    }

    private func observeMe() async {
        for await profile in profileRepository.me() where profile.user.id != ProfileRepositoryConstants.selfId {
            selfId = profile.user.id
        }
    }

    private func observeFriends() async {
        for await friends in friendsRepository.friends() { friendIds = Set(friends.map(\.user.id)) }
    }

    private func observeRequests() async {
        for await requests in friendsRepository.requests() { requestIds = Set(requests.map(\.user.id)) }
    }
}
