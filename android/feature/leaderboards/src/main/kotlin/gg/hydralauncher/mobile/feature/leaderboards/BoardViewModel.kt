package gg.hydralauncher.mobile.feature.leaderboards

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.data.util.isAdultContentHidden
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardFeatures
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardReportContext
import gg.hydralauncher.mobile.core.model.LeaderboardReportResult
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.feature.leaderboards.navigation.LeaderboardRoute
import javax.inject.Inject
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class BoardGame(val id: String, val title: String, val coverUrl: String?)

data class BoardUiState(
    val metricId: String,
    val game: BoardGame?,
    val features: LeaderboardFeatures,
    val signedIn: Boolean,
    val filters: BoardFilters,
    val me: LeaderboardUser? = null,
    val boards: Load<LeaderboardBundle> = Load.Loading,
    val extraRows: Int = 0,
    val adultContentHidden: Boolean = false,
)

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class BoardViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: LeaderboardsRepository,
    session: SessionRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<LeaderboardRoute>()

    private val state = MutableStateFlow(
        BoardUiState(
            metricId = route.metricId,
            game = route.gameId?.let { BoardGame(it, route.title, route.coverUrl) },
            features = repository.features.value,
            signedIn = session.signedIn.value,
            filters = BoardFilters(
                period = LeaderboardPeriod.entries.firstOrNull { it.apiValue == route.period } ?: LeaderboardPeriod.Week,
                scope = LeaderboardScope.entries.firstOrNull { it.apiValue == route.scope } ?: LeaderboardScope.Global,
            ),
        ),
    )
    val uiState: StateFlow<BoardUiState> = state.asStateFlow()

    private val reportResults = Channel<LeaderboardReportResult>(Channel.BUFFERED)
    val reports: Flow<LeaderboardReportResult> = reportResults.receiveAsFlow()

    private val reloads = MutableStateFlow(0)

    init {
        viewModelScope.launch {
            repository.features.collect { features -> state.update { it.copy(features = features) } }
        }
        viewModelScope.launch {
            session.signedIn.collectLatest { signedIn ->
                state.update {
                    it.copy(
                        signedIn = signedIn,
                        me = it.me.takeIf { signedIn },
                        filters = if (signedIn) it.filters else it.filters.copy(scope = LeaderboardScope.Global),
                    )
                }
                if (signedIn) viewerOrNull(repository)?.let { me -> state.update { it.copy(me = me) } }
            }
        }
        viewModelScope.launch {
            combine(
                state.map { Triple(it.features.enabled, it.signedIn, it.filters) }.distinctUntilChanged(),
                reloads,
            ) { key, _ -> key }
                .collectLatest { (enabled, _, filters) ->
                    if (!enabled) {
                        state.update { it.copy(boards = Load.Unavailable) }
                        return@collectLatest
                    }
                    state.update { it.copy(boards = Load.Loading, extraRows = 0) }
                    var adultContentHidden = false
                    val boards = load {
                        val gameId = route.gameId
                        if (gameId == null) {
                            repository.globalBoards(filters.period, filters.scope)
                        } else {
                            try {
                                repository.gameBoards(gameId, filters.period, filters.scope, LeaderboardsRepository.FULL_BOARD_SIZE)
                            } catch (failure: Exception) {
                                adultContentHidden = failure.isAdultContentHidden
                                throw failure
                            }
                        }
                    }
                    state.update { it.copy(boards = boards, adultContentHidden = adultContentHidden) }
                }
        }
    }

    fun setPeriod(period: LeaderboardPeriod) = state.update { it.copy(filters = it.filters.copy(period = period)) }

    fun setScope(scope: LeaderboardScope) = state.update { it.copy(filters = it.filters.copy(scope = scope)) }

    fun showMore() = state.update { it.copy(extraRows = it.extraRows + BOARD_STEP) }

    fun retry() = reloads.update { it + 1 }

    fun report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) {
        viewModelScope.launch {
            reportResults.send(repository.report(entry, context, description))
        }
    }
}
