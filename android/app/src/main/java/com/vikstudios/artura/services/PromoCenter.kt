package com.vikstudios.artura.services

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import com.vikstudios.artura.BuildConfig
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.data.AppJson
import com.vikstudios.artura.data.RemoteCatalog
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import java.math.BigDecimal
import java.math.RoundingMode
import java.text.NumberFormat
import java.time.Instant
import java.time.OffsetDateTime
import java.util.Locale

/**
 * A special offer (the Christmas offer…), as stored in the Supabase table `promo_campaigns`.
 * The table says who sees it and when; [PromoCenter] applies it on the phone. See the migration
 * `supabase/migrations/20261219120000_promo_campaigns.sql` for what each column means.
 */
@Serializable
data class PromoCampaign(
    val id: String,
    @SerialName("starts_at") val startsAt: String? = null,
    @SerialName("ends_at") val endsAt: String? = null,
    val priority: Int = 0,
    val platforms: List<String> = emptyList(),
    @SerialName("android_product_id") val androidProductId: String? = null,
    val triggers: List<String> = emptyList(),
    @SerialName("scroll_cards") val scrollCards: Int = 5,
    @SerialName("open_delay_seconds") val openDelaySeconds: Int = 20,
    @SerialName("rollout_percent") val rolloutPercent: Int = 100,
    val languages: List<String>? = null,
    val countries: List<String>? = null,
    val offerings: List<String>? = null,
    @SerialName("min_app_version") val minAppVersion: String? = null,
    @SerialName("max_shows") val maxShows: Int = 1,
    @SerialName("hours_between_shows") val hoursBetweenShows: Int = 24,
    /** After closing, the offer stays open this many minutes (a pill in the app reopens it). null: none (a one-time offer: closed means gone). */
    @SerialName("reopen_minutes") val reopenMinutes: Int? = null,
    /** Taps on a gift before the offer opens ("You have a gift!"). null: 3. 0: no gift, the offer opens directly. */
    @SerialName("gift_taps") val giftTaps: Int? = null,
    /** Seconds in the app before the gift appears, once the onboarding paywall is closed. null: 5. */
    @SerialName("after_onboarding_delay_seconds") val afterOnboardingDelaySeconds: Int? = null,
) {
    val start: Instant? get() = startsAt?.let { promoInstant(it) }
    val end: Instant? get() = endsAt?.let { promoInstant(it) }

    /** False when a date can't be read: the campaign is then left aside rather than shown at the wrong time. */
    val hasValidDates: Boolean get() = (startsAt == null || start != null) && (endsAt == null || end != null)
}

/** Supabase writes `2026-12-19T23:00:00+00:00`, sometimes with fractions of a second. */
private fun promoInstant(text: String): Instant? =
    runCatching { OffsetDateTime.parse(text).toInstant() }.getOrNull() ?: runCatching { Instant.parse(text) }.getOrNull()

/** The moments when an offer can appear. */
enum class PromoTrigger(val raw: String) {
    /** Instead of the exit offer, when closing the onboarding paywall. */
    PaywallExit("paywall_exit"),
    /** Right after closing a paywall without subscribing. */
    AfterPaywall("after_paywall"),
    /** After a few paintings in the Today feed. */
    FeedScroll("feed_scroll"),
    /** A few seconds after opening the app. */
    AppOpen("app_open"),
    /** Opened from the profile's "Tests" section (test builds only), whatever the rules. */
    Test("test"),
    /** Reopened from the pill, during the hour that follows closing it. */
    Reopen("reopen"),
}

/** An offer on screen. */
data class PromoPresentation(val campaign: PromoCampaign, val trigger: PromoTrigger, val product: ProStore.Product) {
    val id: String get() = campaign.id

    /** Taps on the gift before the offer (0: the offer opens directly). Never when reopened from the pill. */
    val giftTaps: Int get() = if (trigger == PromoTrigger.Reopen) 0 else maxOf(0, campaign.giftTaps ?: 3)

