package gg.hydralauncher.mobile.feature.settings

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.ScreenshotsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.AccountPage
import gg.hydralauncher.mobile.core.model.AppIcon
import gg.hydralauncher.mobile.core.model.AppIconRequirement
import gg.hydralauncher.mobile.core.model.CommentsPolicy
import gg.hydralauncher.mobile.core.model.DisplayPreferences
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.TrailerAutoplay
import gg.hydralauncher.mobile.core.model.UserSettings
import gg.hydralauncher.mobile.core.model.UserSummary
import java.util.Locale
import javax.inject.Inject
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface SettingsUiState {
    data object Loading : SettingsUiState
    data class Success(
        val me: UserSummary,
        val settings: UserSettings,
        val signedIn: Boolean,
        val display: DisplayPreferences = DisplayPreferences(),
        val screenshotsEnabled: Boolean = false,
        val bannerUrl: String? = null,
    ) : SettingsUiState
}

data class AccountUpdate(val page: AccountPage, val url: String)

@HiltViewModel
class SettingsViewModel @Inject constructor(
    private val settingsRepository: SettingsRepository,
    private val sessionRepository: SessionRepository,
    private val displayPreferences: DisplayPreferencesRepository,
    profileRepository: ProfileRepository,
    screenshotsRepository: ScreenshotsRepository,
    networkMonitor: NetworkMonitor,
) : ViewModel() {

    val uiState: StateFlow<SettingsUiState> = combine(
        profileRepository.me,
        settingsRepository.settings,
        sessionRepository.signedIn,
        displayPreferences.preferences,
        screenshotsRepository.features,
    ) { me, settings, signedIn, display, screenshots ->
        SettingsUiState.Success(
            me = me.user,
            settings = settings,
            signedIn = signedIn,
            display = display,
            screenshotsEnabled = screenshots.enabled,
            bannerUrl = me.backgroundUrl,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), SettingsUiState.Loading)

    val showsAdultGames: StateFlow<Boolean?> = settingsRepository.showsAdultGames

    init {
        viewModelScope.launch { settingsRepository.refreshAccount() }
    }

    private val badgeChecks = MutableStateFlow(0)

    val badgeNames: StateFlow<Set<String>> = combine(sessionRepository.signedIn, networkMonitor.isOnline, badgeChecks) { signedIn, _, _ -> signedIn }
        .map { signedIn -> if (signedIn) profileRepository.badgeNames() else emptySet() }
        .filterNotNull()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptySet())

    private val saveResults = MutableSharedFlow<Boolean>(extraBufferCapacity = 4)
    val saved: SharedFlow<Boolean> = saveResults.asSharedFlow()

    private val accountUpdateState = MutableStateFlow<AccountUpdate?>(null)
    val accountUpdate: StateFlow<AccountUpdate?> = accountUpdateState.asStateFlow()

    private val accountUpdatedEvents = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    private val accountPageFailures = MutableSharedFlow<Unit>(extraBufferCapacity = 1)
    val accountPageFailed: SharedFlow<Unit> = accountPageFailures.asSharedFlow()
    val accountUpdated: SharedFlow<Unit> = accountUpdatedEvents.asSharedFlow()

    fun openAccountPage(page: AccountPage) {
        viewModelScope.launch {
            val url = sessionRepository.accountUpdateUrl(page, Locale.getDefault().language.ifEmpty { "en" })
            if (url == null) accountPageFailures.emit(Unit) else accountUpdateState.value = AccountUpdate(page, url)
        }
    }

    fun closeAccountPage() {
        accountUpdateState.value = null
    }

    fun onAccountPageDone() {
        val page = accountUpdateState.value?.page ?: return
        accountUpdateState.value = null
        viewModelScope.launch {
            settingsRepository.refreshAccount()
            if (page != AccountPage.Delete) accountUpdatedEvents.emit(Unit)
        }
    }

    fun isAuthHost(host: String): Boolean = sessionRepository.isSignInHost(host)

    fun isAccountUpdatedCallback(url: String): Boolean = sessionRepository.isAccountUpdatedCallback(url)

    fun setProfileVisibility(visibility: ProfileVisibility) = save { settingsRepository.setProfileVisibility(visibility) }

    fun setSouvenirsVisibility(visibility: ProfileVisibility) = save { settingsRepository.setSouvenirsVisibility(visibility) }

    fun setScreenshotsVisibility(visibility: ProfileVisibility) = save { settingsRepository.setScreenshotsVisibility(visibility) }

    fun setScreenshotCommentsPolicy(policy: CommentsPolicy) = save { settingsRepository.setScreenshotCommentsPolicy(policy) }

    fun setAllowCloudGifts(allow: Boolean) {
        if (savingGifts) return
        savingGifts = true
        viewModelScope.launch {
            try {
                saveResults.emit(settingsRepository.setAllowCloudGifts(allow))
            } finally {
                savingGifts = false
            }
        }
    }

    private var savingGifts = false

    fun setShowHiddenAchievementDescriptions(show: Boolean) = displayPreferences.setShowHiddenAchievementDescriptions(show)

    fun setHideCommunityScreenshots(hide: Boolean) = displayPreferences.setHideCommunityScreenshots(hide)

    fun setHideClassicsBookmark(hide: Boolean) = displayPreferences.setHideClassicsBookmark(hide)

    fun setAutoplayTrailers(mode: TrailerAutoplay) = displayPreferences.setAutoplayTrailers(mode)

    fun setClassicsUseHeroLayout(enabled: Boolean) = displayPreferences.setClassicsUseHeroLayout(enabled)

    fun setUsageAnalytics(enabled: Boolean) = displayPreferences.setUsageAnalytics(enabled)

    fun setAppIcon(icon: AppIcon) = displayPreferences.setAppIcon(icon)

    fun recheckAccess(icon: AppIcon) {
        if (icon.requirement is AppIconRequirement.Badge) badgeChecks.update { it + 1 }
    }

    private fun save(change: suspend () -> Boolean) {
        viewModelScope.launch { saveResults.emit(change()) }
    }

    /** Ends the session; the app then goes back to onboarding. */
    fun signOut() {
        viewModelScope.launch { sessionRepository.signOut() }
    }
}
