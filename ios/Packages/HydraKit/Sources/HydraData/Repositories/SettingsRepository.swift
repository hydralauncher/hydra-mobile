import Foundation
import HydraModel

/// Account settings and blocked users. Port of Android's `SettingsRepository` in
/// core/data/.../repository/Repositories.kt.
public protocol SettingsRepository: Sendable {
    /// Kotlin's `settings: Flow`; replays the current settings.
    func settings() -> AsyncStream<UserSettings>
    var showsAdultGames: AsyncStream<Bool?> { get }
    var currentShowsAdultGames: Bool? { get }
    func refreshAccount() async throws
    func setProfileVisibility(visibility: ProfileVisibility) async throws -> Bool
    func setSouvenirsVisibility(visibility: ProfileVisibility) async throws -> Bool
    func setScreenshotsVisibility(visibility: ProfileVisibility) async throws -> Bool
    func setScreenshotCommentsPolicy(policy: CommentsPolicy) async throws -> Bool
    func setAllowCloudGifts(allow: Bool) async throws -> Bool
    func blockedUsers() async throws -> [BlockedUser]
    func unblock(userId: String) async throws -> Bool
}
