package com.vikstudios.artura.core

import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.runtime.CompositionLocalProvider
import android.annotation.SuppressLint
import android.os.Build
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import coil.imageLoader
import coil.memory.MemoryCache
import coil.request.ImageRequest
import com.vikstudios.artura.app.FullScreenCover
import com.vikstudios.artura.app.LocalPro
import com.vikstudios.artura.onboarding.PaywallScreen
import com.vikstudios.artura.services.Analytics
import kotlinx.coroutines.delay

// MARK: - Press feedback

/** Clickable without ripple, shrinking slightly while pressed, with a light haptic (iOS `.pressable`). */
@SuppressLint("ModifierFactoryUnreferencedReceiver")
fun Modifier.pressable(
    scale: Float = 0.97f,
    enabled: Boolean = true,
    haptic: Boolean = true,
    onClick: () -> Unit,
): Modifier = composedPressable(scale, enabled, haptic, onClick)

@Composable
private fun pressState(source: MutableInteractionSource, haptic: () -> Unit): Boolean {
    val pressed by source.collectIsPressedAsState()
    LaunchedEffect(pressed) { if (pressed) haptic() }
    return pressed
}

private fun Modifier.composedPressable(scale: Float, enabled: Boolean, haptic: Boolean, onClick: () -> Unit): Modifier =
    composed {
        val source = remember { MutableInteractionSource() }
        val pressed = pressState(source) { if (haptic) Haptics.tap() }
        val s by animateFloatAsState(if (pressed) scale else 1f, Anim.snappy(), label = "press")
        Modifier
            .graphicsLayer { scaleX = s; scaleY = s }
            .clickable(interactionSource = source, indication = null, enabled = enabled, onClick = onClick)
    }

// MARK: - Buttons

/** Colors are getters so they follow `Palette.isDark` (enum entries are built only once). */
enum class PillStyle {
    Primary, Secondary, Dark;

    val fill: Color get() = when (this) {
        Primary -> Palette.blue
        Secondary -> Palette.card
        Dark -> Palette.ink
    }
    val lip: Color get() = when (this) {
        Primary -> Palette.blueDark
        Secondary -> Palette.lip
        Dark -> if (Palette.isDark) hexColor(0xC9C2BC) else Color.Black
    }
    val foreground: Color get() = when (this) {
        Primary -> Color.White
        Secondary -> Palette.ink
        Dark -> Palette.bg
    }
}

/** Pill button with a bottom lip: it presses down on touch, with haptic feedback. */
@Composable
fun PillButton(
    title: String,
    modifier: Modifier = Modifier,
    style: PillStyle = PillStyle.Primary,
    fill: Color = style.fill,
    lip: Color = style.lip,
    foreground: Color = style.foreground,
    height: Dp = 56.dp,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    PillButton(modifier, style, fill, lip, height, enabled, onClick) {
        Text(title, style = AType.bodyStrong, color = foreground, textAlign = TextAlign.Center, maxLines = 3)
    }
}

@Composable
fun PillButton(
    modifier: Modifier = Modifier,
    style: PillStyle = PillStyle.Primary,
    fill: Color = style.fill,
    lip: Color = style.lip,
    height: Dp = 56.dp,
    enabled: Boolean = true,
    onClick: () -> Unit,
    content: @Composable RowScope.() -> Unit,
) {
    val source = remember { MutableInteractionSource() }
    val pressed = pressState(source) { Haptics.press() }
    val y by animateDpAsState(if (pressed) 3.dp else 0.dp, Anim.snappy(), label = "pill")
    Box(
        modifier
            .fillMaxWidth()
            .clickable(interactionSource = source, indication = null, enabled = enabled, onClick = onClick)
    ) {
        // The button grows with large text: `height` is its smallest.
        Box(Modifier.matchParentSize().padding(top = 3.dp).clip(CircleShape).background(lip))
        Row(
            Modifier.fillMaxWidth().padding(bottom = 3.dp).heightIn(min = height).offset(y = y).clip(CircleShape).background(fill).padding(horizontal = 20.dp),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
            content = content,
        )
    }
}

@Composable
fun TextLinkButton(title: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(modifier.fillMaxWidth().heightIn(min = 48.dp).pressable(onClick = onClick), contentAlignment = Alignment.Center) {
        Text(title, style = figtree(15, FontWeight.SemiBold), color = Palette.blueText, textAlign = TextAlign.Center)
    }
}

// MARK: - Small elements

@Composable
fun TagPill(text: String, fill: Color = Palette.yellow, foreground: Color = hexColor(0x2D2C2B)) {
    Text(
        text, style = figtree(13, FontWeight.SemiBold), color = foreground,
        modifier = Modifier.clip(CircleShape).background(fill).padding(horizontal = 10.dp, vertical = 4.dp),
    )
}

