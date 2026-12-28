package gg.hydralauncher.mobile.core.ui

import androidx.compose.material3.SnackbarDuration
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewReportReason
import gg.hydralauncher.mobile.core.model.ReviewReportResult
import gg.hydralauncher.mobile.core.model.Vote
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

@Stable
class ReviewActions internal constructor(
    private val signedIn: () -> Boolean,
    private val canDelete: (Review) -> Boolean,
    private val vote: (Review, Vote) -> Boolean,
    private val delete: (Review) -> Unit,
    private val report: (Review, ReviewReportReason, String) -> Unit,
    private val promptSignIn: () -> Unit,
) {
    internal var reporting by mutableStateOf<Review?>(null)
        private set

    fun voteOn(review: Review): (Vote) -> Boolean = { choice ->
        if (signedIn()) {
            vote(review, choice)
        } else {
            promptSignIn()
            false
        }
    }

    fun deleteOf(review: Review): (() -> Unit)? = if (canDelete(review)) ({ delete(review) }) else null

    fun reportOf(review: Review): (() -> Unit)? = if (signedIn() && !review.isOwn && !canDelete(review)) ({ reporting = review }) else null

    internal fun dismissReport() {
        reporting = null
    }

    internal fun submitReport(reason: ReviewReportReason, description: String) {
        val review = reporting ?: return
        reporting = null
        report(review, reason, description)
    }
}

@Composable
fun ReviewActionsHost(actions: ReviewActions) {
    if (actions.reporting != null) {
        ReviewReportSheet(forReply = false, onDismiss = actions::dismissReport, onSubmit = actions::submitReport)
    }
}

@Composable
fun rememberReviewActions(
    onVote: suspend (Review, Vote) -> Boolean,
    onDelete: suspend (Review) -> Boolean,
    onReport: suspend (Review, ReviewReportReason, String) -> ReviewReportResult,
    canDelete: (Review) -> Boolean = { it.isOwn },
): ReviewActions {
    val account = rememberUpdatedState(LocalAccountAccess.current)
    val snackbar = LocalSnackbarHostState.current
    val appScope = LocalAppCoroutineScope.current
    val promptSignIn = rememberSignInSnackbar()
    val voteRequest = rememberUpdatedState(onVote)
    val deleteRequest = rememberUpdatedState(onDelete)
    val reportRequest = rememberUpdatedState(onReport)
    val resources = rememberUpdatedState(LocalResources.current)
    val deletable = rememberUpdatedState(canDelete)
    val signInToVote = stringResource(R.string.core_ui_review_sign_in_to_vote)
    val voteFailed = stringResource(R.string.core_ui_review_vote_failed)
    val deleted = stringResource(R.string.core_ui_review_deleted)
    val deleteFailed = stringResource(R.string.core_ui_review_delete_failed)

    fun CoroutineScope.toast(message: String) = launch { snackbar.showSnackbar(message, duration = SnackbarDuration.Short) }

    return remember(appScope, snackbar) {
        val voting = ActionCooldown<String>()
        ReviewActions(
            signedIn = { account.value.signedIn },
            canDelete = { deletable.value(it) },
            vote = { review, choice ->
                val counted = voting.start(review.id)
                if (counted) {
                    appScope.launch {
                        try {
                            if (!voteRequest.value(review, choice)) toast(voteFailed)
                        } finally {
                            voting.finish(review.id)
                        }
                    }
                }
                counted
            },
            delete = { review ->
                appScope.launch { toast(if (deleteRequest.value(review)) deleted else deleteFailed) }
            },
            report = { review, reason, description ->
                appScope.launch { toast(resources.value.getString(reportRequest.value(review, reason, description).messageRes)) }
            },
            promptSignIn = { promptSignIn(signInToVote) },
        )
    }
}
