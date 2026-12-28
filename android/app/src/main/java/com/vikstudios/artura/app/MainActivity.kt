package com.vikstudios.artura.app

import com.vikstudios.artura.main.LinkedLesson
import com.vikstudios.artura.main.LessonLink
import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.lifecycle.compose.LifecycleEventEffect
import com.vikstudios.artura.R
import com.vikstudios.artura.core.AType
import com.vikstudios.artura.core.Anim
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.core.Haptics
import com.vikstudios.artura.core.L
import com.vikstudios.artura.core.Palette
import com.vikstudios.artura.core.Appearance
import com.vikstudios.artura.core.figtree
import com.vikstudios.artura.main.MainTabView
import com.vikstudios.artura.main.PromoConfetti
import com.vikstudios.artura.main.PromoGiftScreen
import com.vikstudios.artura.main.PromoOfferScreen
import com.vikstudios.artura.onboarding.OnboardingDebug
import com.vikstudios.artura.onboarding.OnboardingFlow
import com.vikstudios.artura.services.Analytics
import com.vikstudios.artura.services.PromoCenter
import com.vikstudios.artura.services.PromoPresentation
import com.vikstudios.artura.services.RevenueCatBridge
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun attachBaseContext(newBase: Context) {
        AppGraph.init(newBase)
        super.attachBaseContext(AppLanguage.wrap(newBase))
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        LessonLink.read(intent)
        RevenueCatBridge.redeem(intent)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Before the first frame: bars matching the saved appearance (refined in setContent).
        applySystemBars(Appearance.current == Appearance.Dark)
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            AppDebug.read(intent)
            // Debug runs with arguments, and the release check's emulators (android/ci/smoke.sh), stay out of
            // the statistics: each emulator counted as a new phone that opens the app and does nothing.
            Analytics.disabled = AppDebug.hasArguments || intent?.getBooleanExtra("noAnalytics", false) == true
            AppGraph.user.applyDebug { OnboardingDebug.prepare(AppDebug.prepare(it)) }
            // A web purchase link that opened the app (not again when the screen is recreated).
            RevenueCatBridge.redeem(intent)
            // The widget or a reminder was tapped: its lesson.
            LessonLink.read(intent)
        }
        val graph = AppGraph
        ProcessLifecycleOwner.get().lifecycle.addObserver(LifecycleEventObserver { _, event ->
            // Whatever is waiting leaves before the app is suspended; progress saved from another phone comes back.
            if (event == Lifecycle.Event.ON_STOP) Analytics.flush()
            if (event == Lifecycle.Event.ON_START) {
                Analytics.flush()
                kotlinx.coroutines.MainScope().launch { graph.user.refreshFromAccount() }
            }
        })
        setContent {
            val language = AppLanguage.code
            // Light by default; dark, or the phone's setting, can be chosen in the profile.
            val systemDark = isSystemInDarkTheme()
            val dark = when (Appearance.current) {
                Appearance.Light -> false
                Appearance.Dark -> true
                Appearance.System -> systemDark
            }
            if (Palette.isDark != dark) Palette.isDark = dark
            // Bar icons match the app: dark icons in light mode, light icons in dark mode.
            LaunchedEffect(dark) { applySystemBars(dark) }
            CompositionLocalProvider(
                LocalContent provides graph.content,
                LocalUser provides graph.user,
                LocalPro provides graph.pro,
                LocalLayoutDirection provides if (AppLanguage.isRightToLeft) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                MaterialTheme(
                    colorScheme = if (Palette.isDark) darkColorScheme(primary = Palette.blue, background = Palette.bg, surface = Palette.bg)
                    else lightColorScheme(primary = Palette.blue, background = Palette.bg, surface = Palette.bg),
                ) {
                    CompositionLocalProvider(LocalTextStyle provides AType.body.copy(color = Palette.ink)) {
                        key(language) { RootView() }
                    }
                }
            }
        }
    }

    private fun applySystemBars(dark: Boolean) {
        val transparent = android.graphics.Color.TRANSPARENT
        enableEdgeToEdge(
            statusBarStyle = if (dark) SystemBarStyle.dark(transparent) else SystemBarStyle.light(transparent, transparent),
            navigationBarStyle = if (dark) SystemBarStyle.dark(0xFF141312.toInt())
            else SystemBarStyle.light(android.graphics.Color.WHITE, android.graphics.Color.WHITE),
        )
    }
}

/** True once the launch screen has played in this process. */
private var splashPlayed = false

