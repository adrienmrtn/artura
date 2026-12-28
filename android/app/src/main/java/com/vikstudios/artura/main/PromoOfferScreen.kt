package com.vikstudios.artura.main

import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import com.vikstudios.artura.core.isShortScreen
import com.vikstudios.artura.core.findActivity
import android.app.Activity
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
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
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.CardGiftcard
import androidx.compose.material.icons.rounded.VerifiedUser
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import com.vikstudios.artura.R
import com.vikstudios.artura.app.LocalPro
import com.vikstudios.artura.app.rememberLastNonNull
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.core.Haptics
import com.vikstudios.artura.core.L
import com.vikstudios.artura.core.Palette
import com.vikstudios.artura.core.PillButton
import com.vikstudios.artura.core.drawableId
import com.vikstudios.artura.core.figtree
import com.vikstudios.artura.core.hexColor
import com.vikstudios.artura.core.pressable
import com.vikstudios.artura.onboarding.Legal
import com.vikstudios.artura.services.Analytics
import com.vikstudios.artura.services.PromoCenter
import com.vikstudios.artura.services.PromoPresentation
import com.vikstudios.artura.services.PromoTrigger
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.math.BigDecimal
import java.math.RoundingMode
import java.time.Duration
import java.time.Instant
import java.util.Locale

/**
 * The light values of [com.vikstudios.artura.core.Palette]: the offer is a white page in both
 * appearances, the illustrations being drawn on white.
 */
private object Light {
    val ink = hexColor(0x2D2C2B)
    val muted = hexColor(0x5C5753)
    val blue = hexColor(0x0061EF)
    val blueDark = hexColor(0x0045B5)
    val red = hexColor(0xB3261E)
    val redSoft = hexColor(0xFCE8E6)
}

/** Delay before the close button appears, in milliseconds. */
private const val CLOSE_DELAY = 5_000L

/**
 * The Christmas offer: one yearly plan at a lower price, without free trial, shown once
 * (see [com.vikstudios.artura.services.PromoCenter]). The close button appears after a few seconds,
 * then "Are you sure?" once. Port of PromoOfferScreen.swift.
 */
