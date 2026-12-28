package gg.hydralauncher.mobile.feature.recompilations

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.mikepenz.markdown.compose.MarkdownElement
import com.mikepenz.markdown.m3.Markdown
import com.mikepenz.markdown.m3.markdownColor
import com.mikepenz.markdown.m3.markdownTypography
import com.mikepenz.markdown.model.State
import gg.hydralauncher.mobile.core.designsystem.component.BannerBackground
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarRow
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.RecompilationDetails
import gg.hydralauncher.mobile.core.model.RecompilationTested
import gg.hydralauncher.mobile.core.model.TestedFeature
import gg.hydralauncher.mobile.core.model.TestedFeatureStatus
import gg.hydralauncher.mobile.core.ui.TestedMedal
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import gg.hydralauncher.mobile.core.ui.formatRating
import gg.hydralauncher.mobile.core.ui.testedLevelLabel
import java.text.DateFormat
import java.util.Date
import kotlinx.coroutines.launch
import org.intellij.markdown.MarkdownElementTypes
import org.intellij.markdown.MarkdownTokenTypes
import org.intellij.markdown.ast.ASTNode

private val CardShape = RoundedCornerShape(8.dp)
private const val README_PREVIEW_DP = 260
private const val NOTES_PREVIEW_DP = 140
private const val PREVIEW_BLOCKS = 8
private const val README_HEADER_KEY = "readme-header"
private const val README_BODY_KEY = "readme"
private val InvisibleNodes = setOf(MarkdownTokenTypes.EOL, MarkdownTokenTypes.WHITE_SPACE, MarkdownElementTypes.HTML_BLOCK)

