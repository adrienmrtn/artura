package com.vikstudios.artura.services

import android.app.Activity
import android.content.Context
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.android.billingclient.api.acknowledgePurchase
import com.android.billingclient.api.queryProductDetails
import com.android.billingclient.api.queryPurchasesAsync
import com.vikstudios.artura.core.L
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.math.BigDecimal
import java.math.RoundingMode
import java.text.NumberFormat
import java.time.Period
import java.util.Currency

/**
 * The 3 products the paywalls show. They come from RevenueCat's current offering, so a price or free
 * trial test is run from the RevenueCat dashboard (Experiments, or by changing the current offering),
 * without a new version of the app. Same rules as iOS (`PlanSet` in Services.swift): package "$rc_annual"
 * = the yearly plan, "$rc_monthly" = the monthly plan, custom package "exit" = the offer shown once when
 * the visitor is about to leave the onboarding paywall (missing: the gift offer; `"exit_offer": false`
 * in the offering's metadata: none).
 */
data class PlanSet(
    val yearly: String,
    val monthly: String,
    /** null: no exit offer. */
    val exit: String?,
    /** RevenueCat offering identifier, for the analytics ("built-in" when RevenueCat could not be reached). */
    val offering: String,
) {
    val ids get() = listOfNotNull(yearly, monthly, exit)

    fun save(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("yearly", yearly).putString("monthly", monthly)
            .putString("exit", exit ?: "").putString("offering", offering).apply()
    }

    companion object {
        /** The plans of the app before the tests: shown until RevenueCat answers, and if it never does. */
        val BUILT_IN = PlanSet("artura_yearly", "artura_monthly", "artura_yearly_gift", "built-in")
        private const val PREFS = "plans"

        /** The plans RevenueCat gave last time: the same visitor keeps seeing the same prices. */
        fun saved(context: Context): PlanSet? {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val yearly = p.getString("yearly", null) ?: return null
            return PlanSet(yearly, p.getString("monthly", null) ?: BUILT_IN.monthly,
                p.getString("exit", "")?.ifEmpty { null }, p.getString("offering", null) ?: "saved")
        }
    }
}

/**
 * Artura Pro subscription (Google Play Billing). The products shown come from RevenueCat ([PlanSet]):
 * by default `artura_yearly` (3-day free trial), `artura_monthly` and `artura_yearly_gift` (the yearly plan
 * 40% cheaper, 7-day free trial, last-minute offer). Each is a subscription in the Play Console with one
 * base plan and, for the trials, a free-trial offer.
 */
class ProStore(private val context: Context) {
    /** A subscription as the screens see it (product + chosen offer). */
    data class Product(
        val id: String,
        /** null: a preview without Google Play (test builds), which can't be bought. */
        val details: ProductDetails?,
        val offerToken: String,
        /** "$29.99": price of the base plan. */
        val displayPrice: String,
        val priceMicros: Long,
        val currencyCode: String,
        /** Length of the free trial in days, if the offer has one. */
        val trialDays: Int?,
    ) {
        val price: BigDecimal get() = BigDecimal(priceMicros).divide(BigDecimal(1_000_000))

        /** Formats an amount in the product's currency. */
        fun format(amount: BigDecimal): String {
            val f = NumberFormat.getCurrencyInstance(com.vikstudios.artura.core.AppLanguage.locale)
            runCatching { f.currency = Currency.getInstance(currencyCode) }
            return f.format(amount)
        }
    }

    var products by mutableStateOf<List<Product>>(emptyList())
        internal set // internal: the capture tests show plans without Google Play
    /** The plans are being asked to Google Play. */
    var isLoading by mutableStateOf(false)
        private set
    var isPro by mutableStateOf(false)
        internal set // internal: the capture tests open Pro screens as a subscriber
    var isPurchasing by mutableStateOf(false)
        private set
    var lastError by mutableStateOf<String?>(null)

    /** Products shown by the paywalls (see [PlanSet]). */
    var plans by mutableStateOf(PlanSet.saved(context) ?: PlanSet.BUILT_IN)
        private set

    /** The offering's product, or the built-in one if Google Play doesn't return it. */
    private fun find(id: String?, fallback: String?) =
        products.firstOrNull { it.id == id } ?: products.firstOrNull { it.id == fallback }

