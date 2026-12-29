package gg.hydralauncher.mobile.core.data.util

import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.onStart

/** UI-facing wrapper for flows that hit the network. */
sealed interface LoadState<out T> {
    data object Loading : LoadState<Nothing>
    data class Success<T>(val data: T) : LoadState<T>
    data class Error(val cause: Throwable) : LoadState<Nothing> {
        val isNotFound: Boolean get() = cause is NotFoundException
        val isAdultContentHidden: Boolean get() = cause.isAdultContentHidden
    }
}

/** Emits Loading first, then Success per value; failures become a terminal Error. */
fun <T> Flow<T>.asLoadState(): Flow<LoadState<T>> =
    map<T, LoadState<T>> { LoadState.Success(it) }
        .onStart { emit(LoadState.Loading) }
        .catch { emit(LoadState.Error(it)) }
