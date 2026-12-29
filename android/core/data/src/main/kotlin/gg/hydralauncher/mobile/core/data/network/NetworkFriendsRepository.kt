package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.local.OfflineStore.Shelf
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.AnswerFriendRequestDto
import gg.hydralauncher.mobile.core.network.model.FriendRequestDto
import gg.hydralauncher.mobile.core.network.model.SendFriendRequestDto
import gg.hydralauncher.mobile.core.network.model.UserFriendDto
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.ListSerializer

/**
 * Your friends and friend requests (`/profile/friends`, `/profile/friend-requests`). Empty, and edits
 * do nothing, when signed out. A friend request is addressed by the other user's id, which is also their
 * friend code. The last copy is kept on the device; friends from it show no presence, since that
 * is out of date by then.
 */
@Singleton
internal class NetworkFriendsRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    account: AccountRepository,
    @ApplicationScope private val scope: CoroutineScope,
    private val offline: OfflineStore,
    network: NetworkMonitor,
    friendSignals: FriendSignals = FriendSignals(),
) : FriendsRepository {

    private val friendState = MutableStateFlow<List<Friend>>(emptyList())
    private val requestState = MutableStateFlow<List<FriendRequest>>(emptyList())

    override val friends: StateFlow<List<Friend>> = friendState.asStateFlow()
    override val requests: StateFlow<List<FriendRequest>> = requestState.asStateFlow()

    init {
        scope.launch {
            combine(session.signedIn, account.showsAdultGames.filterNotNull(), ::Pair).collectLatest { (signedIn, _) ->
                friendState.value = emptyList()
                requestState.value = emptyList()
                if (!signedIn) return@collectLatest
                restore()
                coroutineScope {
                    launch { followSignals(friendSignals) }
                    coroutineScope {
                        launch { loadFriends() }
                        launch { loadRequests() }
                    }
                    network.whenBackOnline {
                        coroutineScope {
                            launch { loadFriends() }
                            launch { loadRequests() }
                        }
                    }
                }
            }
        }
    }

    override suspend fun refreshRequests() = loadRequests()

    override suspend fun refresh() {
        coroutineScope {
            launch { loadFriends() }
            launch { loadRequests() }
        }
    }

    private suspend fun followSignals(signals: FriendSignals): Unit = coroutineScope {
        var reload: Job? = null
        val pending = AtomicBoolean(false)
        signals.signals.collect { signal ->
            when (signal) {
                is FriendSignal.Presence -> friendState.update { list ->
                    list.map { friend ->
                        if (friend.user.id != signal.friendId) {
                            friend
                        } else if (signal.online) {
                            friend.copy(presence = if (friend.currentGame != null) Presence.InGame else Presence.Online)
                        } else {
                            friend.copy(presence = Presence.Offline, currentGame = null)
                        }
                    }
                }
                FriendSignal.GameSession -> {
                    pending.set(true)
                    if (reload?.isActive != true) {
                        reload = launch {
                            while (pending.getAndSet(false)) {
                                loadFriends()
                                delay(GAME_SESSION_THROTTLE_MS)
                            }
                        }
                    }
                }
                FriendSignal.Requests -> {
                    launch { loadRequests() }
                    launch { loadFriends() }
                }
            }
        }
    }

    override suspend fun acceptRequest(requestId: String): Boolean {
        if (!session.signedIn.value) return false
        requestState.update { list -> list.filterNot { it.id == requestId } }
        val accepted = attempt { api.answerFriendRequest(requestId, AnswerFriendRequestDto(ACCEPTED)) } != null
        scope.launch {
            loadFriends()
            loadRequests()
        }
        return accepted
    }

    override suspend fun refuseRequest(requestId: String): Boolean {
        if (!session.signedIn.value) return false
        requestState.update { list -> list.filterNot { it.id == requestId } }
        val refused = attempt { api.answerFriendRequest(requestId, AnswerFriendRequestDto(REFUSED)) } != null
        if (!refused) loadRequests()
        return refused
    }

    override suspend fun cancelRequest(requestId: String): Boolean {
        if (!session.signedIn.value) return false
        requestState.update { list -> list.filterNot { it.id == requestId } }
        val cancelled = attempt { api.deleteFriendship(requestId) } != null
        if (!cancelled) loadRequests()
        return cancelled
    }

    override suspend fun findByFriendCode(code: String): UserSummary? {
        val trimmed = code.trim()
        if (trimmed.isEmpty()) return null
        return attempt { api.user(trimmed) }?.let {
            UserSummary(it.id, it.displayName, it.profileImageUrl, it.hasActiveSubscription)
        }
    }

    override suspend fun sendRequest(userId: String): Boolean {
        if (!session.signedIn.value) return false
        val sent = attempt { api.sendFriendRequest(SendFriendRequestDto(friendCode = userId)) } != null
        loadRequests()
        return sent
    }

    override suspend fun undoFriendship(userId: String): Boolean {
        if (!session.signedIn.value) return false
        friendState.update { list -> list.filterNot { it.user.id == userId } }
        val removed = attempt { api.deleteFriendship(userId) } != null
        if (!removed) loadFriends()
        return removed
    }

    override suspend fun blockUser(userId: String): Boolean {
        if (!session.signedIn.value) return false
        friendState.update { list -> list.filterNot { it.user.id == userId } }
        requestState.update { list -> list.filterNot { it.user.id == userId } }
        val blocked = attempt { api.blockUser(userId) } != null
        if (!blocked) {
            loadFriends()
            loadRequests()
        }
        return blocked
    }

    /** Shows the saved copy, if any, while the API answers. */
    private suspend fun restore() {
        offline.read(Shelf.Account, FRIENDS_KEY, FRIENDS)?.let { list -> friendState.value = list.map { it.toFriend().saved() } }
        offline.read(Shelf.Account, REQUESTS_KEY, REQUESTS)?.let { list -> requestState.value = list.map { it.toModel() } }
    }

    private suspend fun loadFriends() {
        if (!session.signedIn.value) return
        var fresh = true
        attempt { offline.fetch(Shelf.Account, FRIENDS_KEY, FRIENDS, onFallback = { fresh = false }) { allFriends() } }
            ?.let { list -> friendState.value = list.map { if (fresh) it.toFriend() else it.toFriend().saved() } }
    }

    private suspend fun allFriends(): List<UserFriendDto> {
        val friends = mutableListOf<UserFriendDto>()
        while (true) {
            val page = api.myFriends(take = PAGE_SIZE, skip = friends.size)
            friends += page.friends
            if (page.friends.size < PAGE_SIZE || friends.size >= page.totalFriends) return friends
        }
    }

    private suspend fun loadRequests() {
        if (!session.signedIn.value) return
        attempt { offline.fetch(Shelf.Account, REQUESTS_KEY, REQUESTS) { api.friendRequests() } }
            ?.let { list -> requestState.value = list.map { it.toModel() } }
    }

    private companion object {
        /** The API's largest page. */
        const val PAGE_SIZE = 100
        const val ACCEPTED = "ACCEPTED"
        const val REFUSED = "REFUSED"

        const val FRIENDS_KEY = OfflineStore.FRIENDS_KEY
        const val GAME_SESSION_THROTTLE_MS = 10_000L
        const val REQUESTS_KEY = "friend-requests"
        val FRIENDS = ListSerializer(UserFriendDto.serializer())
        val REQUESTS = ListSerializer(FriendRequestDto.serializer())
    }
}

/** A friend from the saved copy: whether they're online or playing was true then, not now. */
private fun Friend.saved() = copy(presence = Presence.Unknown, currentGame = null)