@Composable
internal fun RecompilationScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onReviewsClick: (objectId: String, slug: String, name: String) -> Unit = { _, _, _ -> },
    viewModel: RecompilationViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val libraryEntry by viewModel.libraryEntry.collectAsStateWithLifecycle()
    val details = (state.details as? RecompLoad.Ready)?.value
    val releases = (state.releases as? RecompLoad.Ready)?.value
    val listState = rememberLazyListState()
    val scope = rememberCoroutineScope()
    var readmeExpandedChoice by rememberSaveable { mutableStateOf(false) }
    val readmeExpanded = readmeExpandedChoice && (state.readme as? RecompLoad.Ready)?.value != null
    val topInset = WindowInsets.statusBars.getTop(LocalDensity.current)
    val bringBack: (index: Int) -> Unit = { index ->
        scope.launch {
            listState.scrollToItem(index)
            listState.scrollBy(-topInset.toFloat())
        }
    }
    val keepInView: (key: Any) -> Unit = { key ->
        val item = listState.layoutInfo.visibleItemsInfo.firstOrNull { it.key == key }
        if (item != null && item.offset <= topInset) bringBack(item.index)
    }
    val collapseReadme = {
        readmeExpandedChoice = false
        val visible = listState.layoutInfo.visibleItemsInfo
        val body = visible.firstOrNull { it.key == README_BODY_KEY }
        val headerScrolledOff = visible.none { it.key == README_HEADER_KEY }
        if (body != null && headerScrolledOff) bringBack(body.index - 1) else keepInView(README_HEADER_KEY)
    }
    val barBottom = topInset + with(LocalDensity.current) { HydraTopBar.Height.roundToPx() }
    val insideReadmeText by remember(listState, barBottom) {
        derivedStateOf {
            val body = listState.layoutInfo.visibleItemsInfo.firstOrNull { it.key == README_BODY_KEY }
            body != null && body.offset < barBottom && body.offset + body.size > barBottom
        }
    }
    Box(Modifier.fillMaxSize()) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().background(HydraColors.Background),
            contentPadding = PaddingValues(bottom = 24.dp),
        ) {
            item(key = "hero") { Hero(details, onBack, libraryEntry) }
            when {
                state.details == RecompLoad.NotFound -> item(key = "missing") {
                    EmptyState(
                        icon = HydraIcons.Monitor,
                        title = stringResource(R.string.recomp_not_found_title),
                        message = stringResource(R.string.recomp_not_found_message),
                    )
                }
                state.details == RecompLoad.Failed -> item(key = "failed") {
                    EmptyState(
                        icon = HydraIcons.Monitor,
                        title = stringResource(R.string.recomp_error_title),
                        message = stringResource(R.string.recomp_error_message),
                        action = { HydraButton(text = stringResource(R.string.recomp_retry), onClick = viewModel::load, style = HydraButtonStyle.Outline, height = 40.dp) },
                    )
                }
                details == null -> item(key = "loading") {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        repeat(3) { Box(Modifier.fillMaxWidth().height(120.dp).clip(CardShape).background(HydraColors.SurfaceLow)) }
                    }
                }
                else -> {
                    item(key = "tabs") {
                        HydraTabRow(
                            tabs = listOf(
                                HydraTab(stringResource(R.string.recomp_tab_overview)),
                                HydraTab(stringResource(R.string.recomp_tab_releases), count = releases?.size?.takeIf { it > 0 }),
                            ),
                            selectedIndex = state.tab.ordinal,
                            onSelect = { viewModel.selectTab(RecompilationTab.entries[it]) },
                        )
                    }
                    when (state.tab) {
                        RecompilationTab.Overview -> {
                            item(key = "tested") { TestedCard(details.summary.tested, Modifier.padding(start = 16.dp, end = 16.dp, top = 20.dp)) }
                            item(key = "reviews") {
                                ReviewsCard(
                                    details = details,
                                    onClick = { onReviewsClick(details.summary.objectId, details.summary.slug, details.summary.name) },
                                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp),
                                )
                            }
                            item(key = README_HEADER_KEY) { ReadmeHeader(details, expanded = readmeExpanded, onCollapse = collapseReadme) }
                            item(key = README_BODY_KEY) {
                                ReadmeBody(
                                    readme = state.readme,
                                    expanded = readmeExpanded,
                                    onExpandedChange = { if (it) readmeExpandedChoice = true else collapseReadme() },
                                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp),
                                )
                            }
                            item(key = "about") {
                                AboutCard(details, onGameClick, Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp))
                            }
                        }
                        RecompilationTab.Releases -> when (val loaded = state.releases) {
                            RecompLoad.Loading -> item(key = "releases-loading") {
                                Box(Modifier.padding(16.dp).fillMaxWidth().height(120.dp).clip(CardShape).background(HydraColors.SurfaceLow))
                            }
                            RecompLoad.Failed, RecompLoad.NotFound -> item(key = "releases-failed") {
                                EmptyState(
                                    icon = HydraIcons.Download,
                                    title = stringResource(R.string.recomp_error_title),
                                    message = stringResource(R.string.recomp_error_message),
                                    action = { HydraButton(text = stringResource(R.string.recomp_retry), onClick = viewModel::loadReleases, style = HydraButtonStyle.Outline, height = 40.dp) },
                                )
                            }
                            is RecompLoad.Ready -> if (loaded.value.isEmpty()) {
                                item(key = "no-releases") {
                                    EmptyState(
                                        icon = HydraIcons.Download,
                                        title = stringResource(R.string.recomp_no_releases_title),
                                        message = stringResource(R.string.recomp_no_releases_message),
                                    )
                                }
                            } else {
                                items(loaded.value, key = { releaseKey(it) }, contentType = { "release" }) { entry ->
                                    ReleaseCard(
                                        entry = entry,
                                        onCollapse = { keepInView(releaseKey(entry)) },
                                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        AnimatedVisibility(
            visible = readmeExpanded && state.tab == RecompilationTab.Overview && insideReadmeText,
            enter = fadeIn(),
            exit = fadeOut(),
        ) {
            if (details != null) ReadmeTopBar(details, onBack, collapseReadme)
        }
    }
}

@Composable
private fun Hero(details: RecompilationDetails?, onBack: () -> Unit, libraryEntry: LibraryGame? = null) {
    Box(Modifier.fillMaxWidth()) {
        BannerBackground(
            url = details?.heroUrl,
            scrim = Brush.verticalGradient(listOf(Color(0x66151515), Color(0xE6151515), HydraColors.Background)),
            imageAlpha = 0.7f,
        )
        Column(Modifier.padding(bottom = 20.dp)) {
            HydraTopBarRow {
                HydraTopBarButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.recomp_back),
                    onClick = onBack,
                )
            }
            if (details != null) {
                Row(
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    NetworkImage(
                        url = details.summary.iconUrl,
                        contentDescription = null,
                        modifier = Modifier.size(72.dp).clip(RoundedCornerShape(12.dp)),
                        placeholderColor = HydraColors.SurfaceHighest,
                    )
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(details.summary.name, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold)
                        Text(
                            stringResource(R.string.recomp_by, details.summary.author),
                            style = MaterialTheme.typography.bodySmall,
                            color = HydraColors.Body,
                        )
                        libraryEntry?.let { entry ->
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Icon(HydraIcons.Clock, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
                                Text(
                                    if (entry.playtimeMinutes <= 0) {
                                        stringResource(R.string.recomp_not_played, details.gameTitle)
                                    } else {
                                        stringResource(R.string.recomp_played_for, formatPlaytime(entry.playtimeMinutes))
                                    },
                                    style = MaterialTheme.typography.bodySmall,
                                    color = HydraColors.Secondary,
                                )
                            }
                        }
                    }
                }
                Text(
                    stringResource(R.string.recomp_pc_note),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
                )
            }
        }
    }
}

