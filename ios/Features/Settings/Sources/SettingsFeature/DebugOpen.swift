#if DEBUG
import Foundation
import HydraData
import HydraModel
import HydraUI

/// `-HydraOpen settings.<state>` for the load states the fakes never reach: the settings never
/// arrive (`settings.loading`), or the blocked list hangs, fails or is empty
/// (`settings.blockedLoading`, `settings.blockedFailed`, `settings.blockedEmpty`).
struct DebugSettingsRepository: SettingsRepository {
    enum Mode: String {
        case loading = "settings.loading"
        case blockedLoading = "settings.blockedLoading"
        case blockedFailed = "settings.blockedFailed"
        case blockedEmpty = "settings.blockedEmpty"
    }

    let inner: any SettingsRepository
    let mode: Mode

    static func wrap(_ inner: any SettingsRepository) -> any SettingsRepository {
        guard let mode = DebugOpen.first(Mode.self) else { return inner }
        return DebugSettingsRepository(inner: inner, mode: mode)
    }

    func settings() -> AsyncStream<UserSettings> {
        guard mode == .loading else { return inner.settings() }
        return AsyncStream {
            try? await Task.sleep(for: .seconds(86_400))
            return nil
        }
    }

    func blockedUsers() async throws -> [BlockedUser] {
        switch mode {
        case .blockedLoading:
            try await Task.sleep(for: .seconds(86_400))
            return []
        case .blockedFailed: throw URLError(.notConnectedToInternet)
        case .blockedEmpty: return []
        case .loading: return try await inner.blockedUsers()
        }
    }

    var showsAdultGames: AsyncStream<Bool?> { inner.showsAdultGames }
    var currentShowsAdultGames: Bool? { inner.currentShowsAdultGames }
    func refreshAccount() async throws { try await inner.refreshAccount() }
    func setProfileVisibility(visibility: ProfileVisibility) async throws -> Bool { try await inner.setProfileVisibility(visibility: visibility) }
    func setSouvenirsVisibility(visibility: ProfileVisibility) async throws -> Bool { try await inner.setSouvenirsVisibility(visibility: visibility) }
    func setScreenshotsVisibility(visibility: ProfileVisibility) async throws -> Bool {
        try await inner.setScreenshotsVisibility(visibility: visibility)
    }
    func setScreenshotCommentsPolicy(policy: CommentsPolicy) async throws -> Bool { try await inner.setScreenshotCommentsPolicy(policy: policy) }
    func setAllowCloudGifts(allow: Bool) async throws -> Bool { try await inner.setAllowCloudGifts(allow: allow) }
    func unblock(userId: String) async throws -> Bool { try await inner.unblock(userId: userId) }
}
#endif
