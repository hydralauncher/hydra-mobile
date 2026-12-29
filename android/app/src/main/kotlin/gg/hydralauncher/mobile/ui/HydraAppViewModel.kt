package gg.hydralauncher.mobile.ui

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.analytics.Analytics
import gg.hydralauncher.mobile.analytics.CrashReports
import gg.hydralauncher.mobile.core.data.repository.ChatRepository
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.NotificationsRepository
import gg.hydralauncher.mobile.core.data.repository.OfficialChatRepository
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.AppIconRequirement
import gg.hydralauncher.mobile.core.model.DisplayPreferences
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.push.PushMessage
import gg.hydralauncher.mobile.push.PushNotifier
import gg.hydralauncher.mobile.push.PushPreferences
import javax.inject.Inject
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** What the app shows at the top level. The system splash stays up while [Loading]. */
enum class LaunchState { Loading, Onboarding, Main }

@HiltViewModel
class HydraAppViewModel @Inject constructor(
    private val friendsRepository: FriendsRepository,
    sessionRepository: SessionRepository,
    private val onboardingRepository: OnboardingRepository,
    networkMonitor: NetworkMonitor,
    private val chatRepository: ChatRepository,
    private val officialChatRepository: OfficialChatRepository,
    private val notificationsRepository: NotificationsRepository,
    leaderboardsRepository: LeaderboardsRepository,
    displayPreferencesRepository: DisplayPreferencesRepository,
    cloudRepository: CloudRepository,
    profileRepository: ProfileRepository,
    chatMessageSound: ChatMessageSound,
    pushRepository: PushRepository,
    private val pushPreferences: PushPreferences,
    private val pushNotifier: PushNotifier,
    private val analytics: Analytics,
    private val crashReports: CrashReports,
    private val settingsRepository: SettingsRepository,
) : ViewModel() {

    init {
        viewModelScope.launch { chatRepository.incomingMessages.collect { chatMessageSound.play() } }
        viewModelScope.launch {
            sessionRepository.restored.first { it }
            combine(sessionRepository.signedIn, cloudRepository.confirmedMembership, ::Pair)
                .collectLatest { (signedIn, member) ->
                    val icon = displayPreferencesRepository.preferences.value.appIcon
                    val badges = if (signedIn && icon.requirement is AppIconRequirement.Badge) profileRepository.badgeNames() else null
                    val kept = icon.keptFor(signedIn, member, badges)
                    if (kept != icon && displayPreferencesRepository.preferences.value.appIcon == icon) displayPreferencesRepository.setAppIcon(kept)
                }
        }
    }

    val displayPreferences: StateFlow<DisplayPreferences> = displayPreferencesRepository.preferences

    val destinations: StateFlow<List<TopLevelDestination>> = leaderboardsRepository.features
        .map { features -> TopLevelDestination.entries.filter { it != TopLevelDestination.Ranking || features.enabled } }
        .stateIn(
            viewModelScope,
            SharingStarted.Eagerly,
            TopLevelDestination.entries.filter { it != TopLevelDestination.Ranking || leaderboardsRepository.features.value.enabled },
        )

    val destinationsKnown: StateFlow<Boolean> = leaderboardsRepository.features
        .map { it.known }
        .stateIn(viewModelScope, SharingStarted.Eagerly, leaderboardsRepository.features.value.known)

    val notificationsBadge: StateFlow<Int> = notificationsRepository.unreadCount

    /** Received requests and unread messages drive the Friends tab badge. */
    val friendsBadge: StateFlow<Int> = combine(
        friendsRepository.requests,
        chatRepository.totalUnread,
        officialChatRepository.unreadCount,
    ) { requests, unread, official ->
        requests.count { it.direction == FriendRequest.Direction.Received } + unread + official
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 0)

    /** Messages arrive live only while Hydra is on screen. */
    fun setForeground(foreground: Boolean) {
        chatRepository.setForeground(foreground)
        officialChatRepository.setForeground(foreground)
        if (foreground) {
            viewModelScope.launch { notificationsRepository.refreshCount() }
            viewModelScope.launch { settingsRepository.refreshAccount() }
        }
    }

    val showsAdultGames: StateFlow<Boolean?> = settingsRepository.showsAdultGames

    /** Onboarding (with the first-entrance splash) until it's finished once, then Main. */
    val launchState: StateFlow<LaunchState> = combine(
        onboardingRepository.completed,
        sessionRepository.restored,
        settingsRepository.showsAdultGames,
    ) { completed, restored, showsAdultGames ->
        when {
            !restored || showsAdultGames == null -> LaunchState.Loading
            completed -> LaunchState.Main
            else -> LaunchState.Onboarding
        }
    }.stateIn(viewModelScope, SharingStarted.Eagerly, LaunchState.Loading)

    init {
        viewModelScope.launch {
            launchState.collect { state ->
                if (state != LaunchState.Loading) analytics.started()
                if (state == LaunchState.Onboarding) showScreen(ONBOARDING_SCREEN)
            }
        }
    }

    fun showScreen(name: String) {
        analytics.screen(name)
        crashReports.screen(name)
    }

    /** Drives the offline banner; a blip while switching networks doesn't show it. */
    @OptIn(FlowPreview::class)
    val offline: StateFlow<Boolean> = networkMonitor.isOnline
        .map { !it }
        .debounce { offline -> if (offline) OFFLINE_GRACE_MILLIS else 0L }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    /** Guests get sign-in prompts in place of account-only screens and actions. */
    val signedIn: StateFlow<Boolean> = sessionRepository.signedIn

    val pushAvailable: StateFlow<Boolean> = pushRepository.availability
        .map { it == true }
        .stateIn(viewModelScope, SharingStarted.Eagerly, pushRepository.availability.value == true)

    private val pushTargetState = MutableStateFlow<PushTarget?>(null)
    val pushTarget: StateFlow<PushTarget?> = pushTargetState.asStateFlow()

    fun openPush(data: Map<String, String>) {
        PUSH_KINDS.firstOrNull { it == data[PushMessage.KIND] }?.let(analytics::pushOpened)
        viewModelScope.launch {
            pushTargetState.value = when (data[PushMessage.KIND]) {
                PushMessage.KIND_CHAT_MESSAGE -> {
                    val senderId = data[PushMessage.SENDER_ID] ?: return@launch
                    val friend = withTimeoutOrNull(FRIEND_LOOKUP_MILLIS) { friendsRepository.friends.first() }
                        ?.firstOrNull { it.user.id == senderId }?.user
                        ?: UserSummary(senderId, data[PushMessage.SENDER_DISPLAY_NAME].orEmpty(), null, isCloudSubscriber = false)
                    PushTarget.Conversation(friend)
                }
                PushMessage.KIND_OFFICIAL_MESSAGE -> PushTarget.OfficialChat
                PushMessage.KIND_FRIEND_REQUESTS -> PushTarget.FriendRequests
                PushMessage.KIND_NOTIFICATION -> {
                    val id = data[PushMessage.NOTIFICATION_ID] ?: return@launch
                    val type = data[PushMessage.TYPE] ?: return@launch
                    val notification = notificationsRepository.fromPush(
                        id,
                        type,
                        data[PushMessage.VARIABLES],
                        data[PushMessage.PICTURE_URL],
                        data[PushMessage.URL],
                    )
                    launch { notificationsRepository.markRead(id) }
                    PushTarget.Notification(notification.kind)
                }
                else -> return@launch
            }
        }
    }

    fun consumePushTarget() {
        pushTargetState.value = null
    }

    fun clearChatNotifications(friendId: String) = pushNotifier.clearChatNotifications(friendId)

    fun claimNotificationPermissionPrompt(): Boolean {
        if (pushPreferences.permissionAsked) return false
        pushPreferences.permissionAsked = true
        return true
    }

    /** Signing in lives in onboarding, which a guest skipped. */
    fun signIn() {
        viewModelScope.launch { onboardingRepository.reset() }
    }

    private companion object {
        const val OFFLINE_GRACE_MILLIS = 1_500L
        const val FRIEND_LOOKUP_MILLIS = 500L
        const val ONBOARDING_SCREEN = "onboarding"
        val PUSH_KINDS = listOf(PushMessage.KIND_CHAT_MESSAGE, PushMessage.KIND_OFFICIAL_MESSAGE, PushMessage.KIND_NOTIFICATION)
    }
}
