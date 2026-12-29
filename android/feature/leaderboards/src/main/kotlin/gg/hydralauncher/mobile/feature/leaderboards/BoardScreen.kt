package gg.hydralauncher.mobile.feature.leaderboards

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.isLargeText
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardReportContext
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.AdultContentHiddenState
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.MedalInk
import gg.hydralauncher.mobile.core.ui.RankGapMarker
import gg.hydralauncher.mobile.core.ui.RankMedal
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.YouChip

private const val SKELETON_ROWS = 5
private const val PILL_TEXT_HEIGHT = 18
private const val ROW_HEIGHT = 56
private const val BACKDROP_SCALE = 1.12f
private const val BACKDROP_SATURATION = 1.15f
private const val BACKDROP_ALPHA = 0.9f
private const val PLAIN_DOT_ALPHA = 0.055f
private const val COVER_DOT_ALPHA = 0.08f
private const val GLOW_ALPHA = 0.04f
private const val GLOW_CENTER_Y = 0.62f
private const val GLOW_HALF_WIDTH = 0.6f
private const val GLOW_HALF_HEIGHT = 0.7f
private const val GLOW_FADE_END = 0.7f
private val BackdropBlur = 14.dp
private val BackdropShade = listOf(0f to 0.25f, 0.6f to 0.45f, 1f to 0.8f)
private val TopFade = listOf(0f to 1f, 0.18f to 0.85f, 0.45f to 0.5f, 0.75f to 0.18f, 1f to 0f)
private val TopFadeHeight = 120.dp
private val DotSpacing = 16.dp
private val DotRadius = 1.1.dp
private val TimelineHeight = 202.dp
private val BackdropAlignment = BiasAlignment(0f, -0.4f)

@Composable
internal fun BoardScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFindFriends: () -> Unit,
    onLibraryClick: () -> Unit,
    onSearchClick: () -> Unit,
    onNotificationsClick: () -> Unit,
    notificationsBadge: Int,
    viewModel: BoardViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    var reporting by remember { mutableStateOf<LeaderboardEntry?>(null) }
    ReportOutcomeSnackbars(viewModel.reports)
    val bundle = (state.boards as? Load.Ready)?.value
    val metric = bundle?.metrics?.let { metrics -> metrics.firstOrNull { it.id == state.metricId } ?: metrics.firstOrNull() }
    val board = metric?.let { bundle.boards[it.id] }
    val players = remember(board, state.me) { board?.players(state.me).orEmpty() }
    val mine = players.firstOrNull { it.user.id == state.me?.id }
    if (state.filters.period == LeaderboardPeriod.Week) {
        weekClock(remember(board) { weekRange(listOfNotNull(board)) }, viewModel::retry)
    }

    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        LeaderboardsTopBar(
            signedIn = state.signedIn,
            notificationsBadge = notificationsBadge,
            onSearchClick = onSearchClick,
            onNotificationsClick = onNotificationsClick,
        ) { BackButton(onBack) }
        if (state.adultContentHidden) {
            AdultContentHiddenState(stringResource(R.string.leaderboards_back), onBack)
            return@Column
        }
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item(key = "hero") {
                BoardHero(state, metric, onGameClick) {
                    when {
                        state.boards is Load.Loading -> Box(Modifier.height(TimelineHeight))
                        metric == null || board == null || board.entries.isEmpty() -> Unit
                        mine != null -> BoardTimeline(
                            timeline = remember(players, mine) { timeline(players, mine, board.playerCount(state.filters.scope)) },
                            metric = metric,
                            onPlayerClick = { onProfileClick(it.toSummary()) },
                        )
                        state.me != null -> Text(
                            unrankedText(metric.id, nobodyYet = false, oneGame = state.game != null),
                            style = MaterialTheme.typography.bodyMedium,
                            color = HydraColors.Body,
                            modifier = Modifier.padding(horizontal = 16.dp),
                        )
                    }
                }
            }
            when (val boards = state.boards) {
                Load.Loading -> items(SKELETON_ROWS) { SkeletonRow(ROW_HEIGHT, Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp)) }
                Load.Failed, Load.Unavailable -> item(key = "failed") { BoardFailure(boards, viewModel::retry) }
                is Load.Ready -> when {
                    metric == null || board == null -> item(key = "empty") {
                        BoardEmpty(
                            title = stringResource(R.string.leaderboards_games_none_title),
                            message = stringResource(R.string.leaderboards_games_none_message),
                        )
                    }
                    board.entries.isEmpty() || (state.filters.scope == LeaderboardScope.Friends && board.othersThan(state.me?.id).isEmpty()) ->
                        item(key = "empty") {
                            EmptyBoard(
                                state = state,
                                onFindFriends = onFindFriends,
                                onLibraryClick = onLibraryClick,
                                onGameClick = onGameClick,
                                onSeeGlobal = { viewModel.setScope(LeaderboardScope.Global) },
                                onSeeAllTime = { viewModel.setPeriod(LeaderboardPeriod.AllTime) },
                            )
                        }
                    else -> rankingRows(
                        players = players,
                        metric = metric,
                        mine = mine,
                        extraRows = state.extraRows,
                        onClick = { onProfileClick(it.user.toSummary()) },
                        onReport = { entry: LeaderboardEntry -> reporting = entry }
                            .takeIf { state.features.reports && state.signedIn && state.me != null },
                        onShowMore = viewModel::showMore,
                    )
                }
            }
        }
    }

    val target = reporting
    if (target != null && metric != null) {
        ReportCheaterSheet(
            entry = target,
            metric = metric,
            period = state.filters.period,
            onDismiss = { reporting = null },
            onReport = { details ->
                viewModel.report(target, LeaderboardReportContext(metric.id, state.filters.period, state.filters.scope, state.game?.id), details)
                reporting = null
            },
        )
    }
}