@Composable
private fun ReviewsCard(details: RecompilationDetails, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionTitle(stringResource(R.string.recomp_reviews))
        HydraCard(Modifier.fillMaxWidth(), onClick = onClick, contentPadding = PaddingValues(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(HydraIcons.StarFilled, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(18.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        details.averageScore?.let(::formatRating) ?: stringResource(R.string.recomp_reviews_none),
                        style = MaterialTheme.typography.titleSmall,
                    )
                    Text(
                        pluralStringResource(R.plurals.recomp_reviews_count, details.reviewCount, details.reviewCount),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                    )
                }
                Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
            }
        }
    }
}

@Composable
private fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(text, style = MaterialTheme.typography.titleMedium, modifier = modifier.semantics { heading() })
}

@Composable
private fun TestedCard(tested: RecompilationTested, modifier: Modifier = Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionTitle(stringResource(R.string.recomp_tested_title))
        HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                TestedMedal(tested.level, size = 28.dp)
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(testedLevelLabel(tested.level), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
                    Text(
                        pluralStringResource(R.plurals.recomp_features_work, tested.workingCount, tested.workingCount, tested.features.size),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Body,
                    )
                }
            }
            if (tested.features.isNotEmpty()) {
                HydraDivider(modifier = Modifier.padding(vertical = 14.dp))
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    tested.features.forEach { (feature, status) -> FeatureRow(feature, status) }
                }
            }
        }
    }
}

@Composable
private fun FeatureRow(feature: TestedFeature, status: TestedFeatureStatus) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        val works = status == TestedFeatureStatus.Works
        Box(
            modifier = Modifier
                .size(20.dp)
                .clip(RoundedCornerShape(50))
                .background(if (works) HydraColors.Muted else HydraColors.Border),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                when (status) {
                    TestedFeatureStatus.Works -> HydraIcons.Check
                    TestedFeatureStatus.Testing -> HydraIcons.Clock
                    TestedFeatureStatus.Unsupported -> HydraIcons.Close
                },
                contentDescription = null,
                tint = if (works) HydraColors.Background else HydraColors.Secondary,
                modifier = Modifier.size(12.dp),
            )
        }
        Text(
            stringResource(
                when (feature) {
                    TestedFeature.Launch -> R.string.recomp_feature_launch
                    TestedFeature.Playtime -> R.string.recomp_feature_playtime
                    TestedFeature.CloudSaves -> R.string.recomp_feature_cloud_saves
                    TestedFeature.Controller -> R.string.recomp_feature_controller
                },
            ),
            style = MaterialTheme.typography.bodyMedium,
            color = if (works) HydraColors.Muted else HydraColors.Secondary,
            modifier = Modifier.weight(1f),
        )
        if (status == TestedFeatureStatus.Testing) {
            Text(stringResource(R.string.recomp_feature_testing), style = MaterialTheme.typography.labelSmall, color = HydraColors.Secondary)
        }
    }
}

