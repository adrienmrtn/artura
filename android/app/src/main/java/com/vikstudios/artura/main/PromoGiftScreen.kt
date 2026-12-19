package com.vikstudios.artura.main

import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.core.Haptics
import com.vikstudios.artura.core.L
import com.vikstudios.artura.core.drawableId
import com.vikstudios.artura.core.figtree
import com.vikstudios.artura.core.hexColor
import com.vikstudios.artura.services.Analytics
import com.vikstudios.artura.services.PromoCenter
import com.vikstudios.artura.services.PromoPresentation
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.sin
import kotlin.random.Random

/** Time between the last tap and the offer sliding up, in milliseconds. */
private const val OFFER_DELAY = 350L

/** How far the gift picture is raised in its glow (the picture has more room under the box than above). */
private val GIFT_LIFT = 25.dp

/**
 * The gift shown before the special offer: "You have a gift! Tap it 3 times to open it." Drawn above
 * the app (dimmed behind). There is no way out but opening it: no close button, back does nothing.
 * The last tap opens it, calls [onBurst] with the gift's centre on screen (for the confetti, drawn above
 * the offer by the root), then slides the offer up ([PromoCenter.giftOpened]). Port of the gift of
 * PromoFlowView.swift.
 */
@Composable
fun PromoGiftScreen(offer: PromoPresentation, onBurst: (Offset) -> Unit) {
    val context = LocalContext.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val total = maxOf(1, offer.giftTaps)
    var taps by remember { mutableIntStateOf(0) }
    var opened by remember { mutableStateOf(false) }
    // The gift's visual centre, in root coordinates (measured below), where the confetti starts.
    var giftCenter by remember { mutableStateOf(Offset.Zero) }
    // Animator duration scale at 0 ("Remove animations"): no bob, no shake, no confetti.
    val animated = remember {
        runCatching { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) }.getOrDefault(1f) != 0f
    }

    // Fades in above the app.
    val appear = remember { Animatable(0f) }
    LaunchedEffect(Unit) { appear.animateTo(1f, tween(400, easing = FastOutSlowInEasing)) }

    // The gentle bob of the waiting gift: up 6 dp and back, every 2.4 s.
    val transition = rememberInfiniteTransition(label = "gift")
    val bob by transition.animateFloat(0f, -6f, infiniteRepeatable(tween(1200, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "bob")
    // Each tap shakes the gift (rotation in degrees, and a small swell).
    val rotation = remember { Animatable(0f) }
    val swell = remember { Animatable(1f) }
    // The open gift pops in.
    val pop = remember { Animatable(1f) }

    // The glow behind the gift grows with the taps.
    val glowTarget = when {
        opened -> 0.6f
        taps == 0 -> 0.28f
        taps == 1 -> 0.36f
        else -> 0.46f
    }
    val glow by animateFloatAsState(glowTarget, tween(400), label = "glow")

    // Once open, the offer slides up a moment later (the confetti is already falling).
    LaunchedEffect(opened) {
        if (!opened) return@LaunchedEffect
        delay(OFFER_DELAY)
        PromoCenter.giftOpened()
    }

    // No way out but opening the gift.
    BackHandler {}

    fun shake() {
        if (!animated) return
        // Alternates the direction at each tap.
        val direction = if (taps % 2 == 0) 1f else -1f
        scope.launch {
            rotation.animateTo(-9f * direction, tween(110))
            rotation.animateTo(8f * direction, tween(130))
            rotation.animateTo(-4f * direction, tween(120))
            rotation.animateTo(0f, tween(140))
        }
        scope.launch {
            swell.animateTo(1.07f, tween(150))
            swell.animateTo(1f, tween(350))
        }
    }

    fun tap() {
        if (opened) return
        taps += 1
        if (taps < total) {
            Haptics.tap()
            shake()
            return
        }
        // The last tap: the gift opens.
        opened = true
        Haptics.success()
        Analytics.track("promo_gift_opened", offer.properties)
        scope.launch { rotation.snapTo(0f) }
        scope.launch { swell.snapTo(1f) }
        if (animated) {
            onBurst(giftCenter)
            scope.launch {
                pop.snapTo(0.6f)
                pop.animateTo(1f, spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessMediumLow))
            }
        }
    }

    val remaining = total - taps
    val title = when {
        opened -> L("Merry Christmas!")
        taps == 0 -> L("You have a gift!")
        remaining == 1 -> L("One more time!")
        else -> L("Again!")
    }
    val subtitle = when {
        opened -> L("Your gift is opening…")
        taps == 0 -> L("Tap it %@ times to open it.", "$total")
        remaining == 1 -> L("It's almost open.")
        else -> L("It's moving… %@ more times.", "$remaining")
    }
    val closedImage = drawableId("ill_gift_closed")
    val openImage = drawableId("ill_gift_open")
    val image = if (opened && openImage != 0) openImage else closedImage

    Box(
        Modifier.fillMaxSize()
            // Touches never reach the app below.
            .clickable(remember { MutableInteractionSource() }, null) {},
        contentAlignment = Alignment.Center,
    ) {
        // The app behind, dimmed.
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = appear.value }.background(Color(0xFF141312).copy(alpha = 0.62f)))

        Column(
            Modifier.widthIn(max = 520.dp).fillMaxWidth().systemBarsPadding().padding(horizontal = 24.dp)
                .graphicsLayer {
                    alpha = appear.value
                    val s = 0.94f + 0.06f * appear.value
                    scaleX = s; scaleY = s
                },
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                L("A gift for you").uppercase(AppLanguage.locale),
                style = figtree(12, FontWeight.Bold).copy(letterSpacing = 1.2.sp), color = Color.White,
                modifier = Modifier.clip(CircleShape).background(hexColor(0xB3261E)).padding(horizontal = 14.dp, vertical = 7.dp),
            )
            Text(
                title, style = figtree(34, FontWeight.Bold), color = Color.White, textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 14.dp),
            )
            Text(
                subtitle, style = figtree(17), color = Color.White.copy(alpha = 0.85f), textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 6.dp),
            )

            // The gift, in its glow. The picture (370 dp) overflows the 300 dp box on every side.
            Box(
                Modifier.padding(top = 16.dp).size(300.dp)
                    .onGloballyPositioned { coordinates ->
                        val center = coordinates.boundsInRoot().center
                        giftCenter = Offset(center.x, center.y - with(density) { GIFT_LIFT.toPx() })
                    }
                    .background(Brush.radialGradient(listOf(hexColor(0xFFECC8, glow), hexColor(0xFFECC8, 0f))))
                    .semantics { contentDescription = L("Tap the gift") }
                    .clickable(remember { MutableInteractionSource() }, null, enabled = !opened, role = Role.Button) { tap() },
                contentAlignment = Alignment.Center,
            ) {
                if (image != 0) {
                    Image(
                        painterResource(image), null, contentScale = ContentScale.Fit,
                        modifier = Modifier.requiredSize(370.dp).offset(y = -GIFT_LIFT)
                            .graphicsLayer {
                                translationY = if (animated && !opened) bob.dp.toPx() else 0f
                                rotationZ = rotation.value
                                val s = swell.value * pop.value
                                scaleX = s; scaleY = s
                            },
                    )
                }
            }

            // One dot per tap.
            Row(Modifier.padding(top = 34.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                repeat(total) { i ->
                    val done = i < taps
                    Box(
                        Modifier.size(12.dp).clip(CircleShape)
                            .then(
                                if (done) Modifier.background(Color.White)
                                else Modifier.border(2.dp, Color.White.copy(alpha = 0.6f), CircleShape)
                            ),
                    )
                }
            }
        }
    }
}