@Composable
fun PromoOfferScreen(offer: PromoPresentation, onClose: () -> Unit) {
    val pro = LocalPro.current
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    var canClose by remember { mutableStateOf(false) }
    var confirming by remember { mutableStateOf(false) }
    // Animator duration scale at 0 ("Remove animations"): no pulse, no sheen.
    val animated = remember {
        runCatching { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) }.getOrDefault(1f) != 0f
    }
    val product = offer.product
    val properties = offer.properties

    // The visitor's regular yearly plan, struck through (null when it isn't dearer).
    val regular = pro.yearly?.takeIf { it.id != product.id && it.priceMicros > product.priceMicros }
    val discount = offer.discount(regular)
    val monthly = product.format(product.price.divide(BigDecimal(12), 2, RoundingMode.HALF_UP))

    LaunchedEffect(Unit) {
        delay(CLOSE_DELAY)
        canClose = true
    }
    val closeAlpha by animateFloatAsState(if (canClose) 1f else 0f, tween(600, easing = FastOutSlowInEasing), label = "close")

    // Dark status and navigation bar icons on the white page, whatever the appearance.
    DisposableEffect(Unit) {
        val window = view.context.findActivity()?.window
        val bars = window?.let { WindowCompat.getInsetsController(it, view) }
        val lightStatus = bars?.isAppearanceLightStatusBars
        val lightNavigation = bars?.isAppearanceLightNavigationBars
        bars?.isAppearanceLightStatusBars = true
        bars?.isAppearanceLightNavigationBars = true
        onDispose {
            if (lightStatus != null) bars?.isAppearanceLightStatusBars = lightStatus
            if (lightNavigation != null) bars?.isAppearanceLightNavigationBars = lightNavigation
        }
    }

    fun askToClose() {
        Haptics.tap()
        Analytics.track("promo_close_tapped", properties)
        if (offer.trigger == PromoTrigger.Reopen) {
            // Reopened from the pill: the hour is running, no need to ask again.
            Analytics.track("promo_dismissed", properties)
            onClose()
        } else {
            confirming = true
        }
    }

    fun buy() {
        val activity = context.findActivity() ?: return
        Analytics.track("promo_purchase_started", properties)
        scope.launch {
            if (pro.purchase(activity, product)) {
                Analytics.track("promo_purchased", properties)
                PromoCenter.endReminder()
                Haptics.success()
                onClose()
            }
        }
    }

    fun restore() {
        scope.launch {
            pro.restore()
            if (pro.isPro) {
                Haptics.success()
                PromoCenter.endReminder()
                onClose()
            }
        }
    }

    // Back: like the close button once it is there (ignored before); on "Are you sure?", back to the offer.
    BackHandler {
        if (confirming) confirming = false
        else if (canClose) askToClose()
    }

    Box(
        Modifier.fillMaxSize().background(Color.White)
            // Touches never reach the screen below.
            .clickable(remember { MutableInteractionSource() }, null) {},
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            // On tablets, a phone width, centered (like the rest of the app).
            Modifier.widthIn(max = 520.dp).fillMaxSize().systemBarsPadding(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Row(Modifier.fillMaxWidth().padding(start = 6.dp)) {
                Box(
                    Modifier.size(44.dp).graphicsLayer { alpha = closeAlpha }
                        .semantics { contentDescription = L("Close") }
                        .pressable(enabled = canClose) { askToClose() },
                    contentAlignment = Alignment.Center,
                ) { Icon(Icons.Rounded.Close, null, tint = Light.muted, modifier = Modifier.size(22.dp)) }
            }

            val short = isShortScreen()
            // The illustration gives way first when the screen is short; then the offer scrolls, the button stays below.
            Column(
                if (short) Modifier.weight(1f).verticalScroll(rememberScrollState()) else Modifier.weight(1f, fill = false),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
            val tree = drawableId("ill_xmas_tree")
            if (tree != 0) {
                Image(
                    painterResource(tree), null, contentScale = ContentScale.Fit,
                    modifier = (if (short) Modifier.size(150.dp) else Modifier.weight(1f, fill = false)).offset(y = (-6).dp)
                        .sizeIn(maxWidth = 330.dp, maxHeight = 330.dp).aspectRatio(1f, matchHeightConstraintsFirst = true),
                )
            }

            Text(
                L("One-time Christmas offer").uppercase(AppLanguage.locale),
                style = figtree(12, FontWeight.Bold).copy(letterSpacing = 1.2.sp), color = Color.White,
                modifier = Modifier.padding(top = 10.dp).clip(CircleShape).background(Light.red).padding(horizontal = 14.dp, vertical = 7.dp),
            )

            PromoTitle(Modifier.padding(horizontal = 24.dp).padding(top = 12.dp))

            Text(
                buildAnnotatedString {
                    withStyle(SpanStyle(color = Light.muted)) { append(L("Just once, just for you.")) }
                    append("\n")
                    withStyle(SpanStyle(color = Light.ink, fontWeight = FontWeight.Bold)) { append(L("It will never come back.")) }
                },
                style = figtree(16).copy(lineHeight = 22.sp), textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 28.dp).padding(top = 8.dp),
            )

            // The price
            Column(Modifier.padding(top = 18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                if (regular != null && discount != null) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(regular.displayPrice, style = figtree(18, FontWeight.SemiBold).copy(textDecoration = TextDecoration.LineThrough),
                            color = Light.muted)
                        Text(discount, style = figtree(13, FontWeight.Bold), color = Light.red,
                            modifier = Modifier.clip(CircleShape).background(Light.redSoft).padding(horizontal = 10.dp, vertical = 4.dp))
                    }
                }
                ShrinkingText(L("%@ / year", product.displayPrice), Modifier.padding(horizontal = 20.dp))
                Text(L("that's %@ a month", monthly), style = figtree(15, FontWeight.Medium), color = Light.muted)
            }

            }

            Spacer(Modifier.height(if (short) 10.dp else 24.dp))

            // The action
            Column(Modifier.padding(horizontal = 22.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                pro.lastError?.let { Text(it, style = figtree(13), color = Light.red, textAlign = TextAlign.Center) }
                ShineButton(enabled = !pro.isPurchasing, animated = animated, onClick = { buy() }) {
                    if (pro.isPurchasing) CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
                    else Text(L("Get it now"), style = figtree(19, FontWeight.Bold), color = Color.White)
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.Rounded.VerifiedUser, null, tint = Light.muted, modifier = Modifier.size(16.dp))
                    Text(L("Secured with Google Play"), style = figtree(14, FontWeight.Medium), color = Light.muted)
                }
                LegalLinks(onRestore = { restore() })
            }
        }

        AnimatedVisibility(confirming, enter = fadeIn(tween(240)), exit = fadeOut(tween(240))) {
            AreYouSure(
                price = product.displayPrice,
                reopenMinutes = offer.campaign.reopenMinutes ?: 0,
                onKeep = {
                    Haptics.tap()
                    Analytics.track("promo_kept", properties)
                    confirming = false
                },
                onLeave = {
                    Analytics.track("promo_dismissed", properties)
                    PromoCenter.offerDismissed(offer)
                    onClose()
                },
            )
        }
    }
}

