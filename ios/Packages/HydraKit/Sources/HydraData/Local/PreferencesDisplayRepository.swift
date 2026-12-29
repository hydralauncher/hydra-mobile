import Foundation
import HydraModel

/// Display preferences in the `hydra_display` preferences. Android's `PreferencesDisplayRepository`.
public final class PreferencesDisplayRepository: DisplayPreferencesRepository {
    private enum Key {
        static let librarySort = "hydra_display.library_sort"
        static let libraryView = "hydra_display.library_view"
        static let hiddenAchievements = "hydra_display.show_hidden_achievement_descriptions"
        static let hideCommunity = "hydra_display.hide_community_screenshots"
        static let reviewPrompt = "hydra_display.review_prompt_dismissed_at"
        static let favoritesFirst = "hydra_display.library_favorites_first"
        static let hideClassicsBookmark = "hydra_display.hide_classics_bookmark"
        static let classicsHeroLayout = "hydra_display.classics_use_hero_layout"
        static let autoplayTrailers = "hydra_display.autoplay_trailers_mode"
        static let leaderboardScope = "hydra_display.leaderboard_scope"
        static let usageAnalytics = "hydra_display.usage_analytics"
        static let appIcon = "hydra_display.app_icon"
        static let souvenirNotice = "hydra_display.souvenir_visibility_acknowledged:"
    }

    private let store: any KeyValueStore
    private let state: ValueBroadcast<DisplayPreferences>

    public init(store: any KeyValueStore) {
        self.store = store
        state = ValueBroadcast(Self.read(store))
    }

    public var preferences: AsyncStream<DisplayPreferences> { state.stream() }

    public var currentPreferences: DisplayPreferences { state.value }

    public func setLibrarySort(_ sort: String) { update { $0.librarySort = sort } }

    public func setLibraryView(_ view: String) { update { $0.libraryView = view } }

    public func setShowHiddenAchievementDescriptions(_ show: Bool) { update { $0.showHiddenAchievementDescriptions = show } }

    public func setHideCommunityScreenshots(_ hide: Bool) { update { $0.hideCommunityScreenshots = hide } }

    public func dismissReviewPrompt(at: Int64) { update { $0.reviewPromptDismissedAt = at } }

    public func setLibraryFavoritesFirst(_ enabled: Bool) { update { $0.libraryFavoritesFirst = enabled } }

    public func setHideClassicsBookmark(_ hide: Bool) { update { $0.hideClassicsBookmark = hide } }

    public func setClassicsUseHeroLayout(_ enabled: Bool) { update { $0.classicsUseHeroLayout = enabled } }

    public func setAutoplayTrailers(_ mode: TrailerAutoplay) { update { $0.autoplayTrailers = mode } }


    public func setLeaderboardScope(_ scope: LeaderboardScope) { update { $0.leaderboardScope = scope } }

    public func setUsageAnalytics(_ enabled: Bool) { update { $0.usageAnalytics = enabled } }

    public func setAppIcon(_ icon: AppIcon) { update { $0.appIcon = icon } }

    public func acknowledgedSouvenirNotice(userId: String) -> String? {
        store.string(forKey: Key.souvenirNotice + userId)
    }

    public func acknowledgeSouvenirNotice(userId: String, visibility: String) {
        store.set(visibility, forKey: Key.souvenirNotice + userId)
    }

    private static func read(_ store: any KeyValueStore) -> DisplayPreferences {
        DisplayPreferences(
            librarySort: store.string(forKey: Key.librarySort),
            libraryView: store.string(forKey: Key.libraryView),
            showHiddenAchievementDescriptions: store.bool(forKey: Key.hiddenAchievements) ?? false,
            hideCommunityScreenshots: store.bool(forKey: Key.hideCommunity) ?? false,
            reviewPromptDismissedAt: store.int64(forKey: Key.reviewPrompt) ?? 0,
            libraryFavoritesFirst: store.bool(forKey: Key.favoritesFirst) ?? true,
            hideClassicsBookmark: store.bool(forKey: Key.hideClassicsBookmark) ?? false,
            classicsUseHeroLayout: store.bool(forKey: Key.classicsHeroLayout) ?? false,
            autoplayTrailers: store.string(forKey: Key.autoplayTrailers).flatMap(TrailerAutoplay.init) ?? .wifiOnly,
            leaderboardScope: store.string(forKey: Key.leaderboardScope).flatMap(LeaderboardScope.init) ?? .global,
            usageAnalytics: store.bool(forKey: Key.usageAnalytics) ?? true,
            appIcon: store.string(forKey: Key.appIcon).flatMap(AppIcon.init) ?? .default
        )
    }

    /// Changes the preferences and writes all of them back, under one lock so the stored copy
    /// always matches the published one.
    private func update(_ transform: (inout DisplayPreferences) -> Void) {
        state.update { preferences in
            transform(&preferences)
            store.set(preferences.librarySort, forKey: Key.librarySort)
            store.set(preferences.libraryView, forKey: Key.libraryView)
            store.set(preferences.showHiddenAchievementDescriptions, forKey: Key.hiddenAchievements)
            store.set(preferences.hideCommunityScreenshots, forKey: Key.hideCommunity)
            store.set(preferences.reviewPromptDismissedAt, forKey: Key.reviewPrompt)
            store.set(preferences.libraryFavoritesFirst, forKey: Key.favoritesFirst)
            store.set(preferences.hideClassicsBookmark, forKey: Key.hideClassicsBookmark)
            store.set(preferences.classicsUseHeroLayout, forKey: Key.classicsHeroLayout)
            store.set(preferences.autoplayTrailers.rawValue, forKey: Key.autoplayTrailers)
            store.set(preferences.leaderboardScope.rawValue, forKey: Key.leaderboardScope)
            store.set(preferences.usageAnalytics, forKey: Key.usageAnalytics)
            store.set(preferences.appIcon.rawValue, forKey: Key.appIcon)
        }
    }
}
