import Foundation
import HydraModel

/// How the app shows things on this device. Android's `DisplayPreferencesRepository`.
public protocol DisplayPreferencesRepository: Sendable {
    /// The current preferences, then every change.
    var preferences: AsyncStream<DisplayPreferences> { get }

    /// The latest `preferences`, for code that needs them synchronously (e.g. at launch).
    var currentPreferences: DisplayPreferences { get }

    func setLibrarySort(_ sort: String)
    func setLibraryView(_ view: String)
    func setShowHiddenAchievementDescriptions(_ show: Bool)
    func setHideCommunityScreenshots(_ hide: Bool)
    /// `at` is in epoch milliseconds.
    func dismissReviewPrompt(at: Int64)
    func setLibraryFavoritesFirst(_ enabled: Bool)
    func setHideClassicsBookmark(_ hide: Bool)
    func setClassicsUseHeroLayout(_ enabled: Bool)
    func setAutoplayTrailers(_ mode: TrailerAutoplay)
    func setLeaderboardScope(_ scope: LeaderboardScope)
    func setUsageAnalytics(_ enabled: Bool)
    func setAppIcon(_ icon: AppIcon)

    /// The souvenir visibility `userId` last acknowledged the notice for, if any.
    func acknowledgedSouvenirNotice(userId: String) -> String?
    func acknowledgeSouvenirNotice(userId: String, visibility: String)
}