/** "Merry Christmas from [logo] Artura": the logo sits in the sentence, wherever the language puts the name. */
@Composable
private fun PromoTitle(modifier: Modifier) {
    val format = AppLanguage.translate("Merry Christmas from %@")
    val marker = if (format.contains("%1\$@")) "%1\$@" else "%@"
    val parts = format.split(marker)
    val text: AnnotatedString = if (parts.size == 2) buildAnnotatedString {
        append(parts[0])
        appendInlineContent("logo", "Artura")
        append("\u2009Artura")
        append(parts[1])
    } else AnnotatedString(format.replace(marker, "Artura"))
    val logo = mapOf(
        "logo" to InlineTextContent(Placeholder(30.sp, 30.sp, PlaceholderVerticalAlign.TextCenter)) {
            Image(painterResource(R.drawable.logo), null, contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().clip(RoundedCornerShape(8.dp)))
        },
    )
    Text(
        text, inlineContent = logo,
        style = figtree(31, FontWeight.Bold).copy(lineHeight = 39.sp), color = Light.ink, textAlign = TextAlign.Center,
        modifier = modifier.semantics { contentDescription = format.replace(marker, "Artura") },
    )
}

/** The big price, on one line: it shrinks (down to 60 %) rather than wrap. */
@Composable
private fun ShrinkingText(text: String, modifier: Modifier) {
    var scale by remember(text) { mutableFloatStateOf(1f) }
    Text(
        text, style = figtree(44 * scale, FontWeight.Bold).copy(letterSpacing = (-1).sp), color = Light.ink,
        maxLines = 1, softWrap = false,
        onTextLayout = { if (it.hasVisualOverflow && scale > 0.6f) scale = maxOf(0.6f, scale - 0.05f) },
        modifier = modifier,
    )
}