@Composable
private fun BoardHero(state: BoardUiState, metric: LeaderboardMetric?, onGameClick: (String) -> Unit, content: @Composable () -> Unit) {
    val game = state.game
    val cover = game?.coverUrl
    val metricName = if (metric != null) metricTitle(metric) else metricTitle(state.metricId, label = "")
    val friends = state.filters.scope == LeaderboardScope.Friends
    val span = stringResource(
        when (state.filters.period) {
            LeaderboardPeriod.Week -> if (friends) R.string.leaderboards_week_friends else R.string.leaderboards_period_week
            LeaderboardPeriod.AllTime -> if (friends) R.string.leaderboards_all_friends else R.string.leaderboards_period_all
        },
    )
    Column {
        Box(Modifier.fillMaxWidth().clipToBounds()) {
            if (cover != null) GameBackdrop(cover) else Box(Modifier.matchParentSize().heroDots(PLAIN_DOT_ALPHA))
            Column(Modifier.padding(top = 8.dp, bottom = if (game == null) 48.dp else 32.dp), verticalArrangement = Arrangement.spacedBy(28.dp)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .then(
                            if (game != null) {
                                Modifier.clickable(onClickLabel = stringResource(R.string.leaderboards_open_game)) { onGameClick(game.id) }
                            } else {
                                Modifier
                            },
                        )
                        .padding(start = 16.dp, end = 16.dp, top = 8.dp),
                    verticalAlignment = Alignment.Bottom,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    if (cover != null) {
                        GameCover(
                            url = cover,
                            width = 56.dp,
                            cornerRadius = 4.dp,
                            classic = game?.id?.substringBefore(':') == LibraryGame.CLASSICS_SHOP,
                            modifier = Modifier.dropShadow(
                                RowShape,
                                Shadow(radius = 10.dp, color = Color(0x80000000), spread = (-2).dp, offset = DpOffset(0.dp, 8.dp)),
                            ),
                        )
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            game?.title ?: metricName,
                            style = MaterialTheme.typography.headlineMedium.copy(lineHeight = 34.sp),
                            fontWeight = FontWeight.Bold,
                            color = Color.White,
                            modifier = Modifier.semantics { heading() },
                        )
                        Text(
                            if (game == null) span else "$metricName ${span.replaceFirstChar(Char::lowercase)}",
                            style = MaterialTheme.typography.titleSmall,
                            color = HydraColors.Muted,
                        )
                    }
                }
                content()
            }
        }
        HydraDivider(color = HydraColors.Border)
    }
}