@Composable
fun ProgressTrack(value: Double, modifier: Modifier = Modifier) {
    val v by animateFloatAsState(value.toFloat().coerceIn(0f, 1f), Anim.gentle(), label = "track")
    BoxWithConstraints(modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(Palette.line)) {
        Box(Modifier.width(maxOf(8.dp, maxWidth * v)).height(8.dp).clip(CircleShape).background(Palette.blue))
    }
}

@Composable
fun CheckBadge(color: Color = Palette.blue, size: Dp = 28.dp) {
    Box(Modifier.size(size).clip(CircleShape).background(color), contentAlignment = Alignment.Center) {
        Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(size * 0.6f))
    }
}

@Composable
fun StreakChip(days: Int) {
    Row(
        Modifier.height(36.dp).clip(CircleShape).background(Palette.bg).padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(Icons.Rounded.LocalFireDepartment, null, tint = Palette.orange, modifier = Modifier.size(20.dp))
        Text(if (days == 1) L("1 day") else L("%@ days", "$days"), style = figtree(14, FontWeight.SemiBold), color = Palette.ink, maxLines = 1)
    }
}

// MARK: - Selectable cards

/** Selectable answer row (onboarding questions). */
@Composable
fun OptionRow(title: String, selected: Boolean, subtitle: String? = null, onClick: () -> Unit) {
    val shape = RoundedCornerShape(16.dp)
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .pressable { Haptics.selection(); onClick() }
            .clip(shape)
            .background(if (selected) Palette.mistLight else Palette.card)
            .border(2.dp, if (selected) Palette.blue else Color.Transparent, shape)
            .padding(horizontal = 18.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = AType.bodyStrong, color = Palette.ink)
            if (subtitle != null) Text(subtitle, style = AType.caption, color = Palette.muted)
        }
        Spacer(Modifier.width(8.dp))
        AnimatedVisibility(selected, enter = scaleIn() + fadeIn(), exit = scaleOut() + fadeOut()) { CheckBadge() }
    }
}

/**
 * For whatever is placed on a picture or follows a finger: in Arabic and Hebrew, Compose would mirror the
 * offsets, but not the picture itself. Left stays left here.
 */
@Composable
fun PhysicalDirection(content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr, content = content)

// MARK: - Images

/** Drawable id of a bundled image ("art_nuit", "ill_hero"…), 0 if there is none. */
@SuppressLint("DiscouragedApi")
@Composable
fun drawableId(name: String): Int {
    val context = LocalContext.current
    return remember(name) { context.resources.getIdentifier(name, "drawable", context.packageName) }
}

/**
 * Artwork or illustration image, filled and cropped, with optional zoom on a point (0…1).
 * `name` is a bundled drawable name or an https address of the online catalog.
 */
@Composable
fun ArtImage(
    name: String,
    modifier: Modifier = Modifier,
    zoom: Float = 1f,
    anchor: Offset = Offset(0.5f, 0.5f),
    contentScale: ContentScale = ContentScale.Crop,
    small: Boolean = false,
) {
    Box(modifier.clipToBounds().background(Palette.card)) {
        val inner = Modifier.fillMaxSize().graphicsLayer {
            scaleX = zoom; scaleY = zoom
            transformOrigin = TransformOrigin(anchor.x, anchor.y)
        }
        if (name.startsWith("http")) {
            val url = if (small && name.endsWith("/large.jpg")) name.removeSuffix("large.jpg") + "thumb.jpg" else name
            val preview = if (!small && name.endsWith("/large.jpg")) name.removeSuffix("large.jpg") + "thumb.jpg" else null
            RemoteImage(url, inner, contentScale, placeholder = preview)
        } else {
            val id = drawableId(name)
            if (id != 0) Image(painterResource(id), null, inner, contentScale = contentScale)
        }
    }
}

/**
 * An image of the online catalog: a soft tint (or the smaller `placeholder` picture, fetched alongside),
 * then the picture fades in (memory + disk cache). Keeps retrying while on screen if the download fails.
 */
@Composable
fun RemoteImage(
    url: String,
    modifier: Modifier = Modifier,
    contentScale: ContentScale = ContentScale.Crop,
    placeholder: String? = null,
) {
    val context = LocalContext.current
    val inMemory = remember(url) { context.imageLoader.memoryCache?.get(MemoryCache.Key(url)) != null }
    var loaded by remember(url) { mutableStateOf(inMemory) }
    var failures by remember(url) { mutableIntStateOf(0) }
    var attempt by remember(url) { mutableIntStateOf(0) }
    LaunchedEffect(url, failures) {
        if (failures > 0) {
            delay(minOf(2000L shl (failures - 1).coerceAtMost(3), 15_000L))
            attempt = failures
        }
    }
    Box(modifier) {
        if (placeholder != null && !loaded) {
            AsyncImage(
                model = remember(placeholder) { ImageRequest.Builder(context).data(placeholder).build() },
                contentDescription = null,
                modifier = Modifier.matchParentSize(),
                contentScale = contentScale,
            )
        }
        AsyncImage(
            model = remember(url, attempt) {
                ImageRequest.Builder(context).data(url).crossfade(250)
                    .setParameter("attempt", attempt, memoryCacheKey = null).build()
            },
            contentDescription = null,
            modifier = Modifier.matchParentSize(),
            contentScale = contentScale,
            onSuccess = { loaded = true },
            onError = { failures++ },
        )
    }
}