/** The blue pill of the offer, which glows and is crossed by a sheen, to draw the eye. */
@Composable
private fun ShineButton(enabled: Boolean, animated: Boolean, onClick: () -> Unit, content: @Composable () -> Unit) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    LaunchedEffect(pressed) { if (pressed) Haptics.press() }
    val press by animateFloatAsState(if (pressed) 0.97f else 1f, tween(160), label = "press")
    val transition = rememberInfiniteTransition(label = "shine")
    // 0 → 1 → 0 every 2.6 s: the button breathes.
    val glow by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(1300, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "glow")
    // 0 → 1 every 2.6 s: the sheen crosses during the first 55 %, then rests.
    val sweep by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(2600, easing = LinearEasing)), label = "sweep")
    val shine = if (animated) glow else 0f

    Box(
        Modifier.fillMaxWidth().heightIn(min = 60.dp)
            .graphicsLayer {
                val s = if (pressed) press else press * (1f + 0.025f * shine)
                scaleX = s; scaleY = s
            }
            .shadow((9 + 5 * shine).dp, CircleShape, ambientColor = Light.blue.copy(alpha = 0.25f + 0.2f * shine),
                spotColor = Light.blue.copy(alpha = 0.25f + 0.2f * shine))
            .clip(CircleShape)
            .background(Light.blue)
            .drawWithContent {
                drawContent()
                if (!animated) return@drawWithContent
                val progress = minOf(sweep / 0.55f, 1f)
                val band = size.width * 0.45f
                val x = -size.width * 0.6f + progress * size.width * 1.9f
                rotate(18f, pivot = Offset(x + band / 2, size.height / 2)) {
                    drawRect(
                        Brush.horizontalGradient(listOf(Color.White.copy(alpha = 0f), Color.White.copy(alpha = 0.55f), Color.White.copy(alpha = 0f)),
                            startX = x, endX = x + band),
                        topLeft = Offset(x, -size.height), size = Size(band, size.height * 3),
                    )
                }
            }
            .clickable(interactionSource = source, indication = null, enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { content() }
}

@Composable
private fun LegalLinks(onRestore: () -> Unit) {
    val uri = LocalUriHandler.current
    Row(Modifier.fillMaxWidth().heightIn(min = 40.dp), verticalAlignment = Alignment.CenterVertically) {
        LegalLink(L("Terms"), Modifier.weight(1f)) { uri.openUri(Legal.terms) }
        LegalLink(L("Restore Purchase"), Modifier.weight(1f), onRestore)
        Legal.privacy?.let { url -> LegalLink(L("Privacy Policy"), Modifier.weight(1f)) { uri.openUri(url) } }
    }
}

@Composable
private fun LegalLink(title: String, modifier: Modifier, onClick: () -> Unit) {
    Box(modifier.heightIn(min = 40.dp).pressable(onClick = onClick), contentAlignment = Alignment.Center) {
        Text(title, style = figtree(13).copy(textDecoration = TextDecoration.Underline), color = Light.muted,
            textAlign = TextAlign.Center, maxLines = 2)
    }
}

// MARK: - "Are you sure?"

@Composable
private fun AreYouSure(price: String, reopenMinutes: Int, onKeep: () -> Unit, onLeave: () -> Unit) {
    // With the hour that follows closing (the default), the text says so; without it, the price is gone at once.
    val text = if (reopenMinutes == 60) {
        L("If you close, you have one hour left to get **%@ / year**. After that, it's gone for good.", price)
    } else {
        L("This is the last time you'll see this price. If you close, **%@ / year** is gone for good.", price)
    }
    Box(
        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.45f))
            // Touches outside the card do nothing.
            .clickable(remember { MutableInteractionSource() }, null) {},
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.widthIn(max = 520.dp).padding(horizontal = 24.dp).fillMaxWidth()
                .clip(RoundedCornerShape(28.dp)).background(Color.White)
                .padding(horizontal = 22.dp).padding(top = 20.dp, bottom = 12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val goodbye = drawableId("ill_xmas_goodbye")
            if (goodbye != 0) Image(painterResource(goodbye), null, contentScale = ContentScale.Fit, modifier = Modifier.size(140.dp))
            Text(L("Are you sure?"), style = figtree(24, FontWeight.Bold), color = Light.ink, textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 6.dp))
            Text(
                bold(text),
                style = figtree(15), color = Light.muted, textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 8.dp),
            )
            KeepButton(Modifier.padding(top = 20.dp), onKeep)
            Box(
                Modifier.padding(top = 6.dp).fillMaxWidth().heightIn(min = 44.dp).pressable(onClick = onLeave),
                contentAlignment = Alignment.Center,
            ) {
                Text(L("No thanks, I'll let the offer go"), style = figtree(14, FontWeight.Medium), color = Light.muted, textAlign = TextAlign.Center)
            }
        }
    }
}

