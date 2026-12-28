package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.HeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.heroScrollFade
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.OverlineStyle
import gg.hydralauncher.mobile.core.model.Game

/** Shared chrome of the game's "See all" pages: artwork hero, progress ring, grouped rows. */

private val SubpageHeroHeight = 232.dp

/** Scroll at which the hero is under the top bar: the artwork has faded out and the bar turns solid. */
private val SubpageHeroCollapse = SubpageHeroHeight - 96.dp
private val SubpageHeroAlignment = BiasAlignment(0f, -0.45f)

/** Roughly the overline and logo together; they fade out as they slide under the top bar. */
private val SubpageHeroTextHeight = 96.dp
private val SubpageHeroTextTop = SubpageHeroHeight - 12.dp - SubpageHeroTextHeight
private val RingTrack = Color(0x1AFFFFFF)

/**
 * Artwork with an uppercase [overline] ("ACHIEVEMENTS") above the game logo, fading into the page.
 * The artwork stays pinned and fades out as the list scrolls; the text scrolls away, fading as it
 * slides under the top [bar].
 */
@Composable
internal fun SubpageHero(game: Game, overline: String, bar: HeroBarState, modifier: Modifier = Modifier) {
    Box(
        modifier
            .fillMaxWidth()
            .height(SubpageHeroHeight),
    ) {
        Box(Modifier.fillMaxSize().heroScrollFade(bar::scrolled, SubpageHeroCollapse)) {
            NetworkImage(
                url = game.heroUrl ?: game.coverUrl,
                contentDescription = null,
                alignment = SubpageHeroAlignment,
                modifier = Modifier.fillMaxSize(),
            )
            // Status bar scrim stays with the artwork.
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Brush.verticalGradient(0f to Color(0x99151515), 0.32f to Color.Transparent)),
            )
        }
        // The bottom fade rides with the item, so the artwork always melts into the content.
        Box(
            Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        0f to Color.Transparent,
                        0.32f to Color(0x0D151515),
                        0.62f to Color(0x59151515),
                        1f to HydraColors.Background,
                    ),
                ),
        )
        Column(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .padding(start = 16.dp, end = 16.dp, bottom = 12.dp)
                .graphicsLayer { alpha = 1f - bar.slidUnder(SubpageHeroTextTop, SubpageHeroTextHeight) },
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(
                overline.uppercase(),
                style = OverlineStyle,
                color = HydraColors.Body,
                modifier = Modifier.semantics { heading() },
            )
            if (game.logoUrl != null) {
                AsyncImage(
                    model = game.logoUrl,
                    contentDescription = game.title,
                    contentScale = ContentScale.Fit,
                    alignment = Alignment.BottomStart,
                    modifier = Modifier.size(width = 176.dp, height = 72.dp),
                )
            } else {
                Text(
                    game.title,
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

/** 96dp ring with a rounded arc; [content] sits in the middle. */
@Composable
internal fun ProgressRing(
    progress: Float,
    modifier: Modifier = Modifier,
    size: Dp = 96.dp,
    strokeWidth: Dp = 8.dp,
    content: @Composable BoxScope.() -> Unit,
) {
    Box(modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke = strokeWidth.toPx()
            val inset = stroke / 2
            val arcSize = Size(this.size.width - stroke, this.size.height - stroke)
            drawArc(RingTrack, 0f, 360f, false, Offset(inset, inset), arcSize, style = Stroke(stroke))
            val sweep = 360f * progress.coerceIn(0f, 1f)
            if (sweep > 0f) {
                drawArc(HydraColors.Muted, -90f, sweep, false, Offset(inset, inset), arcSize, style = Stroke(stroke, cap = StrokeCap.Round))
            }
        }
        content()
    }
}

/**
 * One row of a card split across LazyColumn items: [isFirst] and [isLast] get the rounded
 * corners, and the 1dp border is drawn so the segments read as a single [HydraCard].
 */
internal fun Modifier.cardSegment(isFirst: Boolean, isLast: Boolean, radius: Dp = 8.dp): Modifier {
    val top = if (isFirst) radius else 0.dp
    val bottom = if (isLast) radius else 0.dp
    return this
        .clip(RoundedCornerShape(topStart = top, topEnd = top, bottomStart = bottom, bottomEnd = bottom))
        .background(HydraColors.SurfaceLow)
        .drawWithContent {
            drawContent()
            val stroke = 1.dp.toPx()
            val corner = radius.toPx()
            // Open ends extend past the bounds so the clip hides their corners.
            val start = if (isFirst) 0f else -corner * 2
            val end = if (isLast) size.height else size.height + corner * 2
            drawRoundRect(
                color = HydraColors.Border,
                topLeft = Offset(stroke / 2, start + stroke / 2),
                size = Size(size.width - stroke, end - start - stroke),
                cornerRadius = CornerRadius(corner),
                style = Stroke(stroke),
            )
        }
}

/**
 * [GameTopBar] over a [SubpageHero]: it fills in as the hero slides under it, then shows [title]
 * in place of the hero's overline, which has faded out by then.
 */
@Composable
internal fun SubpageTopBar(
    title: String,
    bar: HeroBarState,
    onBack: () -> Unit,
    action: @Composable (scrimAlpha: () -> Float) -> Unit = {},
) {
    GameTopBar(
        title = title,
        onBack = onBack,
        fill = { bar.fill(SubpageHeroHeight) },
        titleShown = { bar.title(SubpageHeroHeight) },
        action = action,
    )
}

/** Skeleton for the hero and summary while the game loads. */
@Composable
internal fun SubpageLoading() {
    val block = HydraColors.SurfaceLow
    Column(Modifier.fillMaxSize()) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(SubpageHeroHeight)
                .background(block),
        )
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(96.dp).background(block, RoundedCornerShape(48.dp)))
            Box(Modifier.fillMaxWidth().height(48.dp).background(block, RoundedCornerShape(8.dp)))
            repeat(4) {
                Box(Modifier.fillMaxWidth().height(76.dp).background(block, RoundedCornerShape(8.dp)))
            }
        }
    }
}

/** Stands in for the argument that [withEmphasis] styles, e.g. `stringResource(id, EMPHASIS_SLOT, total)`. */
internal const val EMPHASIS_SLOT = "\u0000"

/** Replaces [EMPHASIS_SLOT] in this formatted string with [value] in [style]. */
internal fun String.withEmphasis(value: String, style: SpanStyle): AnnotatedString = buildAnnotatedString {
    val parts = this@withEmphasis.split(EMPHASIS_SLOT, limit = 2)
    append(parts[0])
    withStyle(style) { append(value) }
    if (parts.size > 1) append(parts[1])
}
