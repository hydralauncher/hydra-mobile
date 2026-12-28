package gg.hydralauncher.mobile.feature.friends.chat

import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import gg.hydralauncher.mobile.core.model.ChatThread

@Composable
internal fun LoadOlderMessages(listState: LazyListState, thread: ChatThread, rowCount: Int, onLoadOlder: () -> Unit) {
    val currentThread by rememberUpdatedState(thread)
    val currentRowCount by rememberUpdatedState(rowCount)
    val currentOnLoadOlder by rememberUpdatedState(onLoadOlder)
    LaunchedEffect(listState) {
        snapshotFlow {
            val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            ListPosition(
                oldestVisibleRow = lastVisible.coerceAtMost(currentRowCount - 1),
                rowCount = currentRowCount,
                scrolling = listState.isScrollInProgress,
            )
        }.collect { position ->
            val nearOldest = position.oldestVisibleRow >= position.rowCount - LOAD_OLDER_ROWS_AHEAD
            if (nearOldest && currentThread.hasMoreBefore && !currentThread.loadingOlder) currentOnLoadOlder()
        }
    }
}

private data class ListPosition(val oldestVisibleRow: Int, val rowCount: Int, val scrolling: Boolean)

private const val LOAD_OLDER_ROWS_AHEAD = 6