/** The blue pill of "Keep my gift", in its light colors (the card is white in both appearances). */
@Composable
private fun KeepButton(modifier: Modifier, onClick: () -> Unit) {
    PillButton(modifier, fill = Light.blue, lip = Light.blueDark, height = 54.dp, onClick = onClick) {
        Text(L("Keep my gift"), style = figtree(17, FontWeight.Bold), color = Color.White, textAlign = TextAlign.Center, maxLines = 2)
    }
}

/** `**…**` in bold, in the ink color. */
private fun bold(text: String): AnnotatedString = buildAnnotatedString {
    text.split("**").forEachIndexed { i, part ->
        if (i % 2 == 1) withStyle(SpanStyle(fontWeight = FontWeight.Bold, color = Light.ink)) { append(part) }
        else append(part)
    }
}

// MARK: - The hour after closing

/**
 * The pill shown in the app during the hour after closing the offer: "🎁 −50 % · 59:12". Tapping reopens it.
 * Placed at the bottom of the tabs' content, above the tab bar (see [MainTabView]).
 */
@Composable
fun PromoReminderPill(modifier: Modifier = Modifier) {
    val pro = LocalPro.current
    val reminder = PromoCenter.reminder
    val shown = rememberLastNonNull(reminder)
    var now by remember { mutableStateOf(Instant.now()) }
    // Ticks on each second of the countdown, until it ends.
    LaunchedEffect(reminder) {
        val until = reminder?.until ?: return@LaunchedEffect
        while (true) {
            now = Instant.now()
            val left = Duration.between(now, until).toMillis()
            if (left <= 0) break
            delay((left % 1000).takeIf { it > 0 } ?: 1000L)
        }
    }
    val left = reminder?.let { (Duration.between(now, it.until).toMillis() + 999) / 1000 } ?: 0L
    AnimatedVisibility(
        reminder != null && !pro.isPro && left > 0, modifier,
        enter = scaleIn(tween(240)) + fadeIn(tween(240)), exit = scaleOut(tween(240)) + fadeOut(tween(240)),
    ) {
        val offer = shown?.offer ?: return@AnimatedVisibility
        val clock = promoClock(maxOf(left, 0L))
        val label = L("One-time Christmas offer") + ", " + clock
        Row(
            Modifier
                .pressable { PromoCenter.reopen() }
                .clearAndSetSemantics { contentDescription = label }
                .height(40.dp)
                .shadow(10.dp, CircleShape, ambientColor = Palette.red.copy(alpha = 0.35f), spotColor = Palette.red.copy(alpha = 0.35f))
                .clip(CircleShape)
                .background(Palette.red)
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(Icons.Rounded.CardGiftcard, null, tint = Color.White, modifier = Modifier.size(17.dp))
            offer.discount(pro.yearly)?.let { discount ->
                Text(discount, style = figtree(15, FontWeight.Bold), color = Color.White)
                Text("·", style = figtree(15, FontWeight.Bold), color = Color.White.copy(alpha = 0.7f))
            }
            Text(clock, style = figtree(15, FontWeight.Bold).copy(fontFeatureSettings = "tnum"), color = Color.White)
        }
    }
}

/** "59:12", or "1:02:05" over an hour. */
private fun promoClock(seconds: Long): String {
    val h = seconds / 3600
    val m = seconds % 3600 / 60
    val s = seconds % 60
    return if (h > 0) String.format(Locale.US, "%d:%02d:%02d", h, m, s) else String.format(Locale.US, "%d:%02d", m, s)
}
