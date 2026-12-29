import Foundation
import HydraModel
import HydraNetwork

/// Profile visibility and Hydra Cloud from your account.
///
/// Port of Android's `NetworkSettingsRepository`. `appVersion` is what Android reads from the
/// package manager: pass the bundle's `CFBundleShortVersionString`.
public final class NetworkSettingsRepository: SettingsRepository {
    private let api: HydraAPI
    private let account: AccountRepository
    private let featureFlags: FeatureFlags
    private let appVersion: String

    public init(api: HydraAPI, account: AccountRepository, featureFlags: FeatureFlags, appVersion: String) {
        self.api = api
        self.account = account
        self.featureFlags = featureFlags
        self.appVersion = appVersion
    }

    public func settings() -> AsyncStream<UserSettings> {
        let appVersion = appVersion
        return StreamCombiner.latest(account.me, featureFlags.enabled) { me, enabled in
            let screenshots = enabled.contains(FeatureFlags.screenshots)
            return UserSettings(
                profileVisibility: visibilityOf(me?.profileVisibility),
                appVersion: appVersion,
                cloud: me?.cloudSubscription(),
                souvenirsVisibility: me?.souvenirsVisibility.map(visibilityOf),
                screenshotsVisibility: screenshots ? me?.screenshotsVisibility.map(visibilityOf) : nil,
                screenshotCommentsPolicy: screenshots && enabled.contains(FeatureFlags.screenshotComments)
                    ? me?.screenshotCommentsPolicy.flatMap(commentsPolicyOf)
                    : nil,
                allowCloudGifts: me?.allowCloudGifts ?? true,
                username: me?.username.nonBlank,
                email: me?.email.nonBlank
            )
        }
    }

    public var showsAdultGames: AsyncStream<Bool?> { account.showsAdultGames }

    public var currentShowsAdultGames: Bool? { account.currentShowsAdultGames }

    public func refreshAccount() async throws {
        try await account.refresh()
    }

    public func setProfileVisibility(visibility: ProfileVisibility) async throws -> Bool {
        guard let previous = account.currentMe?.profileVisibility else { return false }
        return try await save(UpdateProfileRequestDTO(profileVisibility: visibility.apiValue)) { me, saved in
            me.editing(profileVisibility: .some(saved ? visibility.apiValue : previous))
        }
    }

    public func setSouvenirsVisibility(visibility: ProfileVisibility) async throws -> Bool {
        let previous = account.currentMe?.souvenirsVisibility
        return try await save(UpdateProfileRequestDTO(souvenirsVisibility: visibility.apiValue)) { me, saved in
            me.editing(souvenirsVisibility: .some(saved ? visibility.apiValue : previous))
        }
    }

    public func setScreenshotsVisibility(visibility: ProfileVisibility) async throws -> Bool {
        let previous = account.currentMe?.screenshotsVisibility
        return try await save(UpdateProfileRequestDTO(screenshotsVisibility: visibility.apiValue)) { me, saved in
            me.editing(screenshotsVisibility: .some(saved ? visibility.apiValue : previous))
        }
    }

    public func setScreenshotCommentsPolicy(policy: CommentsPolicy) async throws -> Bool {
        let previous = account.currentMe?.screenshotCommentsPolicy
        return try await save(UpdateProfileRequestDTO(screenshotCommentsPolicy: policy.apiValue)) { me, saved in
            me.editing(screenshotCommentsPolicy: .some(saved ? policy.apiValue : previous))
        }
    }

    public func setAllowCloudGifts(allow: Bool) async throws -> Bool {
        let previous = account.currentMe?.allowCloudGifts
        return try await save(UpdateProfileRequestDTO(allowCloudGifts: allow)) { me, saved in
            me.editing(allowCloudGifts: .some(saved ? allow : previous))
        }
    }

    public func blockedUsers() async throws -> [BlockedUser] {
        var blocked: [BlockedUser] = []
        var page: BlocksPageDTO
        repeat {
            page = try await api.blocks(take: Self.blocksPageSize, skip: blocked.count)
            blocked += (page.blocks ?? []).map {
                BlockedUser(
                    user: UserSummary(id: $0.id, displayName: $0.displayName, avatarUrl: $0.profileImageUrl, isCloudSubscriber: false),
                    blockedAt: $0.createdAt.map(parseInstant) ?? 0
                )
            }
        } while !(page.blocks ?? []).isEmpty && blocked.count < (page.totalBlocks ?? 0)
        // Kotlin's sortedByDescending is stable.
        return blocked.enumerated()
            .sorted { $0.element.blockedAt != $1.element.blockedAt ? $0.element.blockedAt > $1.element.blockedAt : $0.offset < $1.offset }
            .map(\.element)
    }

    public func unblock(userId: String) async throws -> Bool {
        try await attempt { try await api.unblockUser(userId: userId) } != nil
    }

    /// Shows the edit at once and puts the account back if the API refuses it.
    private func save(_ request: UpdateProfileRequestDTO, apply: (_ me: MeDTO, _ saved: Bool) -> MeDTO) async throws -> Bool {
        if account.currentMe == nil { return false }
        account.update { apply($0, true) }
        let saved = try await attempt { try await api.updateProfile(request: request) } != nil
        if !saved { account.update { apply($0, false) } }
        return saved
    }

    private static let blocksPageSize = 100
}
