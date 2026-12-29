import Foundation
import HydraModel

/// In-memory `SettingsRepository`. Each setter updates what `settings()` emits.
public final class FakeSettingsRepository: SettingsRepository {
    private let state: ValueBroadcast<UserSettings>
    private let blocked: ValueBroadcast<[BlockedUser]>

    private let faults: FakeFaults

    public init(
        settings: UserSettings = UserSettings(
            profileVisibility: .public, appVersion: "1.0.0",
            cloud: CloudSubscription(expiresAt: FakeData.now + 60 * FakeData.day, active: true, renewing: true),
            souvenirsVisibility: .friendsOnly, screenshotsVisibility: .public, screenshotCommentsPolicy: .everyone,
            allowCloudGifts: true, username: "player.one", email: "player@example.com"
        ),
        blockedUsers: [BlockedUser] = FakeData.blockedUsers,
        graph: FakeSocialGraph? = nil,
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        state = ValueBroadcast(settings)
        blocked = graph?.blocked ?? ValueBroadcast(blockedUsers)
    }

    public func settings() -> AsyncStream<UserSettings> { faults.stream(.settings, state.stream()) }
    public var showsAdultGames: AsyncStream<Bool?> { state.stream { _ in false } }
    public var currentShowsAdultGames: Bool? { false }
    public func refreshAccount() async throws { try await faults.check(.settings) }

    public func setProfileVisibility(visibility: ProfileVisibility) async throws -> Bool {
        try await faults.check(.settings)
        state.update { $0.profileVisibility = visibility }
        return true
    }

    public func setSouvenirsVisibility(visibility: ProfileVisibility) async throws -> Bool {
        try await faults.check(.settings)
        state.update { $0.souvenirsVisibility = visibility }
        return true
    }

    public func setScreenshotsVisibility(visibility: ProfileVisibility) async throws -> Bool {
        try await faults.check(.settings)
        state.update { $0.screenshotsVisibility = visibility }
        return true
    }

    public func setScreenshotCommentsPolicy(policy: CommentsPolicy) async throws -> Bool {
        try await faults.check(.settings)
        state.update { $0.screenshotCommentsPolicy = policy }
        return true
    }

    public func setAllowCloudGifts(allow: Bool) async throws -> Bool {
        try await faults.check(.settings)
        state.update { $0.allowCloudGifts = allow }
        return true
    }

    public func blockedUsers() async throws -> [BlockedUser] { try await faults.check(.settings); return blocked.value }

    public func unblock(userId: String) async throws -> Bool {
        try await faults.check(.settings)
        guard blocked.value.contains(where: { $0.user.id == userId }) else { return false }
        blocked.update { $0.removeAll { $0.user.id == userId } }
        return true
    }
}