    val yearly get() = find(plans.yearly, PlanSet.BUILT_IN.yearly)
    val monthly get() = find(plans.monthly, PlanSet.BUILT_IN.monthly)
    /** Exit offer of the onboarding paywall (null: none). */
    val yearlyExtended get() = plans.exit?.let { find(it, PlanSet.BUILT_IN.exit) }

    /**
     * Free trial of the yearly plan, for the texts that announce it ("Try 3 days free"). Null: nothing to promise.
     * Google Play only returns the offers this Google account can have: someone who has already used it gets none.
     */
    val trialDays: Int? get() = yearly?.trialDays

    /** "Try 3 days free", or "Unlock Artura Pro" without a free trial. */
    val trialLabel: String get() = trialDays?.let { L("Try %@ days free", "$it") } ?: L("Unlock Artura Pro")

    /** Products sold by the special offers (see [PromoCenter]), loaded with the plans. */
    private var extraIds: Set<String> = emptySet()

    /** A loaded product, by its Play id (null until Google Play returns it). */
    fun product(id: String): Product? = products.firstOrNull { it.id == id }

    /** Adds products to load with the plans (the special offers'). Never throws. */
    suspend fun include(ids: Set<String>) {
        if (ids.isEmpty() || extraIds.containsAll(ids)) return
        extraIds = extraIds + ids
        try {
            // Not connected yet: they come with the plans, once Google Play Billing is ready.
            queryProducts()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            Log.e("ProStore", "Loading the offer products failed", e)
        }
    }