// MARK: - Sky header (app screens)

@Composable
fun SkyHeader(height: Dp = 196.dp, content: @Composable () -> Unit) {
    val drift by rememberInfiniteTransition(label = "sky").animateFloat(
        0f, 1f, infiniteRepeatable(tween(4000), RepeatMode.Reverse), label = "drift")
    BoxWithConstraints(Modifier.fillMaxWidth().height(height).clip(ArcHeaderShape).background(Palette.sky)) {
        // Wider than a phone: the clouds on the right stay at the edge.
        val more = (maxWidth - 440.dp).coerceAtLeast(0.dp)
        Box(Modifier.offset(x = (244 + 14 * drift).dp + more * 0.8f, y = 52.dp).size(70.dp, 26.dp).clip(CircleShape).background(Palette.skyLight))
        Box(Modifier.offset(x = (-30).dp, y = height - 64.dp).size(120.dp).clip(CircleShape).background(Palette.cloud))
        Box(Modifier.offset(x = 290.dp + more, y = height - 58.dp).size(110.dp).clip(CircleShape).background(Palette.cloud))
        Box(Modifier.offset(x = 350.dp + more, y = height - 76.dp).size(90.dp).clip(CircleShape).background(Palette.cloud))
        Box(Modifier.fillMaxHeight().pageColumn()) { content() }
    }
}

// MARK: - Staggered appearance

/** Fades the element in from below, with a delay (for staggered reveals). */
fun Modifier.appearUp(delay: Double = 0.0): Modifier = composed {
    var shown by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay((delay * 500).toLong())
        shown = true
    }
    val a by animateFloatAsState(if (shown) 1f else 0f, tween(200), label = "appear")
    Modifier.graphicsLayer { alpha = a; translationY = (1 - a) * 6.dp.toPx() }
}

// MARK: - Artura Pro lock

/**
 * Blurs a screen reserved for Artura Pro and puts a padlock card over it, with the way to the paywall
 * (iOS `.proLocked`). Does nothing for subscribers.
 */
@Composable
fun ProLocked(title: String, message: (trialDays: Int?) -> String, content: @Composable () -> Unit) {
    val locked = !LocalPro.current.isPro
    val pro = LocalPro.current
    var showPaywall by remember { mutableStateOf(false) }

    Box(Modifier.fillMaxSize()) {
        Box(if (locked) Modifier.fillMaxSize().blur(9.dp).clearAndSetSemantics {} else Modifier.fillMaxSize()) { content() }
        if (locked) {
            LaunchedEffect(Unit) { Analytics.track("pro_lock_viewed", mapOf("title" to title)) }
            // Touches never reach the screen below. Before Android 12 there is no blur: a veil hides the screen instead.
            Box(
                Modifier.matchParentSize()
                    .background(if (Build.VERSION.SDK_INT >= 31) Color.Transparent else Palette.bg.copy(alpha = 0.92f))
                    .pointerInput(Unit) {}
            )
            Column(
                Modifier.align(Alignment.Center).pageColumn(480.dp).padding(horizontal = 28.dp).fillMaxWidth()
                    .shadow(24.dp, RoundedCornerShape(24.dp)).clip(RoundedCornerShape(24.dp)).background(Palette.bg).padding(22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Box(Modifier.size(60.dp).clip(CircleShape).background(Palette.blue), contentAlignment = Alignment.Center) {
                    Icon(Icons.Rounded.Lock, null, tint = Color.White, modifier = Modifier.size(24.dp))
                }
                Text(title, style = figtree(22, FontWeight.Bold), color = Palette.ink, textAlign = TextAlign.Center)
                Text(message(pro.trialDays), style = figtree(15), color = Palette.muted, textAlign = TextAlign.Center)
                Text(L("You also unlock every lesson, the quizzes and the artwork of the day widget."),
                    style = figtree(14), color = Palette.muted, textAlign = TextAlign.Center)
                PillButton(pro.trialLabel, Modifier.padding(top = 4.dp)) { showPaywall = true }
            }
        }
    }

    FullScreenCover(visible = showPaywall, onDismiss = { showPaywall = false }) {
        PaywallScreen(onClose = { showPaywall = false })
    }
}
