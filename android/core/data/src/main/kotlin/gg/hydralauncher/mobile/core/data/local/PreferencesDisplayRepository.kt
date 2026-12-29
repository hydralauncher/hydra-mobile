package gg.hydralauncher.mobile.core.data.local

import android.content.Context
import android.content.SharedPreferences
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.model.AppIcon
import gg.hydralauncher.mobile.core.model.DisplayPreferences
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.TrailerAutoplay
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.updateAndGet

@Singleton
internal class PreferencesDisplayRepository @Inject constructor(
    @ApplicationContext context: Context,
) : DisplayPreferencesRepository {

    private val prefs: SharedPreferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val state = MutableStateFlow(read())

    override val preferences: StateFlow<DisplayPreferences> = state.asStateFlow()

    override fun setLibrarySort(sort: String) = update { it.copy(librarySort = sort) }

    override fun setLibraryView(view: String) = update { it.copy(libraryView = view) }

    override fun setShowHiddenAchievementDescriptions(show: Boolean) = update { it.copy(showHiddenAchievementDescriptions = show) }

    override fun setHideCommunityScreenshots(hide: Boolean) = update { it.copy(hideCommunityScreenshots = hide) }

    override fun dismissReviewPrompt(at: Long) = update { it.copy(reviewPromptDismissedAt = at) }

    override fun setLibraryFavoritesFirst(enabled: Boolean) = update { it.copy(libraryFavoritesFirst = enabled) }

    override fun setHideClassicsBookmark(hide: Boolean) = update { it.copy(hideClassicsBookmark = hide) }

    override fun setClassicsUseHeroLayout(enabled: Boolean) = update { it.copy(classicsUseHeroLayout = enabled) }

    override fun setAutoplayTrailers(mode: TrailerAutoplay) = update { it.copy(autoplayTrailers = mode) }

    override fun setLeaderboardScope(scope: LeaderboardScope) = update { it.copy(leaderboardScope = scope) }

    override fun setUsageAnalytics(enabled: Boolean) = update { it.copy(usageAnalytics = enabled) }

    override fun setAppIcon(icon: AppIcon) = update { it.copy(appIcon = icon) }

    override fun acknowledgedSouvenirNotice(userId: String): String? = prefs.getString(KEY_SOUVENIR_NOTICE + userId, null)

    override fun acknowledgeSouvenirNotice(userId: String, visibility: String) {
        prefs.edit().putString(KEY_SOUVENIR_NOTICE + userId, visibility).apply()
    }

    private fun read() = DisplayPreferences(
        librarySort = prefs.getString(KEY_LIBRARY_SORT, null),
        libraryView = prefs.getString(KEY_LIBRARY_VIEW, null),
        showHiddenAchievementDescriptions = prefs.getBoolean(KEY_HIDDEN_ACHIEVEMENTS, false),
        hideCommunityScreenshots = prefs.getBoolean(KEY_HIDE_COMMUNITY, false),
        reviewPromptDismissedAt = prefs.getLong(KEY_REVIEW_PROMPT, 0L),
        libraryFavoritesFirst = prefs.getBoolean(KEY_FAVORITES_FIRST, true),
        hideClassicsBookmark = prefs.getBoolean(KEY_HIDE_CLASSICS_BOOKMARK, false),
        classicsUseHeroLayout = prefs.getBoolean(KEY_CLASSICS_HERO_LAYOUT, false),
        autoplayTrailers = TrailerAutoplay.entries.firstOrNull { it.name == prefs.getString(KEY_AUTOPLAY_TRAILERS, null) } ?: TrailerAutoplay.WifiOnly,
        leaderboardScope = LeaderboardScope.entries.firstOrNull { it.name == prefs.getString(KEY_LEADERBOARD_SCOPE, null) } ?: LeaderboardScope.Global,
        usageAnalytics = prefs.getBoolean(KEY_USAGE_ANALYTICS, true),
        appIcon = AppIcon.entries.firstOrNull { it.name == prefs.getString(KEY_APP_ICON, null) } ?: AppIcon.Default,
    )

    private fun update(transform: (DisplayPreferences) -> DisplayPreferences) {
        val next = state.updateAndGet(transform)
        prefs.edit()
            .putString(KEY_LIBRARY_SORT, next.librarySort)
            .putString(KEY_LIBRARY_VIEW, next.libraryView)
            .putBoolean(KEY_HIDDEN_ACHIEVEMENTS, next.showHiddenAchievementDescriptions)
            .putBoolean(KEY_HIDE_COMMUNITY, next.hideCommunityScreenshots)
            .putLong(KEY_REVIEW_PROMPT, next.reviewPromptDismissedAt)
            .putBoolean(KEY_FAVORITES_FIRST, next.libraryFavoritesFirst)
            .putBoolean(KEY_HIDE_CLASSICS_BOOKMARK, next.hideClassicsBookmark)
            .putBoolean(KEY_CLASSICS_HERO_LAYOUT, next.classicsUseHeroLayout)
            .putString(KEY_AUTOPLAY_TRAILERS, next.autoplayTrailers.name)
            .putString(KEY_LEADERBOARD_SCOPE, next.leaderboardScope.name)
            .putBoolean(KEY_USAGE_ANALYTICS, next.usageAnalytics)
            .putString(KEY_APP_ICON, next.appIcon.name)
            .apply()
    }

    private companion object {
        const val PREFS = "hydra_display"
        const val KEY_LIBRARY_SORT = "library_sort"
        const val KEY_LIBRARY_VIEW = "library_view"
        const val KEY_HIDDEN_ACHIEVEMENTS = "show_hidden_achievement_descriptions"
        const val KEY_HIDE_COMMUNITY = "hide_community_screenshots"
        const val KEY_REVIEW_PROMPT = "review_prompt_dismissed_at"
        const val KEY_FAVORITES_FIRST = "library_favorites_first"
        const val KEY_HIDE_CLASSICS_BOOKMARK = "hide_classics_bookmark"
        const val KEY_CLASSICS_HERO_LAYOUT = "classics_use_hero_layout"
        const val KEY_AUTOPLAY_TRAILERS = "autoplay_trailers_mode"
        const val KEY_LEADERBOARD_SCOPE = "leaderboard_scope"
        const val KEY_USAGE_ANALYTICS = "usage_analytics"
        const val KEY_APP_ICON = "app_icon"
        const val KEY_SOUVENIR_NOTICE = "souvenir_visibility_acknowledged:"
    }
}