@Composable
fun RootView() {
    val user = LocalUser.current
    val pro = LocalPro.current
    val context = LocalContext.current
    val host = remember { CoverHost() }
    // Played once per launch: changing the language rebuilds the screens, not the splash.
    var splash by remember { mutableStateOf(!splashPlayed && !OnboardingDebug.flag("noSplash")) }

    LaunchedEffect(Unit) {
        if (splashPlayed) return@LaunchedEffect
        splashPlayed = true
        Analytics.track("app_opened", mapOf(
            "onboarded" to user.profile.onboarded,
            "streak" to user.streak,
            "lessons_completed" to user.profile.completedLessons.size,
        ))
        // Wait for the logo animation to play, then the app fades in.
        if (OnboardingDebug.flag("holdSplash")) return@LaunchedEffect
        delay(2400)
        splash = false
    }
    // A new day, perhaps: the feed and the widget show its artwork.
    val content = LocalContent.current
    LifecycleEventEffect(Lifecycle.Event.ON_START) {
        content.becameActive()
        pro.appStarted()
    }
    // Special offers (Christmas…), from the Supabase table promo_campaigns. Once per launch.
    LaunchedEffect(Unit) { PromoCenter.start(context, pro) }
    val offer = PromoCenter.presented
    val gifting = PromoCenter.gifting
    val shownOffer = rememberLastNonNull(offer)
    // The gift to tap before the offer (see PromoGiftScreen). Once open, it stays under the offer
    // until the offer has slid over it.
    var gift by remember { mutableStateOf<PromoPresentation?>(null) }
    LaunchedEffect(offer, gifting) {
        if (offer != null && gifting) {
            gift = offer
        } else if (gift != null) {
            if (offer != null) delay(900)
            gift = null
        }
    }
    // The confetti of the open gift: where it starts (null: none), and a number per burst.
    var confettiFrom by remember { mutableStateOf<Offset?>(null) }
    var confettiBurst by remember { mutableIntStateOf(0) }

    CompositionLocalProvider(LocalCoverHost provides host) {
        Box(Modifier.fillMaxSize().background(Palette.bg), contentAlignment = Alignment.TopCenter) {
            Box(Modifier.fillMaxSize()) {
                AnimatedContent(
                    targetState = user.profile.onboarded,
                    transitionSpec = { fadeIn(tween(240)) togetherWith fadeOut(tween(240)) },
                    label = "root",
                ) { onboarded ->
                    if (onboarded) MainTabView()
                    // On tablets, the onboarding keeps a phone width, centered. The rest uses the whole screen.
                    else Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                        Box(Modifier.widthIn(max = 520.dp).fillMaxSize()) { OnboardingFlow() }
                    }
                }
                LinkedLesson(ready = !splash && user.profile.onboarded)
                CoverLayer(host)
            }
            AnimatedVisibility(splash, enter = fadeIn(), exit = fadeOut(tween(450, easing = FastOutSlowInEasing))) {
                SplashView()
            }
            // The gift before the offer, above the app (dimmed behind it).
            gift?.let { shownGift ->
                key(shownGift) {
                    PromoGiftScreen(shownGift, onBurst = { center ->
                        confettiFrom = center
                        confettiBurst += 1
                    })
                }
            }
            // The special offer, full screen above everything (`.fullScreenCover` at the root on iOS).
            // With a gift, it slides up once the gift is open.
            AnimatedVisibility(
                offer != null && !gifting,
                enter = slideInVertically(Anim.glide()) { it } + fadeIn(Anim.gentle()),
                exit = slideOutVertically(Anim.gentle()) { it } + fadeOut(Anim.gentle()),
            ) {
                shownOffer?.let { PromoOfferScreen(it, onClose = { PromoCenter.dismiss() }) }
            }
            // The confetti keeps falling above the offer as it slides up. Never takes a touch.
            confettiFrom?.let { origin ->
                key(confettiBurst) {
                    PromoConfetti(origin, onEnd = { confettiFrom = null })
                }
            }
        }
    }
}

// MARK: - Animated launch screen

@Composable
fun SplashView() {
    val name = "Artura"
    val logo = remember { Animatable(0f) }
    val halo = remember { Animatable(0f) }
    val motto = remember { Animatable(0f) }
    var letters by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) {
        scope.launch { logo.animateTo(1f, tween(550)) }
        scope.launch { delay(500); halo.animateTo(1f, tween(900)) }
        scope.launch { delay(450); Haptics.soft() }
        scope.launch {
            delay(550)
            for (i in 1..name.length) { delay(70); letters = i }
        }
        scope.launch { delay(1250); motto.animateTo(1f, tween(500)) }
    }

    Box(
        Modifier.fillMaxSize().background(Palette.bg).semantics { contentDescription = L("Artura. Your daily dose of art, in your pocket.") },
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(22.dp), modifier = Modifier.padding(horizontal = 32.dp)) {
            Box(contentAlignment = Alignment.Center) {
                // Halo that expands once behind the logo.
                Box(
                    Modifier.size(128.dp)
                        .graphicsLayer {
                            val s = 1f + 0.45f * halo.value
                            scaleX = s; scaleY = s
                            alpha = if (halo.value > 0f) 1f - halo.value else logo.value
                        }
                        .border(3.dp, Palette.yellow.copy(alpha = 0.7f), RoundedCornerShape(34.dp))
                )
                Image(
                    painterResource(R.drawable.logo), null, contentScale = ContentScale.Crop,
                    modifier = Modifier.size(128.dp)
                        .graphicsLayer {
                            val s = 0.72f + 0.28f * logo.value
                            scaleX = s; scaleY = s; alpha = logo.value
                        }
                        .shadow(18.dp, RoundedCornerShape(30.dp))
                        .clip(RoundedCornerShape(30.dp))
                )
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row {
                    name.forEachIndexed { i, c ->
                        val shown = i < letters
                        val a by androidx.compose.animation.core.animateFloatAsState(if (shown) 1f else 0f, tween(300), label = "l$i")
                        Text(c.toString(), style = figtree(46, FontWeight.Bold), color = Palette.ink,
                            modifier = Modifier.graphicsLayer { alpha = a; translationY = (1 - a) * 12.dp.toPx() })
                    }
                }
                Text(L("Your daily dose of art, in your pocket"), style = figtree(16, FontWeight.Medium), color = Palette.muted,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.graphicsLayer { alpha = motto.value; translationY = (1 - motto.value) * 8.dp.toPx() })
            }
        }
    }
}
