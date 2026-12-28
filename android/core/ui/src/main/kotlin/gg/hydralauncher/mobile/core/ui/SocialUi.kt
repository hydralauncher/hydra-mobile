package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.Souvenir
import gg.hydralauncher.mobile.core.model.Vote

enum class ReviewHeader { Author, Game }

/**
 * Review card shared by the game page (author header) and profiles (game header).
 * Scores stay white, like desktop. With [onClick] the card opens the review's thread.
 */
@Composable
fun ReviewCard(
    review: Review,
    header: ReviewHeader,
    modifier: Modifier = Modifier,
    onHeaderClick: () -> Unit = {},
    onClick: (() -> Unit)? = null,
    onVote: ((Vote) -> Boolean)? = null,
    onDelete: (() -> Unit)? = null,
    onReport: (() -> Unit)? = null,
) {
    var blockedShown by rememberSaveable(review.id) { mutableStateOf(false) }
    if (review.isBlocked && !blockedShown) {
        BlockedNotice(stringResource(R.string.core_ui_review_blocked), onShow = { blockedShown = true }, modifier = modifier)
        return
    }
    var confirmDelete by rememberSaveable(review.id) { mutableStateOf(false) }
    if (confirmDelete && onDelete != null) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            containerColor = HydraColors.SurfaceHigh,
            titleContentColor = HydraColors.Muted,
            textContentColor = HydraColors.Body,
            title = { Text(stringResource(R.string.core_ui_review_delete_title)) },
            text = { Text(stringResource(R.string.core_ui_review_delete_text)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    onDelete()
                }) { Text(stringResource(R.string.core_ui_review_delete), color = HydraColors.ErrorText) }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) {
                    Text(stringResource(R.string.core_ui_cancel), color = HydraColors.Muted)
                }
            },
        )
    }
    HydraCard(
        modifier = modifier.fillMaxWidth(),
        onClick = onClick,
        onClickLabel = stringResource(R.string.core_ui_review_open),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onHeaderClick),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            when (header) {
                ReviewHeader.Author -> UserAvatar(review.author, size = 40.dp, shared = true)
                ReviewHeader.Game -> GameCover(review.game.coverUrl, width = 32.dp, cornerRadius = 4.dp, classic = review.game.isClassic)
            }
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = if (header == ReviewHeader.Author) review.author.displayName else review.game.title,
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        formatReviewDate(review.createdAt),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                        maxLines = 1,
                    )
                }
                Row(
                    modifier = Modifier.padding(top = 4.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    ReviewScoreTag(review.score)
                    if (review.playtimeMinutes > 0) {
                        MetaItem(HydraIcons.Clock, stringResource(R.string.core_ui_review_played_for, formatPlaytime(review.playtimeMinutes)))
                    }
                }
            }
        }
        review.recompilationName?.let { name ->
            Box(Modifier.padding(top = 8.dp)) { MetaItem(HydraIcons.Monitor, stringResource(R.string.core_ui_review_played_with, name)) }
        }
        TranslatableBody(
            key = review.id,
            content = review.content,
            originalContent = review.originalContent,
            originalLanguage = review.originalLanguage,
            style = MaterialTheme.typography.bodyMedium.copy(lineHeight = MaterialTheme.typography.bodyLarge.lineHeight),
            collapsedMaxLines = 3,
            modifier = Modifier.padding(top = 10.dp),
        )
        HydraDivider(Modifier.padding(top = 12.dp), color = HydraColors.Divider)
        Row(
            modifier = Modifier.fillMaxWidth().padding(top = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (onVote != null) 8.dp else 16.dp),
        ) {
            ReviewCount(
                if (review.myVote == Vote.Up) HydraIcons.ThumbsUpFilled else HydraIcons.ThumbsUp,
                review.upvotes.toString(),
                pluralStringResource(R.plurals.core_ui_upvotes, review.upvotes, review.upvotes),
                highlighted = review.myVote == Vote.Up,
                onClick = onVote?.let { vote -> { vote(Vote.Up) } },
            )
            ReviewCount(
                if (review.myVote == Vote.Down) HydraIcons.ThumbsDownFilled else HydraIcons.ThumbsDown,
                review.downvotes.toString(),
                pluralStringResource(R.plurals.core_ui_downvotes, review.downvotes, review.downvotes),
                highlighted = review.myVote == Vote.Down,
                onClick = onVote?.let { vote -> { vote(Vote.Down) } },
            )
            Spacer(Modifier.weight(1f))
            if (review.isBlocked) {
                HydraTextButton(stringResource(R.string.core_ui_hide), { blockedShown = false })
            }
            if (header == ReviewHeader.Author && onClick != null) {
                HydraTextButton(
                    text = if (review.replyCount > 0) {
                        pluralStringResource(R.plurals.core_ui_replies, review.replyCount, review.replyCount)
                    } else {
                        stringResource(R.string.core_ui_review_reply)
                    },
                    onClick = onClick,
                    color = HydraColors.Muted,
                    leadingIcon = HydraIcons.Message,
                )
            }
            if (onDelete != null || onReport != null) {
                var menuOpen by remember { mutableStateOf(false) }
                Box {
                    HydraIconButton(
                        HydraIcons.MoreVertical,
                        stringResource(R.string.core_ui_review_options),
                        { menuOpen = true },
                        style = HydraIconButtonStyle.Plain,
                        size = 40.dp,
                        iconSize = 18.dp,
                    )
                    DropdownMenu(
                        expanded = menuOpen,
                        onDismissRequest = { menuOpen = false },
                        shape = RoundedCornerShape(8.dp),
                        containerColor = HydraColors.SurfaceHigh,
                    ) {
                        if (onReport != null) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.core_ui_report_review), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Muted) },
                                leadingIcon = { Icon(HydraIcons.Flag, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(18.dp)) },
                                onClick = {
                                    menuOpen = false
                                    onReport()
                                },
                            )
                        }
                        if (onDelete != null) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.core_ui_review_delete), style = MaterialTheme.typography.bodyMedium, color = HydraColors.ErrorText) },
                                leadingIcon = { Icon(HydraIcons.Trash, contentDescription = null, tint = HydraColors.ErrorText, modifier = Modifier.size(18.dp)) },
                                onClick = {
                                    menuOpen = false
                                    confirmDelete = true
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun ReviewScoreTag(score: Int, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(4.dp)
    Row(
        modifier = modifier
            .height(20.dp)
            .border(1.dp, HydraColors.BorderStrong, shape)
            .padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Icon(HydraIcons.StarFilled, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(11.dp))
        Text("$score/5", style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold), color = HydraColors.Muted)
    }
}