    // The subscription must never close the app: an error while talking to Google Play is logged, and the
    // app goes on with what it has (the last known subscription, no price).
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main + CoroutineExceptionHandler { _, error ->
        Log.e("ProStore", "Google Play Billing error", error)
    })
    private var pendingPurchase: CompletableDeferred<Boolean>? = null
    private var pendingProduct: Product? = null

    private val client: BillingClient = BillingClient.newBuilder(context)
        .setListener { result, purchases -> onPurchases(result, purchases) }
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection()
        .build()

    private val prefs = context.getSharedPreferences("pro", Context.MODE_PRIVATE)
    /** A Google Play subscription is active on this Google account. Kept from one launch to the next: Google Play can be out of reach. */
    private var storePro = prefs.getBoolean("store", false)
    /** The Artura account has Pro from the web (see [RevenueCatBridge.webPro]). */
    private var webPro = false
    /** The connection to Google Play Billing being opened, null when there is none. */
    private var connecting: CompletableDeferred<Boolean>? = null

    init {
        isPro = storePro
        Analytics.isPro = storePro
        RevenueCatBridge.configure(context)
        setPro(web = RevenueCatBridge.savedWebPro)
        RevenueCatBridge.onWebPro = { setPro(web = it) }
        scope.launch { setPro(web = RevenueCatBridge.webPro()) }
        // Separately: plans that fail to load do not hide an active subscription.
        scope.launch { loadProducts() }
        scope.launch { refreshEntitlements() }
    }

    /** The app comes back to the front: what Google Play could not answer is asked again, and a subscription bought or ended elsewhere is seen. */
    fun appStarted() {
        if (products.isEmpty()) scope.launch { loadProducts() }
        scope.launch { refreshEntitlements() }
    }

    /** Artura Pro: a Google Play subscription, or Pro bought on the web with the account. */
    private fun setPro(store: Boolean? = null, web: Boolean? = null) {
        val before = storePro || webPro
        store?.let {
            if (it != storePro) prefs.edit().putBoolean("store", it).apply()
            storePro = it
        }
        web?.let { webPro = it }
        val pro = storePro || webPro
        // Only on a change: the capture tests set isPro themselves.
        if (pro != before) {
            isPro = pro
            Analytics.isPro = pro
        }
    }

    /** Waits for Google Play Billing, connecting again if it was lost or never answered. False: out of reach for now. */
    private suspend fun ready(): Boolean {
        if (client.isReady) return true
        val connection = connecting ?: connect()
        val connected = withTimeoutOrNull(10_000) { connection.await() }
        if (connected == null && connecting === connection) connecting = null
        return connected == true
    }

    private fun connect(): CompletableDeferred<Boolean> {
        val connection = CompletableDeferred<Boolean>()
        connecting = connection
        fun over(connected: Boolean) {
            scope.launch { if (connecting === connection) connecting = null }
            connection.complete(connected)
        }
        runCatching {
            client.startConnection(object : BillingClientStateListener {
                override fun onBillingSetupFinished(result: BillingResult) =
                    over(result.responseCode == BillingClient.BillingResponseCode.OK)
                // The next request connects again (see [ready]).
                override fun onBillingServiceDisconnected() = over(false)
            })
        }.onFailure {
            Log.e("ProStore", "Google Play Billing could not start", it)
            over(false)
        }
        return connection
    }

    /** Never throws: the screens call it too, and say that the price is unavailable while there are no products. */
    suspend fun loadProducts() {
        // One request at a time: a second screen waits for the first one's answer ([isLoading]).
        if (isLoading) return
        isLoading = true
        try {
            // First the plans known on this phone, so the paywalls never wait for RevenueCat…
            queryProducts()
            // …then the ones of RevenueCat's current offering.
            val fresh = RevenueCatBridge.currentPlans()
            if (fresh != null && fresh != plans) {
                fresh.save(context)
                plans = fresh
                queryProducts()
            }
            Analytics.track("plans_loaded", mapOf("offering" to plans.offering, "yearly" to (yearly?.id ?: "none"),
                "exit" to (yearlyExtended?.id ?: "none")))
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            Log.e("ProStore", "Loading the plans failed", e)
            plansMissing()
        } finally {
            isLoading = false
        }
    }

    private fun plansMissing() {
        // The plans already known stay.
        if (products.isEmpty()) lastError = L("Couldn't load the plans.")
    }

    private suspend fun queryProducts() {
        if (!ready()) return plansMissing()
        val ids = (plans.ids + PlanSet.BUILT_IN.ids + extraIds).distinct()
        val params = QueryProductDetailsParams.newBuilder().setProductList(ids.map {
            QueryProductDetailsParams.Product.newBuilder().setProductId(it).setProductType(BillingClient.ProductType.SUBS).build()
        }).build()
        val result = client.queryProductDetails(params)
        val loaded = if (result.billingResult.responseCode != BillingClient.BillingResponseCode.OK) emptyList()
            else result.productDetailsList.orEmpty().mapNotNull { runCatching { product(it) }.getOrNull() }
        if (loaded.isEmpty()) return plansMissing()
        products = loaded
        if (lastError == L("Couldn't load the plans.")) lastError = null
    }

    /** Picks the offer with a free trial when there is one, else the base plan. */
    private fun product(details: ProductDetails): Product? {
        val offers = details.subscriptionOfferDetails ?: return null
        val withTrial = offers.firstOrNull { o -> o.pricingPhases.pricingPhaseList.any { it.priceAmountMicros == 0L } }
        val offer = withTrial ?: offers.firstOrNull() ?: return null
        val phases = offer.pricingPhases.pricingPhaseList
        val base = phases.lastOrNull() ?: return null
        val trial = phases.firstOrNull { it.priceAmountMicros == 0L }?.let { phase ->
            runCatching {
                val p = Period.parse(phase.billingPeriod)
                (p.years * 365 + p.months * 30 + p.days) * maxOf(1, phase.billingCycleCount)
            }.getOrNull()
        }
        return Product(details.productId, details, offer.offerToken, base.formattedPrice, base.priceAmountMicros, base.priceCurrencyCode, trial)
    }

    /** Never throws: on an error the subscription status stays as it was. */
    suspend fun refreshEntitlements() {
        try {
            queryEntitlements()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            Log.e("ProStore", "Reading the subscription failed", e)
        }
    }

    private suspend fun queryEntitlements() {
        if (!ready()) return
        val result = client.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build())
        val active = activePurchases(result.billingResult.responseCode, result.purchasesList) ?: return
        val pro = active.isNotEmpty()
        setPro(store = pro)
        active.forEach { acknowledge(it) }
        // Subscriptions started before RevenueCat was added: sent to it once.
        if (pro) RevenueCatBridge.syncExistingPurchasesOnce()
    }

    private suspend fun acknowledge(purchase: Purchase) {
        if (purchase.isAcknowledged) return
        client.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(purchase.purchaseToken).build())
    }

    /** Starts the purchase. Returns true if the subscription is active at the end. */
    suspend fun purchase(activity: Activity, product: Product): Boolean {
        Analytics.track("purchase_started", mapOf("product" to product.id, "price" to product.displayPrice))
        lastError = null
        val details = product.details
        if (details == null) {
            // A preview (test builds without Google Play): nothing to buy.
            lastError = L("The purchase failed. Try again in a moment.")
            return false
        }
        isPurchasing = true
        try {
            if (!ready()) {
                lastError = L("The purchase failed. Try again in a moment.")
                return false
            }
            val deferred = CompletableDeferred<Boolean>()
            pendingPurchase = deferred
            pendingProduct = product
            val params = BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(
                BillingFlowParams.ProductDetailsParams.newBuilder()
                    .setProductDetails(details).setOfferToken(product.offerToken).build()
            )).build()
            val launch = client.launchBillingFlow(activity, params)
            if (launch.responseCode != BillingClient.BillingResponseCode.OK) {
                lastError = L("The purchase failed. Try again in a moment.")
                return false
            }
            return deferred.await()
        } finally {
            isPurchasing = false
            pendingPurchase = null
            pendingProduct = null
        }
    }

    private fun onPurchases(result: BillingResult, purchases: List<Purchase>?) {
        val product = pendingProduct
        scope.launch {
            when (result.responseCode) {
                BillingClient.BillingResponseCode.OK -> {
                    val bought = purchases.orEmpty().firstOrNull { it.purchaseState == Purchase.PurchaseState.PURCHASED }
                    if (bought != null) {
                        acknowledge(bought)
                        refreshEntitlements()
                        RevenueCatBridge.sync()
                        Analytics.track("purchase_succeeded", mapOf("product" to (product?.id ?: bought.products.firstOrNull()), "price" to product?.displayPrice))
                        pendingPurchase?.complete(true)
                    } else {
                        Analytics.track("purchase_pending", mapOf("product" to product?.id))
                        pendingPurchase?.complete(false)
                    }
                }
                BillingClient.BillingResponseCode.USER_CANCELED -> {
                    Analytics.track("purchase_cancelled", mapOf("product" to product?.id))
                    pendingPurchase?.complete(false)
                }
                BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> {
                    refreshEntitlements()
                    pendingPurchase?.complete(isPro)
                }
                else -> {
                    lastError = L("The purchase failed. Try again in a moment.")
                    pendingPurchase?.complete(false)
                }
            }
        }
    }

    suspend fun restore() {
        refreshEntitlements()
        RevenueCatBridge.sync()
    }

    companion object {
        /**
         * The active subscriptions in Google Play's answer. Null when it is an error: it says nothing about the
         * subscription, and the known status stays.
         */
        internal fun activePurchases(responseCode: Int, purchases: List<Purchase>): List<Purchase>? =
            if (responseCode != BillingClient.BillingResponseCode.OK) null
            // Every Artura subscription unlocks Artura Pro, including the test plans of the offerings.
            else purchases.filter { it.purchaseState == Purchase.PurchaseState.PURCHASED && it.products.isNotEmpty() }
    }
}