@Composable
private fun BoxScope.GameBackdrop(coverUrl: String) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        NetworkImage(
            url = coverUrl,
            contentDescription = null,
            alignment = BackdropAlignment,
            placeholderColor = Color.Transparent,
            colorFilter = remember { ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(BACKDROP_SATURATION) }) },
            modifier = Modifier
                .matchParentSize()
                .graphicsLayer {
                    scaleX = BACKDROP_SCALE
                    scaleY = BACKDROP_SCALE
                    alpha = BACKDROP_ALPHA
                }
                .blur(BackdropBlur),
        )
    }
    val page = HydraColors.Background
    Box(
        Modifier
            .matchParentSize()
            .background(Brush.verticalGradient(*BackdropShade.shading(page)))
            .heroDots(COVER_DOT_ALPHA)
            .drawBehind {
                val height = TopFadeHeight.toPx()
                drawRect(Brush.verticalGradient(*TopFade.shading(page), endY = height), size = Size(size.width, height))
            },
    )
}

private fun List<Pair<Float, Float>>.shading(color: Color) = map { (stop, alpha) -> stop to color.copy(alpha = alpha) }.toTypedArray()

private fun Modifier.heroDots(alpha: Float): Modifier = drawBehind {
    val step = DotSpacing.toPx()
    val radius = DotRadius.toPx()
    val color = Color.White.copy(alpha = alpha)
    var y = step / 2
    while (y < size.height) {
        var x = step / 2
        while (x < size.width) {
            drawCircle(color, radius, Offset(x, y))
            x += step
        }
        y += step
    }
    val center = Offset(size.width / 2, size.height * GLOW_CENTER_Y)
    val reach = size.width * GLOW_HALF_WIDTH
    scale(1f, size.height * GLOW_HALF_HEIGHT / reach, center) {
        drawCircle(
            Brush.radialGradient(0f to HydraColors.Muted.copy(alpha = GLOW_ALPHA), GLOW_FADE_END to Color.Transparent, center = center, radius = reach),
            reach,
            center,
        )
    }
}

private fun LazyListScope.rankingRows(
    players: List<LeaderboardEntry>,
    metric: LeaderboardMetric,
    mine: LeaderboardEntry?,
    extraRows: Int,
    onClick: (LeaderboardEntry) -> Unit,
    onReport: ((LeaderboardEntry) -> Unit)?,
    onShowMore: () -> Unit,
) {
    val shown = players.shownRows(mine?.rank, extraRows)
    val best = players.first().value
    item(key = "ranking") {
        Text(
            stringResource(R.string.leaderboards_ranking),
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.Bold,
            color = HydraColors.Muted,
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp).semantics { heading() },
        )
    }
    itemsIndexed(shown, key = { _, entry -> "player-${entry.user.id}" }) { index, entry ->
        val isViewer = entry.user.id == mine?.user?.id
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (index > 0 && entry.rank > shown[index - 1].rank + 1) RankGapMarker()
            PlayerRow(
                entry = entry,
                value = metricValue(metric, entry.value),
                share = if (best > 0) (entry.value / best).toFloat().coerceIn(0f, 1f) else 0f,
                isViewer = isViewer,
                onClick = { onClick(entry) },
                onLongClick = onReport?.takeIf { !isViewer }?.let { { it(entry) } },
            )
        }
    }
    if (shown.size < players.size) {
        item(key = "more") {
            Box(Modifier.fillMaxWidth().padding(top = 8.dp), contentAlignment = Alignment.Center) {
                HydraButton(
                    text = stringResource(R.string.leaderboards_load_more),
                    onClick = onShowMore,
                    style = HydraButtonStyle.Outline,
                    height = 40.dp,
                )
            }
        }
    }
}

