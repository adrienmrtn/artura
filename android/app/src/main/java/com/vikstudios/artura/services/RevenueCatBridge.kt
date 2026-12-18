package com.vikstudios.artura.services

import android.content.Context
import com.revenuecat.purchases.LogLevel
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesAreCompletedBy
import com.revenuecat.purchases.CustomerInfo
import com.revenuecat.purchases.PurchasesConfiguration
import com.revenuecat.purchases.Store
import com.revenuecat.purchases.awaitCustomerInfo
import com.revenuecat.purchases.awaitLogIn
import com.revenuecat.purchases.awaitLogOut
import com.revenuecat.purchases.awaitOfferings
import com.revenuecat.purchases.interfaces.UpdatedCustomerInfoListener
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Sends the app's Google Play purchases to RevenueCat, for its dashboard (trials, revenue, renewals).
 * Purchases are still made and acknowledged by [ProStore]; RevenueCat only records them
 * (`PurchasesAreCompletedBy.MY_APP`), so the subscription keeps working if RevenueCat is unreachable.
 */
object RevenueCatBridge {
    /** Public SDK key of the "Artura Android" app in the RevenueCat project "Artura" (safe to ship in the app). */
    private const val API_KEY = "goog_nrVcIMovLxiNUFoLqyLtpSaskgk"
    private const val PREFS = "revenuecat"
    /** Set once the purchases made before RevenueCat was added have been sent. */
    private const val SYNCED = "synced_existing_purchases"

    private lateinit var prefs: android.content.SharedPreferences

    fun configure(context: Context) {
        if (Purchases.isConfigured) return
        prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        // Not in the screenshot tests (Robolectric), where the SDK refuses to start.
        if (android.os.Build.FINGERPRINT == "robolectric") return
        // RevenueCat only records purchases: if it can't start, the app goes on without it.
        runCatching {
            Purchases.logLevel = LogLevel.WARN
            Purchases.configure(
                PurchasesConfiguration.Builder(context.applicationContext, API_KEY)
                    .purchasesAreCompletedBy(PurchasesAreCompletedBy.MY_APP)
                    .build()
            )
            // Each change of the customer: sign-in, sign-out, a purchase on the web seen when the app comes back.
            Purchases.sharedInstance.updatedCustomerInfoListener =
                UpdatedCustomerInfoListener { info -> onWebPro?.invoke(remember(info)) }
        }
    }

    // MARK: Account, and Artura Pro bought outside Google Play

    /** Entitlement of the RevenueCat project "Artura". */
    private const val ENTITLEMENT = "premium"
    private const val WEB_PRO = "web_pro"
    private val webStores = setOf(Store.RC_BILLING, Store.STRIPE, Store.PADDLE, Store.PROMOTIONAL)

    /** Called (on the main thread) each time RevenueCat tells whether the account has Pro from the web. */
    var onWebPro: ((Boolean) -> Unit)? = null

    /** Last known answer of [webPro], so that Pro bought on the web is there at launch and offline. */
    val savedWebPro: Boolean get() = ::prefs.isInitialized && prefs.getBoolean(WEB_PRO, false)

    /**
     * Ties RevenueCat's customer to the Supabase account, so that a subscription bought on the web
     * with the same account is found here. When it is already that customer (each time the app comes back),
     * asks RevenueCat again: a purchase just made on the web shows at once, not when the cache expires.
     */
    suspend fun identify(userId: String) {
        if (!Purchases.isConfigured) return
        if (Purchases.sharedInstance.appUserID != userId) {
            runCatching { Purchases.sharedInstance.awaitLogIn(userId) }
            return
        }
        Purchases.sharedInstance.invalidateCustomerInfoCache()
        runCatching { Purchases.sharedInstance.awaitCustomerInfo() }.getOrNull()?.let { onWebPro?.invoke(remember(it)) }
    }

    /** After signing out or deleting the account: back to an anonymous customer. */
    suspend fun forget() {
        if (!Purchases.isConfigured || Purchases.sharedInstance.isAnonymous) return
        runCatching { Purchases.sharedInstance.awaitLogOut() }
    }

    /**
     * True when the account has Artura Pro from somewhere else than Google Play: bought on the web,
     * or granted from RevenueCat's dashboard. Google Play subscriptions stay read by [ProStore].
     * When RevenueCat can't be reached, the last known answer.
     */
    suspend fun webPro(): Boolean {
        if (!Purchases.isConfigured) return savedWebPro
        val customer = Purchases.sharedInstance.appUserID
        val info = runCatching { Purchases.sharedInstance.awaitCustomerInfo() }.getOrNull() ?: return savedWebPro
        // Signed in or out meanwhile: this answer is about the previous customer, the listener has the new one.
        if (Purchases.sharedInstance.appUserID != customer) return savedWebPro
        return remember(info)
    }

    /**
     * The link shown and e-mailed after a purchase on the web (scheme `rc-b8304c47be`, see the manifest):
     * gives that purchase to this phone's customer, with or without an account. Other intents are ignored.
     */
    fun redeem(intent: android.content.Intent?) {
        if (intent == null || !Purchases.isConfigured) return
        runCatching {
            val redemption = Purchases.parseAsWebPurchaseRedemption(intent) ?: return
            // Success arrives through the customer listener. An expired link makes RevenueCat e-mail a new one.
            Purchases.sharedInstance.redeemWebPurchase(redemption) { }
        }
    }

    private fun remember(info: CustomerInfo): Boolean {
        val active = info.entitlements.active[ENTITLEMENT]?.store in webStores
        prefs.edit().putBoolean(WEB_PRO, active).apply()
        return active
    }

    /**
     * Products of RevenueCat's current offering (see [PlanSet]). null if RevenueCat can't be reached in
     * 8 seconds or the offering has no yearly plan: the app keeps the plans it has.
     */
    suspend fun currentPlans(): PlanSet? {
        if (!Purchases.isConfigured) return null
        val offerings = withTimeoutOrNull(8_000) {
            runCatching { Purchases.sharedInstance.awaitOfferings() }.getOrNull()
        } ?: return null
        val current = offerings.current ?: return null
        // RevenueCat names a Play subscription "product:base plan"; Google Play Billing wants the product.
        fun id(p: com.revenuecat.purchases.Package?) = p?.product?.id?.substringBefore(':')
        val yearly = id(current.annual) ?: return null
        val exitOff = current.metadata["exit_offer"] == false
        val exit = if (exitOff) null else id(current.availablePackages.firstOrNull { it.identifier == "exit" }) ?: PlanSet.BUILT_IN.exit
        return PlanSet(yearly, id(current.monthly) ?: PlanSet.BUILT_IN.monthly, exit, current.identifier)
    }

    /** After a purchase or a restore: RevenueCat reads the Play purchases and records the new ones. */
    fun sync() {
        if (!Purchases.isConfigured) return
        runCatching { Purchases.sharedInstance.syncPurchases() }
    }

    /** Subscriptions bought before RevenueCat was in the app: sent once per install. */
    fun syncExistingPurchasesOnce() {
        if (!Purchases.isConfigured || !::prefs.isInitialized || prefs.getBoolean(SYNCED, false)) return
        sync()
        prefs.edit().putBoolean(SYNCED, true).apply()
    }
}