    /** Sent with every event of the offer. */
    val properties: Map<String, Any?> get() = mapOf("campaign" to campaign.id, "trigger" to trigger.raw, "product" to product.id)

    /** "−50 %": how much cheaper than the visitor's regular yearly plan (null when it isn't). */
    fun discount(regular: ProStore.Product?): String? {
        if (regular == null || regular.id == product.id || regular.priceMicros <= product.priceMicros) return null
        val ratio = BigDecimal.ONE - product.price.divide(regular.price, 6, RoundingMode.HALF_UP)
        val percent = ratio.setScale(2, RoundingMode.HALF_UP).toDouble()
        return "−" + NumberFormat.getPercentInstance(AppLanguage.locale).apply { maximumFractionDigits = 0 }.format(percent)
    }
}

/** An offer closed a moment ago, still open until `until`. */
data class PromoReminder(val offer: PromoPresentation, val until: Instant)

/**
 * Reads the campaigns at launch and shows the right one at the right moment (see [PromoTrigger]).
 * The offer itself is drawn by `PromoOfferScreen`, presented from `RootView`. Port of PromoCenter.swift.
 * Called from the main thread.
 */
object PromoCenter {
    /** The offer to show now (null: none). Observable. */
    var presented by mutableStateOf<PromoPresentation?>(null)
        private set

    /**
     * True while the gift is shown before the offer (see `PromoGiftScreen`): the offer itself slides up
     * once the gift is open ([giftOpened]). Observable.
     */
    var gifting by mutableStateOf(false)
        private set

    /** The offer closed less than an hour ago (`reopen_minutes`): a pill in the app reopens it. Observable. */
    var reminder by mutableStateOf<PromoReminder?>(null)
        private set

    private const val PREFS = "promo"
    private const val CAMPAIGNS_KEY = "campaigns"
    private const val SHOWS_KEY = "shows"
    private const val REOPEN_KEY = "reopen_until"

    private var prefs: SharedPreferences? = null
    private var campaigns: List<PromoCampaign> = emptyList()
    private var pro: ProStore? = null
    private var started = false
    /** Paintings seen in the Today feed since the app was opened. */
    private var feedCards = 0
    /** The main app is on screen (not the onboarding): an "app_open" offer can start counting. */
    private var inApp = false
    private var pending: Job? = null

