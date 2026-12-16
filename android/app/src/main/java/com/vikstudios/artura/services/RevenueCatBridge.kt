package com.vikstudios.artura.services

import android.content.Context
import com.revenuecat.purchases.LogLevel
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesAreCompletedBy
import com.revenuecat.purchases.PurchasesConfiguration
import com.revenuecat.purchases.awaitOfferings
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
        }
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
