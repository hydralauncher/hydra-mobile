package gg.hydralauncher.mobile.feature.cloud

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.CloudGames
import gg.hydralauncher.mobile.core.model.CloudGift
import gg.hydralauncher.mobile.core.model.CloudSubscription
import gg.hydralauncher.mobile.feature.cloud.navigation.CloudGiftRoute
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface CloudLoad<out T> {
    data object Loading : CloudLoad<Nothing>
    data object Failed : CloudLoad<Nothing>
    data class Ready<T>(val value: T) : CloudLoad<T>
}

internal suspend fun <T> cloudLoad(block: suspend () -> T): CloudLoad<T> = try {
    CloudLoad.Ready(block())
} catch (cancellation: CancellationException) {
    throw cancellation
} catch (_: Exception) {
    CloudLoad.Failed
}

private fun <T> CloudLoad<T>.orKept(shown: CloudLoad<T>, quietly: Boolean): CloudLoad<T> =
    if (quietly && this == CloudLoad.Failed && shown is CloudLoad.Ready) shown else this

data class CloudSavesUiState(
    val active: Boolean,
    val games: CloudLoad<CloudGames> = CloudLoad.Loading,
    val subscription: CloudSubscription? = null,
)

@HiltViewModel
class CloudSavesViewModel @Inject constructor(
    private val repository: CloudRepository,
    settingsRepository: SettingsRepository,
) : ViewModel() {

    private val state = MutableStateFlow(CloudSavesUiState(active = repository.cloudActive.value))
    val uiState: StateFlow<CloudSavesUiState> = state.asStateFlow()

    init {
        viewModelScope.launch {
            settingsRepository.settings.map { it.cloud }.distinctUntilChanged().collect { cloud ->
                state.update { it.copy(subscription = cloud) }
            }
        }
        viewModelScope.launch {
            repository.cloudActive.collect { active ->
                state.update { it.copy(active = active) }
                if (active) refresh()
            }
        }
        viewModelScope.launch {
            repository.changes.collect { if (state.value.active) refresh(quietly = true) }
        }
    }

    private var refreshJob: Job? = null

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    private val refreshFailureChannel = Channel<Unit>(Channel.CONFLATED)
    val refreshFailures: Flow<Unit> = refreshFailureChannel.receiveAsFlow()

    fun pullToRefresh() {
        if (refreshingState.value || refreshJob?.isActive == true) return
        refreshingState.value = true
        refresh(quietly = true)
        refreshJob?.invokeOnCompletion { refreshingState.value = false }
    }

    fun refresh(quietly: Boolean = false) {
        refreshJob?.cancel()
        refreshJob = viewModelScope.launch {
            if (!quietly || state.value.games !is CloudLoad.Ready) state.update { it.copy(games = CloudLoad.Loading) }
            val games = cloudLoad { repository.cloudGames() }
            state.update { it.copy(games = games.orKept(it.games, quietly)) }
            if (games == CloudLoad.Failed && refreshingState.value) refreshFailureChannel.trySend(Unit)
        }
    }
}

data class CloudGiftUiState(
    val gift: CloudLoad<CloudGift> = CloudLoad.Loading,
    val accepting: Boolean = false,
)

enum class CloudGiftEvent { Accepted, AcceptFailed }

@Singleton
class OpenCloudGifts @Inject constructor() {
    val ids = MutableStateFlow<Set<String>>(emptySet())
}

@HiltViewModel
class CloudGiftViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: CloudRepository,
    private val openGifts: OpenCloudGifts,
) : ViewModel() {

    private val giftId = savedStateHandle.toRoute<CloudGiftRoute>().giftId

    private val state = MutableStateFlow(CloudGiftUiState())
    val uiState: StateFlow<CloudGiftUiState> = state.asStateFlow()

    private val eventChannel = Channel<CloudGiftEvent>(Channel.BUFFERED)
    val events: Flow<CloudGiftEvent> = eventChannel.receiveAsFlow()

    init {
        openGifts.ids.update { it + giftId }
        load()
    }

    override fun onCleared() {
        openGifts.ids.update { it - giftId }
    }

    fun load() {
        viewModelScope.launch {
            state.update { it.copy(gift = CloudLoad.Loading) }
            val gift = cloudLoad { repository.gift(giftId) }
            state.update { it.copy(gift = gift) }
        }
    }

    fun accept() {
        if (state.value.accepting) return
        state.update { it.copy(accepting = true) }
        viewModelScope.launch {
            val accepted = repository.acceptGift(giftId)
            state.update { it.copy(accepting = false) }
            eventChannel.send(if (accepted) CloudGiftEvent.Accepted else CloudGiftEvent.AcceptFailed)
        }
    }
}