    // An offer must never close the app: an error is logged, and the app goes on without the offer.
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main + CoroutineExceptionHandler { _, error ->
        Log.e("PromoCenter", "Special offer error", error)
    })

    private val campaignsSerializer = ListSerializer(PromoCampaign.serializer())
    private val showsSerializer = MapSerializer(String.serializer(), ListSerializer(Double.serializer()))
    private val reopenSerializer = MapSerializer(String.serializer(), Double.serializer())

    // MARK: Loading

    /** Called once at launch (later calls do nothing). */
    fun start(context: Context, pro: ProStore) {
        if (started) return
        started = true
        this.pro = pro
        val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        this.prefs = prefs
        // The campaigns read last time: an offer can still appear when the network is slow at launch.
        campaigns = prefs.getString(CAMPAIGNS_KEY, null)
            ?.let { runCatching { AppJson.decodeFromString(campaignsSerializer, it) }.getOrNull() }.orEmpty()
        scope.launch {
            fetch()?.let { fresh ->
                campaigns = fresh
                prefs.edit().putString(CAMPAIGNS_KEY, AppJson.encodeToString(campaignsSerializer, fresh)).apply()
            }
            val ids = campaigns.mapNotNull { it.androidProductId }.toSet()
            if (ids.isEmpty()) return@launch
            pro.include(ids)
            // Google Play may still be connecting: the products come with the plans.
            withTimeoutOrNull(60_000) { snapshotFlow { pro.products.any { it.id in ids } }.first { it } } ?: return@launch
            restoreReminder()
            // An "app_open" offer starts counting once everything is ready.
            fire(PromoTrigger.AppOpen)
        }
    }

    private suspend fun fetch(): List<PromoCampaign>? = withContext(Dispatchers.IO) {
        runCatching {
            val query = "select=*&enabled=eq.true&order=priority.desc"
            val (status, body) = RemoteCatalog.get("${RemoteCatalog.base}/rest/v1/promo_campaigns?$query")
            if (status !in 200..299) null else AppJson.decodeFromString(campaignsSerializer, body)
        }.getOrNull()
    }

    // MARK: Moments

    /** The main app appeared (after the splash, or at the end of the onboarding). */
    fun enteredApp() {
        if (inApp) return
        inApp = true
        fire(PromoTrigger.AppOpen)
    }

    /** A painting of the Today feed came up. */
    fun feedCardViewed() {
        feedCards += 1
        fire(PromoTrigger.FeedScroll)
    }

    /**
     * Shows the offer of this moment, if there is one for this visitor. Returns true if it will appear.
     * `fromOnboarding`: the onboarding paywall was just closed, the offer waits `after_onboarding_delay_seconds`
     * in the app (when no delay is given).
     */
    fun fire(trigger: PromoTrigger, delaySeconds: Double? = null, fromOnboarding: Boolean = false): Boolean {
        if (presented != null || pending != null) return false
        val (campaign, product) = eligible(trigger) ?: return false
        val wait = delaySeconds ?: when {
            fromOnboarding -> (campaign.afterOnboardingDelaySeconds ?: 5).toDouble()
            trigger == PromoTrigger.AppOpen -> campaign.openDelaySeconds.toDouble()
            else -> 0.4
        }
        // Dispatchers.Main (not immediate): `pending` is set before the body runs.
        pending = scope.launch {
            try {
                delay((wait * 1000).toLong())
            } finally {
                pending = null
            }
            // Subscribed in the meantime, or another offer took the place: nothing.
            if (pro?.isPro != false || presented != null) return@launch
            recordShow(campaign.id)
            // "promo_viewed" is sent when the offer itself appears, after the gift (see present).
            present(PromoPresentation(campaign, trigger, product))
        }
        return true
    }

    /** Puts the offer on screen: first the gift to tap (when the campaign has one), else the offer directly. */
    private fun present(offer: PromoPresentation) {
        gifting = offer.giftTaps > 0
        if (gifting) {
            Analytics.track("promo_gift_viewed", offer.properties)
        } else if (offer.trigger != PromoTrigger.Reopen) {
            // Reopened from the pill: "promo_reopened" was sent instead (as before).
            Analytics.track("promo_viewed", offer.properties)
        }
        presented = offer
    }

    /** The gift was tapped open: the offer slides up (called by `PromoGiftScreen`). */
    fun giftOpened() {
        val offer = presented ?: return
        if (!gifting) return
        gifting = false
        Analytics.track("promo_viewed", offer.properties)
    }

    // MARK: The hour after closing

    /** "No thanks" on the offer: it stays open for `reopen_minutes` (none by default: a one-time offer), behind a pill. */
    fun offerDismissed(offer: PromoPresentation) {
        // Reopened from the pill: the hour is already running.
        if (offer.trigger == PromoTrigger.Reopen) return
        val minutes = offer.campaign.reopenMinutes ?: 0
        if (minutes <= 0) return
        val until = Instant.now().plusSeconds(minutes * 60L)
        val all = reopenTimes().toMutableMap()
        all[offer.campaign.id] = until.toEpochMilli() / 1000.0
        saveReopenTimes(all)
        reminder = PromoReminder(offer, until)
    }

    /** The pill was tapped: the offer again, while the hour lasts. */
    fun reopen() {
        val reminder = reminder ?: return
        if (presented != null) return
        if (!Instant.now().isBefore(reminder.until)) {
            this.reminder = null
            return
        }
        val offer = PromoPresentation(reminder.offer.campaign, PromoTrigger.Reopen, reminder.offer.product)
        Analytics.track("promo_reopened", offer.properties)
        present(offer)
    }

    /** Bought, or the hour is over: no more pill. */
    fun endReminder() {
        reminder?.let { saveReopenTimes(reopenTimes() - it.offer.campaign.id) }
        reminder = null
    }

    /** At launch: an offer closed less than an hour ago keeps its pill. */
    private fun restoreReminder() {
        val pro = pro ?: return
        val now = Instant.now()
        for ((id, time) in reopenTimes()) {
            val until = Instant.ofEpochMilli((time * 1000).toLong())
            if (!now.isBefore(until)) continue
            val campaign = campaigns.firstOrNull { it.id == id } ?: continue
            val end = campaign.end
            if (end != null && !now.isBefore(end)) continue
            val product = campaign.androidProductId?.let { pro.product(it) } ?: continue
            reminder = PromoReminder(PromoPresentation(campaign, PromoTrigger.Reopen, product), until)
            return
        }
    }

    /** Until when each closed offer stays open, in seconds since 1970, by campaign. */
    private fun reopenTimes(): Map<String, Double> =
        prefs?.getString(REOPEN_KEY, null)?.let { runCatching { AppJson.decodeFromString(reopenSerializer, it) }.getOrNull() }.orEmpty()

    private fun saveReopenTimes(all: Map<String, Double>) {
        prefs?.edit()?.putString(REOPEN_KEY, AppJson.encodeToString(reopenSerializer, all))?.apply()
    }

    /** True if the onboarding paywall should leave its exit offer to a campaign. */
    fun replacesExitOffer(): Boolean = eligible(PromoTrigger.PaywallExit) != null

    // MARK: Tests

    /** Debug builds: the profile shows a "Tests" section to open the offer on demand. */
    val isTestBuild: Boolean get() = BuildConfig.DEBUG

    /**
     * Opens the first campaign's offer now, whatever its rules (dates, groups, shows, subscription).
     * Without any campaign (network), the Christmas offer. Returns false when Google Play didn't give
     * the product. Call it from the main thread.
     */
    suspend fun simulate(pro: ProStore): Boolean {
        val campaign = campaigns.firstOrNull { it.androidProductId != null } ?: PromoCampaign(
            id = "xmas_2026", platforms = listOf("android"), androidProductId = "artura_yearly_1499_notrial",
            triggers = emptyList(), scrollCards = 5, openDelaySeconds = 20, rolloutPercent = 100,
            maxShows = 1, hoursBetweenShows = 24,
        )
        val productId = campaign.androidProductId ?: return false
        if (pro.product(productId) == null) {
            pro.include(setOf(productId))
            // Already asked for before without an answer: asks Google Play again.
            if (pro.product(productId) == null) pro.loadProducts()
            withTimeoutOrNull(4_000) { snapshotFlow { pro.product(productId) != null }.first { it } }
        }
        // In a build from Android Studio, Google Play usually gives no subscription (the app must come from
        // the Play Store, with a tester account): the offer is shown with a preview price, not buyable.
        val product = pro.product(productId) ?: previewProduct(productId)
        pending?.cancel()
        pending = null
        // Same flow as a real offer: the gift first (when the campaign has one), then the offer.
        present(PromoPresentation(campaign, PromoTrigger.Test, product))
        return true
    }

    private fun previewProduct(productId: String): ProStore.Product {
        val preview = ProStore.Product(productId, null, "", "", 14_990_000L, "EUR", null)
        return preview.copy(displayPrice = preview.format(preview.price))
    }

    /** Forgets that the offers were shown on this phone, and the paintings seen in the feed (test builds). */
    fun resetShows() {
        prefs?.edit()?.remove(SHOWS_KEY)?.remove(REOPEN_KEY)?.apply()
        reminder = null
        feedCards = 0
    }

    /** The offer screen was closed (bought, restored or declined). */
    fun dismiss() {
        presented = null
        gifting = false
    }

    // MARK: Who sees it

    private fun eligible(trigger: PromoTrigger): Pair<PromoCampaign, ProStore.Product>? {
        val pro = pro ?: return null
        if (pro.isPro) return null
        // Never during the onboarding: the seconds count from the arrival in the app.
        if (trigger == PromoTrigger.AppOpen && !inApp) return null
        val now = Instant.now()
        for (campaign in campaigns.sortedByDescending { it.priority }) {
            if (trigger.raw !in campaign.triggers || "android" !in campaign.platforms) continue
            val product = campaign.androidProductId?.let { pro.product(it) } ?: continue
            if (!campaign.hasValidDates) continue
            val start = campaign.start
            if (start != null && now.isBefore(start)) continue
            val end = campaign.end
            if (end != null && !now.isBefore(end)) continue
            if (trigger == PromoTrigger.FeedScroll && feedCards < campaign.scrollCards) continue
            val languages = campaign.languages
            if (!languages.isNullOrEmpty() &&
                languages.none { AppLanguage.code.lowercase(Locale.ROOT).startsWith(it.lowercase(Locale.ROOT)) }) continue
            val countries = campaign.countries
            if (!countries.isNullOrEmpty()) {
                val country = Locale.getDefault().country.uppercase(Locale.ROOT)
                if (countries.none { it.uppercase(Locale.ROOT) == country }) continue
            }
            val offerings = campaign.offerings
            if (!offerings.isNullOrEmpty() && pro.plans.offering !in offerings) continue
            val minimum = campaign.minAppVersion
            if (minimum != null && isBelow(BuildConfig.VERSION_NAME, minimum)) continue
            if (bucket(campaign.id) >= campaign.rolloutPercent) continue
            val shows = shows(campaign.id)
            if (shows.size >= campaign.maxShows) continue
            val last = shows.maxOrNull()
            if (last != null && now.epochSecond - last < campaign.hoursBetweenShows * 3600.0) continue
            return campaign to product
        }
        return null
    }

    /** 0–99, the same for this device and campaign at every launch (FNV-1a, the same formula as on iOS). */
    fun bucket(campaignId: String): Int {
        var hash = 2_166_136_261u
        for (byte in "$campaignId:${Analytics.deviceId.uppercase(Locale.ROOT)}".toByteArray(Charsets.UTF_8)) {
            hash = hash xor byte.toUByte().toUInt()
            hash *= 16_777_619u
        }
        return (hash % 100u).toInt()
    }

    /** "2.6.1" is below "2.7"; missing parts count as 0. */
    private fun isBelow(version: String, minimum: String): Boolean {
        val a = version.split(".").map { it.trim().toIntOrNull() ?: 0 }
        val b = minimum.split(".").map { it.trim().toIntOrNull() ?: 0 }
        for (i in 0 until maxOf(a.size, b.size)) {
            val x = a.getOrElse(i) { 0 }
            val y = b.getOrElse(i) { 0 }
            if (x != y) return x < y
        }
        return false
    }

    /** When the offers were shown on this device, in seconds since 1970, by campaign. */
    private fun allShows(): Map<String, List<Double>> =
        prefs?.getString(SHOWS_KEY, null)?.let { runCatching { AppJson.decodeFromString(showsSerializer, it) }.getOrNull() }.orEmpty()

    private fun shows(campaignId: String): List<Double> = allShows()[campaignId].orEmpty()

    private fun recordShow(campaignId: String) {
        val all = allShows().toMutableMap()
        all[campaignId] = all[campaignId].orEmpty() + Instant.now().toEpochMilli() / 1000.0
        prefs?.edit()?.putString(SHOWS_KEY, AppJson.encodeToString(showsSerializer, all))?.apply()
    }
}