/** What the free trial screens display: price and duration, read from the Play product. */
class TrialOffer private constructor(
    val product: ProStore.Product?,
    val trialDays: Int,
    /** "$29.99" */
    val yearlyPrice: String,
    /** "$2.50" */
    val monthlyPrice: String,
    /** "$0.00" */
    val zeroPrice: String,
    /** Yearly price as a number, to compute the discount of the gift offer. */
    val yearlyAmount: BigDecimal,
) {
    companion object {
        /** Null when the product is not loaded or has no free trial (`allowNoTrial`: trialDays 0, for the exit offer). */
        fun of(product: ProStore.Product?, allowNoTrial: Boolean = false): TrialOffer? {
            val p = product ?: return null
            val days = p.trialDays ?: (if (allowNoTrial) 0 else return null)
            return TrialOffer(p, days, p.displayPrice, p.format(p.price.divide(BigDecimal(12), 2, RoundingMode.HALF_UP)),
                p.format(BigDecimal.ZERO), p.price)
        }

        /** Sample values, for the screenshots only (`onbPreviewOffer`, capture tests): never a price made up in the real app. */
        fun preview(days: Int, gift: Boolean = false) = TrialOffer(
            null, days,
            if (gift) "$17.99" else "$29.99",
            if (gift) "$1.50" else "$2.50",
            "$0.00",
            BigDecimal(if (gift) "17.99" else "29.99"),
        )
    }
}