// MARK: - Confetti

/** How long the confetti lasts, in seconds. */
private const val CONFETTI_DURATION = 2.6f

private val confettiColors = listOf(
    hexColor(0xB3261E), hexColor(0xFFD27A), hexColor(0xFFFFFF), hexColor(0x0061EF),
    hexColor(0xF28B82), hexColor(0x7CC4A4), hexColor(0xFFB4A2),
)

/** One piece of confetti. Speeds in dp per second, angles in degrees. */
private class ConfettiPiece(
    val vx: Float,
    val vy: Float,
    val color: Color,
    val circle: Boolean,
    val angle: Float,
    val spin: Float,
    val swayPhase: Float,
    val life: Float,
)

/**
 * A burst of confetti from [origin] (root coordinates), thrown up and out, then falling, spinning and
 * fading out over 2.6 s. Drawn above everything; it never takes a touch. [onEnd] when it's over.
 */
@Composable
fun PromoConfetti(origin: Offset, onEnd: () -> Unit) {
    val pieces = remember {
        List(60) {
            // Up and out: between 20° and 160° above the horizontal.
            val direction = (200.0 + Random.nextDouble() * 140.0) * PI / 180.0
            val speed = 500f + Random.nextFloat() * 650f
            ConfettiPiece(
                vx = (cos(direction) * speed).toFloat(),
                vy = (sin(direction) * speed).toFloat(),
                color = confettiColors[Random.nextInt(confettiColors.size)],
                circle = Random.nextFloat() < 0.25f,
                angle = Random.nextFloat() * 360f,
                spin = (Random.nextFloat() - 0.5f) * 900f,
                swayPhase = Random.nextFloat() * 6.28f,
                life = 2.0f + Random.nextFloat() * (CONFETTI_DURATION - 2.0f),
            )
        }
    }
    // Seconds since the burst, ticking on each frame.
    var time by remember { mutableFloatStateOf(0f) }
    // Where this layer sits in the root (normally at 0, 0).
    var topLeft by remember { mutableStateOf(Offset.Zero) }
    LaunchedEffect(Unit) {
        val start = withFrameNanos { it }
        while (time < CONFETTI_DURATION) {
            val now = withFrameNanos { it }
            time = (now - start) / 1_000_000_000f
        }
        onEnd()
    }

    Canvas(Modifier.fillMaxSize().onGloballyPositioned { topLeft = it.boundsInRoot().topLeft }) {
        val t = time
        val d = density
        val start = origin - topLeft
        // Air slows the pieces down (drag), gravity pulls them: they end up floating down.
        val drag = 2f
        val gravity = 900f
        val slowed = (1f - exp(-drag * t)) / drag
        for (piece in pieces) {
            val alpha = when {
                t >= piece.life -> 0f
                t > piece.life - 0.8f -> (piece.life - t) / 0.8f
                else -> 1f
            }
            if (alpha <= 0f) continue
            val sway = sin(piece.swayPhase + t * 6f) * 10f
            val x = start.x + (piece.vx * slowed + sway) * d
            val y = start.y + ((piece.vy + gravity / drag) * slowed - gravity * t / drag) * d
            val center = Offset(x, y)
            val color = piece.color.copy(alpha = alpha)
            if (piece.circle) {
                drawCircle(color, radius = 3.5f * d, center = center)
            } else {
                rotate(piece.angle + piece.spin * t, pivot = center) {
                    drawRect(color, topLeft = Offset(x - 3f * d, y - 6f * d), size = Size(6f * d, 12f * d))
                }
            }
        }
    }
}