@Composable
private fun ReadmeTopBar(details: RecompilationDetails, onBack: () -> Unit, onCollapse: () -> Unit) {
    HydraTopAppBar(
        title = stringResource(R.string.recomp_readme),
        subtitle = details.repositoryName.takeIf { it.isNotBlank() }?.let { stringResource(R.string.recomp_readme_from, it) },
        navigationIcon = {
            HydraTopBarButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.recomp_back),
                onClick = onBack,
            )
        },
        actions = {
            Row(
                modifier = Modifier.padding(start = 8.dp, end = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                details.repositoryUrl?.let { GitHubButton(it) }
                CollapseReadmeButton(onCollapse)
            }
        },
    )
}

@Composable
private fun CollapseReadmeButton(onClick: () -> Unit) {
    HydraIconButton(
        icon = HydraIcons.ChevronUp,
        contentDescription = stringResource(R.string.recomp_show_less),
        onClick = onClick,
        size = 36.dp,
        iconSize = 18.dp,
        tint = HydraColors.Muted,
    )
}

@Composable
private fun GitHubButton(url: String) {
    val uriHandler = LocalUriHandler.current
    HydraButton(
        text = stringResource(R.string.recomp_github),
        onClick = { uriHandler.openUri(url) },
        style = HydraButtonStyle.Outline,
        height = 36.dp,
    )
}