@Composable
private fun PlayerRow(
    entry: LeaderboardEntry,
    value: String,
    share: Float,
    isViewer: Boolean,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)?,
) {
    val stacked = isLargeText()
    val pillOverflow = ((LocalDensity.current.fontScale - 1f) * PILL_TEXT_HEIGHT).coerceAtLeast(0f).dp
    val amount = @Composable { modifier: Modifier ->
        Text(
            value,
            style = MaterialTheme.typography.titleSmall,
            fontWeight = FontWeight.Bold,
            color = HydraColors.Muted,
            textAlign = if (stacked) TextAlign.Start else TextAlign.End,
            modifier = modifier,
        )
    }
    Box {
        Row(
            modifier = Modifier
                .padding(top = 8.dp)
                .fillMaxWidth()
                .heightIn(min = ROW_HEIGHT.dp)
                .clip(RowShape)
                .background(if (isViewer) RowHighlight else RowSurface)
                .border(1.dp, RowOutline, RowShape)
                .combinedClickable(onClick = onClick, onLongClick = onLongClick)
                .semantics { stateDescription = rankText(entry.rank) }
                .padding(start = 12.dp, end = 16.dp, top = 4.dp + pillOverflow, bottom = if (stacked) 8.dp else 0.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            UserAvatar(user = entry.user.toSummary(), size = 32.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        entry.user.displayName,
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = FontWeight.Bold,
                        color = HydraColors.Muted,
                        maxLines = if (stacked) 2 else 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (isViewer) YouChip()
                }
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(3.dp)
                        .clip(CircleShape)
                        .background(HydraColors.Muted.copy(alpha = 0.16f))
                        .drawBehind {
                            val color = HydraColors.Muted.copy(alpha = if (isViewer) 0.85f else 0.45f)
                            drawRoundRect(color, size = Size(size.width * share, size.height), cornerRadius = CornerRadius(size.height / 2))
                        },
                )
                if (stacked) amount(Modifier)
            }
            if (!stacked) amount(Modifier.widthIn(min = 56.dp))
        }
        RankPill(entry.rank, Modifier.offset(x = 8.dp, y = (-3).dp).clearAndSetSemantics {})
    }
}

@Composable
private fun RankPill(rank: Int, modifier: Modifier) {
    val medal = RankMedal.of(rank)
    Text(
        rankText(rank),
        style = MaterialTheme.typography.labelSmall,
        fontWeight = FontWeight.Bold,
        color = if (medal != null) MedalInk else HydraColors.Body,
        maxLines = 1,
        modifier = modifier
            .background(HydraColors.Background, CircleShape)
            .padding(2.dp)
            .then(if (medal != null) Modifier.background(medal.shine(), CircleShape) else Modifier.background(HydraColors.SurfaceLow, CircleShape))
            .border(1.dp, RowHighlight, CircleShape)
            .padding(horizontal = 8.dp, vertical = 1.dp),
    )
}

@Composable
private fun EmptyBoard(
    state: BoardUiState,
    onFindFriends: () -> Unit,
    onLibraryClick: () -> Unit,
    onGameClick: (String) -> Unit,
    onSeeGlobal: () -> Unit,
    onSeeAllTime: () -> Unit,
) {
    val game = state.game
    val friends = state.filters.scope == LeaderboardScope.Friends
    when {
        friends && game != null -> BoardEmpty(
            title = stringResource(R.string.leaderboards_empty_game_friends_title),
            message = stringResource(R.string.leaderboards_empty_game_friends_message),
            action = stringResource(R.string.leaderboards_see_global),
            onAction = onSeeGlobal,
        )
        friends -> BoardEmpty(
            title = stringResource(R.string.leaderboards_empty_friends_title),
            message = stringResource(R.string.leaderboards_empty_friends_message),
            action = stringResource(R.string.leaderboards_find_friends),
            onAction = onFindFriends,
        )
        state.filters.period == LeaderboardPeriod.Week -> BoardEmpty(
            title = stringResource(R.string.leaderboards_empty_week_title),
            message = stringResource(R.string.leaderboards_empty_week_message),
            action = stringResource(R.string.leaderboards_see_all_time),
            onAction = onSeeAllTime,
        )
        game != null -> BoardEmpty(
            title = stringResource(R.string.leaderboards_empty_all_title),
            message = stringResource(R.string.leaderboards_empty_all_game_message),
            action = stringResource(R.string.leaderboards_open_game),
            onAction = { onGameClick(game.id) },
        )
        else -> BoardEmpty(
            title = stringResource(R.string.leaderboards_empty_all_title),
            message = stringResource(R.string.leaderboards_empty_all_library_message),
            action = stringResource(R.string.leaderboards_go_to_library),
            onAction = onLibraryClick,
        )
    }
}
