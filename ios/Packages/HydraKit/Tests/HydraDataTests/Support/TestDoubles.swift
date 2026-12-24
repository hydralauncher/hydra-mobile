import Foundation
import HydraModel
import HydraNetwork
import Synchronization
@testable import HydraData

// Port of Android's `TestDoubles.kt`. See `StubServer.swift` for the HTTP harness.

/// A session that is signed in or out until the test says otherwise (`state.send(_:)`).
final class TestSession: SessionRepository {
    let state: ValueBroadcast<Bool>

    init(signedIn: Bool) {
        state = ValueBroadcast(signedIn)
    }

    var signedIn: AsyncStream<Bool> { state.stream() }
    var currentSignedIn: Bool { state.value }
    var restored: AsyncStream<Bool> { .just(true) }
    func signInURL(language: String) -> URL { URL(string: "https://auth.example")! }
    func accountUpdateURL(page: AccountPage, language: String) async -> URL? { nil }
    func isAccountUpdatedCallback(_ url: String) -> Bool { false }
    func isSignInHost(_ host: String) -> Bool { false }
    func isAuthCallback(_ url: String) -> Bool { false }
    func completeSignIn(callbackURL: String) async -> Bool { false }
    func signOut() async { state.send(false) }
}

/// A device that is online, or not, until the test says otherwise (`online.send(_:)`).
final class TestNetwork: NetworkMonitor {
    let online: ValueBroadcast<Bool>

    init(online: Bool = true) {
        self.online = ValueBroadcast(online)
    }

    var isOnline: AsyncStream<Bool> { online.stream() }
    var currentIsOnline: Bool { online.value }
    func isUnmetered() -> Bool { true }
    var unmetered: AsyncStream<Bool> { .just(true) }
}

/// An empty offline store of its own, in a temporary directory.
func testOfflineStore(maxBrowseBytes: Int64 = .max) -> (store: OfflineStore, root: URL) {
    let root = FileManager.default.temporaryDirectory.appending(path: "offline-\(UUID().uuidString)", directoryHint: .isDirectory)
    let store = OfflineStore(
        accountDirectory: root.appending(path: "account", directoryHint: .isDirectory),
        browseDirectory: root.appending(path: "browse", directoryHint: .isDirectory),
        maxBrowseBytes: maxBrowseBytes
    )
    return (store, root)
}

/// A session store that lasts as long as the test.
final class InMemorySessionStore: SessionStore {
    private let state: Mutex<AuthSession?>

    init(_ saved: AuthSession? = nil) {
        state = Mutex(saved)
    }

    var saved: AuthSession? {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }

    func read() -> AuthSession? { saved }
    func write(_ session: AuthSession) throws { saved = session }
    func clear() throws { saved = nil }
}

/// Counts resets; always completed.
final class FakeOnboarding: OnboardingRepository {
    private let resetCount = Mutex(0)
    private let state = ValueBroadcast(true)

    var resets: Int { resetCount.withLock { $0 } }
    var completed: AsyncStream<Bool> { state.stream() }
    func complete() async { state.send(true) }
    func reset() async {
        resetCount.withLock { $0 += 1 }
        state.send(false)
    }
}

/// A client on a device with no connection: every request fails with `notConnectedToInternet`.
func unreachableClient(tokens: (any AuthTokenProvider)? = nil) -> HTTPClient {
    let session = StubURLProtocol.session { _ in throw URLError(.notConnectedToInternet) }
    return HTTPClient(environment: .staging, session: session, tokens: tokens)
}

struct TimedOut: Error {}

/// Polls `check` until it returns a value, for work the code under test starts in the background.
func eventually<T>(timeout: Duration = .seconds(5), _ check: () async throws -> T?) async throws -> T {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if let value = try await check() { return value }
        try await Task.sleep(for: .milliseconds(10))
    }
    throw TimedOut()
}