fun formatReviewDate(epochMillis: Long): String =
    java.text.DateFormat.getDateInstance(java.text.DateFormat.MEDIUM).format(java.util.Date(epochMillis))

@Composable
fun BlockedNotice(text: String, onShow: () -> Unit, modifier: Modifier = Modifier) {
    HydraCard(modifier = modifier.fillMaxWidth(), contentPadding = androidx.compose.foundation.layout.PaddingValues(start = 14.dp, end = 4.dp, top = 4.dp, bottom = 4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(HydraIcons.Ban, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
            Text(text, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary, modifier = Modifier.weight(1f).padding(start = 10.dp))
            HydraTextButton(stringResource(R.string.core_ui_show), onShow)
        }
    }
}

/** A count under a review; [highlighted] marks your own vote. */
@Composable
private fun ReviewCount(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    text: String,
    description: String,
    highlighted: Boolean = false,
    onClick: (() -> Boolean)? = null,
) {
    val color = when {
        highlighted -> Color.White
        onClick != null -> HydraColors.Body
        else -> HydraColors.Secondary
    }
    val interactive = if (onClick != null) {
        val voteHaptic = rememberVoteHaptic()
        val shape = RoundedCornerShape(8.dp)
        Modifier
            .heightIn(min = 36.dp)
            .clip(shape)
            .background(if (highlighted) HydraColors.Indicator else Color.Transparent, shape)
            .border(1.dp, if (highlighted) Color.White else HydraColors.Border, shape)
            .toggleable(
                value = highlighted,
                role = Role.Button,
                onValueChange = { if (onClick()) voteHaptic(highlighted) },
            )
            .padding(horizontal = 12.dp)
    } else {
        Modifier
    }
    Row(
        modifier = interactive.clearAndSetSemantics { contentDescription = description },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(16.dp))
        Text(
            text,
            style = MaterialTheme.typography.labelLarge.copy(fontSize = MaterialTheme.typography.bodySmall.fontSize),
            color = color,
        )
    }
}

/** "Platinum" on the cyan gradient or "Rare" in amber; nothing for ordinary souvenirs. */
@Composable
fun SouvenirTierPill(souvenir: Souvenir, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(4.dp)
    when {
        souvenir.isPlatinum -> Box(
            modifier = modifier.height(18.dp).background(PlatinumGradient, shape).padding(horizontal = 6.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(stringResource(R.string.core_ui_platinum), style = TierText, color = HydraColors.PlatinumInk)
        }
        souvenir.isRare -> Box(
            modifier = modifier.height(18.dp).background(HydraColors.RareTint, shape).padding(horizontal = 6.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(stringResource(R.string.core_ui_rare), style = TierText, color = HydraColors.Rare)
        }
        else -> Unit
    }
}

private val TierText: androidx.compose.ui.text.TextStyle
    @Composable get() = MaterialTheme.typography.labelSmall.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.2.sp)