@Composable
private fun ReadmeHeader(details: RecompilationDetails, expanded: Boolean, onCollapse: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 16.dp, end = 16.dp, top = 24.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(Modifier.weight(1f)) {
            SectionTitle(stringResource(R.string.recomp_readme))
            if (details.repositoryName.isNotBlank()) {
                Text(
                    stringResource(R.string.recomp_readme_from, details.repositoryName),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        details.repositoryUrl?.let { GitHubButton(it) }
        if (expanded) CollapseReadmeButton(onCollapse)
    }
}

@Composable
private fun ReadmeBody(
    readme: RecompLoad<MarkdownDocument?>,
    expanded: Boolean,
    onExpandedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(modifier) {
        val document = (readme as? RecompLoad.Ready)?.value
        when {
            readme == RecompLoad.Loading -> Box(Modifier.fillMaxWidth().height(160.dp).clip(CardShape).background(HydraColors.SurfaceLow))
            document == null -> Text(
                stringResource(R.string.recomp_readme_unavailable),
                style = MaterialTheme.typography.bodyMedium,
                color = HydraColors.Secondary,
            )
            else -> CollapsibleMarkdown(
                document = document,
                previewDp = README_PREVIEW_DP,
                expandLabel = stringResource(R.string.recomp_readme_show_full),
                collapseLabel = stringResource(R.string.recomp_show_less),
                expanded = expanded,
                onExpandedChange = onExpandedChange,
            )
        }
    }
}

@Composable
private fun CollapsibleMarkdown(
    document: MarkdownDocument,
    previewDp: Int,
    expandLabel: String,
    collapseLabel: String,
    expanded: Boolean,
    onExpandedChange: (Boolean) -> Unit,
    fadeColor: Color = HydraColors.Background,
) {
    var tallerThanPreview by rememberSaveable(document) { mutableStateOf(false) }
    val previewPx = with(LocalDensity.current) { previewDp.dp.roundToPx() }
    val parsed = document.state as? State.Success
    val previewNodes = remember(parsed) { parsed?.let(::previewNodes) }
    val truncated = remember(parsed, previewNodes) {
        parsed != null && previewNodes != null && parsed.node.children.drop(previewNodes.size).any { it.type !in InvisibleNodes }
    }
    val overflows = tallerThanPreview || truncated
    val collapsed = overflows && !expanded
    Column {
        Box(Modifier.fillMaxWidth().then(if (collapsed) Modifier.heightIn(max = previewDp.dp).clipToBounds() else Modifier)) {
            Box(
                Modifier
                    .wrapContentHeight(Alignment.Top, unbounded = true)
                    .onSizeChanged { if (it.height > previewPx) tallerThanPreview = true },
            ) { HydraMarkdown(document, if (expanded) null else previewNodes) }
            if (collapsed) {
                Box(
                    Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .height(64.dp)
                        .background(Brush.verticalGradient(listOf(Color.Transparent, fadeColor))),
                )
            }
        }
        if (overflows) {
            HydraButton(
                text = if (expanded) collapseLabel else expandLabel,
                onClick = { onExpandedChange(!expanded) },
                style = HydraButtonStyle.Outline,
                height = 40.dp,
                modifier = Modifier.align(Alignment.CenterHorizontally).padding(top = 8.dp),
            )
        }
    }
}

private fun previewNodes(state: State.Success): List<ASTNode> {
    var blocks = 0
    return state.node.children.takeWhile { node ->
        val keep = blocks < PREVIEW_BLOCKS
        if (node.type !in InvisibleNodes) blocks++
        keep
    }
}

@Composable
private fun HydraMarkdown(document: MarkdownDocument, nodes: List<ASTNode>?) {
    val type = MaterialTheme.typography
    val body = type.bodyMedium.copy(color = HydraColors.Body)
    CompositionLocalProvider(LocalUriHandler provides InertUriHandler) {
        Markdown(
            state = document.state,
            colors = markdownColor(
                text = HydraColors.Body,
                codeBackground = HydraColors.SurfaceLow,
                inlineCodeBackground = HydraColors.SurfaceLow,
                dividerColor = HydraColors.Border,
                tableBackground = HydraColors.SurfaceLow,
            ),
            typography = markdownTypography(
                h1 = type.titleLarge.copy(color = HydraColors.Muted, fontWeight = FontWeight.SemiBold),
                h2 = type.titleMedium.copy(color = HydraColors.Muted, fontWeight = FontWeight.SemiBold),
                h3 = type.titleSmall.copy(color = HydraColors.Muted, fontWeight = FontWeight.SemiBold),
                h4 = type.bodyLarge.copy(color = HydraColors.Muted, fontWeight = FontWeight.SemiBold),
                h5 = type.bodyMedium.copy(color = HydraColors.Muted, fontWeight = FontWeight.SemiBold),
                h6 = type.bodySmall.copy(color = HydraColors.Muted, fontWeight = FontWeight.SemiBold),
                text = body,
                paragraph = body,
                bullet = body,
                list = body,
                ordered = body,
                quote = body.copy(color = HydraColors.Secondary),
                code = type.bodySmall.copy(color = HydraColors.Muted),
                inlineCode = type.bodySmall.copy(color = HydraColors.Muted),
                textLink = TextLinkStyles(style = SpanStyle(color = HydraColors.Body)),
            ),
            modifier = Modifier.fillMaxWidth(),
            imageTransformer = MarkdownImages,
            success = { state, components, modifier ->
                Column(modifier) {
                    (nodes ?: state.node.children).forEach { node ->
                        if (node.type != MarkdownElementTypes.HTML_BLOCK) MarkdownElement(node, components, state.content)
                    }
                }
            },
        )
    }
}

private object InertUriHandler : UriHandler {
    override fun openUri(uri: String) = Unit
}

@Composable
private fun AboutCard(details: RecompilationDetails, onGameClick: (String) -> Unit, modifier: Modifier = Modifier) {
    val uriHandler = LocalUriHandler.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionTitle(stringResource(R.string.recomp_about))
        HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                AboutRow(HydraIcons.Gamepad, stringResource(R.string.recomp_about_game), details.gameTitle) {
                    onGameClick(Game.id(LAUNCHBOX, details.summary.objectId))
                }
                details.versionName?.let { version ->
                    val released = details.releasedAt?.let { DateFormat.getDateInstance(DateFormat.MEDIUM).format(Date(it)) }
                    AboutRow(HydraIcons.Sync, stringResource(R.string.recomp_about_version), listOfNotNull(version, released).joinToString(" · "))
                }
                if (details.systems.isNotEmpty()) {
                    AboutRow(HydraIcons.Monitor, stringResource(R.string.recomp_about_systems), details.systems.map { systemName(it) }.joinToString(", "))
                }
                details.license?.let { AboutRow(HydraIcons.Info, stringResource(R.string.recomp_about_license), it) }
                details.romRequirement?.let { AboutRow(HydraIcons.Folder, stringResource(R.string.recomp_about_rom), it) }
                details.repositoryUrl?.let { url ->
                    HydraDivider()
                    AboutRow(HydraIcons.ExternalLink, stringResource(R.string.recomp_github_repository), details.repositoryName) { uriHandler.openUri(url) }
                }
            }
        }
        if (details.romRequirement != null) {
            Text(stringResource(R.string.recomp_own_copy_note), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
    }
}

@Composable
private fun AboutRow(icon: ImageVector, label: String, value: String, onClick: (() -> Unit)? = null) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(4.dp))
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(16.dp).padding(top = 1.dp))
        Text(label, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold, color = HydraColors.Muted)
        Text(
            value,
            style = MaterialTheme.typography.bodySmall,
            color = if (onClick != null) HydraColors.Muted else HydraColors.Body,
            modifier = Modifier.weight(1f),
            textAlign = TextAlign.End,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun systemName(system: String): String = when (system) {
    "windows" -> stringResource(R.string.recomp_system_windows)
    "linux" -> stringResource(R.string.recomp_system_linux)
    "macos" -> stringResource(R.string.recomp_system_macos)
    else -> system
}

@Composable
private fun ReleaseCard(entry: ReleaseEntry, onCollapse: () -> Unit, modifier: Modifier = Modifier) {
    val release = entry.release
    var expanded by rememberSaveable { mutableStateOf(false) }
    HydraCard(modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(release.title, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f, fill = false))
            if (release.isLatest) {
                Text(
                    stringResource(R.string.recomp_latest),
                    style = MaterialTheme.typography.labelSmall,
                    color = HydraColors.Muted,
                    modifier = Modifier.clip(RoundedCornerShape(50)).background(HydraColors.Border).padding(horizontal = 8.dp, vertical = 2.dp),
                )
            }
        }
        release.publishedAt?.let {
            Text(
                DateFormat.getDateInstance(DateFormat.MEDIUM).format(Date(it)),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(top = 4.dp),
            )
        }
        Box(Modifier.padding(top = 12.dp)) {
            val notes = entry.notes
            if (notes == null) {
                Text(stringResource(R.string.recomp_no_release_notes), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
            } else {
                CollapsibleMarkdown(
                    document = notes,
                    previewDp = NOTES_PREVIEW_DP,
                    expandLabel = stringResource(R.string.recomp_show_more),
                    collapseLabel = stringResource(R.string.recomp_show_less),
                    expanded = expanded,
                    onExpandedChange = {
                        expanded = it
                        if (!it) onCollapse()
                    },
                    fadeColor = HydraColors.SurfaceLow,
                )
            }
        }
    }
}

private const val LAUNCHBOX = "launchbox"

private fun releaseKey(entry: ReleaseEntry) = "release-${entry.release.tag}"