/// Polls until `condition` holds.
func waitUntil(timeout: Duration = .seconds(5), _ condition: () async throws -> Bool) async throws {
    _ = try await eventually(timeout: timeout) { try await condition() ? true : nil }
}

func base64(_ json: String) -> String {
    Data(json.utf8).base64EncodedString()
}

/// A library with nothing in it where every edit is refused.
struct EmptyLibrary: LibraryRepository {
    func games() -> AsyncStream<[LibraryGame]> { .just([]) }
    func collections() -> AsyncStream<[GameCollection]> { .just([]) }
    func isInLibrary(gameId: String) -> AsyncStream<Bool> { .just(false) }
    func addToLibrary(game: Game) async throws -> Bool { true }
    func removeFromLibrary(gameId: String) async throws -> Bool { false }
    func beginRemove(gameId: String) -> (any PendingRemoval)? { nil }
    func toggleFavorite(gameId: String) async throws -> Bool { false }
    func createCollection(name: String) async throws -> CollectionResult { .failed }
    func renameCollection(collectionId: String, name: String) async throws -> CollectionResult { .failed }
    func deleteCollection(collectionId: String) async throws -> Bool { false }
    func setCollections(gameId: String, collectionIds: Set<String>) async throws -> Bool { false }
    func setCollectionOrder(collectionId: String, gameIds: [String]) async throws -> Bool { false }
    func setPinned(gameId: String, pinned: Bool) async throws -> Bool { false }
    func setHiddenFromOthers(gameId: String, hidden: Bool) async throws -> Bool { false }
    func moveToHiddenGames(gameId: String) async throws -> Bool { false }
    func hiddenGames() async throws -> [LibraryGame] { [] }
    func restoreFromHiddenGames(game: LibraryGame) async throws -> Bool { false }
    func updatePlaytime(gameId: String, hydraMinutes: Int) async throws -> Bool { false }
    func resetPlaytime(gameId: String) async throws -> Bool { false }
    func resetAchievements(gameId: String) async throws -> Bool { false }
    func artworkOptions(gameId: String, kind: ArtworkKind) async throws -> [ArtworkOption]? { nil }
    func setArtwork(gameId: String, kind: ArtworkKind, option: ArtworkOption) async throws -> Bool { false }
    func uploadArtwork(gameId: String, kind: ArtworkKind, bytes: Data, mimeType: String) async throws -> Bool { false }
    func resetArtwork(gameId: String, kind: ArtworkKind) async throws -> Bool { false }
    func sync() async throws -> Bool { false }
}

/// A fixed set of friends and requests where every action but `acceptRequest`, `refuseRequest`
/// and `findByFriendCode` succeeds, like Android's `FixedFriends`.
struct FixedFriends: FriendsRepository {
    var friendList: [Friend] = []
    var requestList: [FriendRequest] = []

    init(friends: [Friend] = [], requests: [FriendRequest] = []) {
        friendList = friends
        requestList = requests
    }

    func friends() -> AsyncStream<[Friend]> { .just(friendList) }
    func requests() -> AsyncStream<[FriendRequest]> { .just(requestList) }
    func refreshRequests() async throws {}
    func refresh() async throws {}
    func acceptRequest(requestId: String) async throws -> Bool { false }
    func refuseRequest(requestId: String) async throws -> Bool { false }
    func cancelRequest(requestId: String) async throws -> Bool { true }
    func findByFriendCode(code: String) async throws -> UserSummary? { nil }
    func sendRequest(userId: String) async throws -> Bool { true }
    func undoFriendship(userId: String) async throws -> Bool { true }
    func blockUser(userId: String) async throws -> Bool { true }
}

extension AsyncStream where Element: Sendable {
    /// A stream that yields `value` and never finishes, like a `StateFlow` that never changes.
    static func just(_ value: Element) -> AsyncStream<Element> {
        AsyncStream { continuation in continuation.yield(value) }
    }
}
