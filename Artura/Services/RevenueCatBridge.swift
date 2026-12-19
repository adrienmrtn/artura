import Foundation
import StoreKit
import RevenueCat

/// Sends the app's StoreKit 2 purchases to RevenueCat, for its dashboard (trials, revenue, renewals).
/// Purchases are still made and finished by `ProStore`; RevenueCat only records them
/// (`purchasesAreCompletedBy: .myApp`), so the subscription keeps working if RevenueCat is unreachable.
/// Kept in its own file so that RevenueCat's type names don't clash with StoreKit's elsewhere.
enum RevenueCatBridge {
    /// Public SDK key of the "Artura iOS" app in the RevenueCat project "Artura" (safe to ship in the app).
    private static let apiKey = "appl_icLRaBpMpgZTorveSRVsiEXGFSe"
    /// Set once the purchases made before RevenueCat was added (versions 2.0 to 2.2) have been sent.
    private static let syncedKey = "revenueCatSyncedExistingPurchases"

    static func configure() {
        guard !Purchases.isConfigured else { return }
        Purchases.logLevel = .warn
        Purchases.configure(
            with: Configuration.Builder(withAPIKey: apiKey)
                .with(purchasesAreCompletedBy: .myApp, storeKitVersion: .storeKit2)
                .build()
        )
        // Apple Search Ads: RevenueCat sends the AdServices token to Apple and gets the campaign back.
        Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()
    }

    // MARK: Account, and Artura Pro bought outside the App Store

    /// Entitlement of the RevenueCat project "Artura".
    private static let entitlement = "premium"
    private static let webProKey = "revenueCatWebPro"

    /// Last known answer of `webPro()`, so that Pro bought on the web is there at launch and offline.
    static var savedWebPro: Bool { UserDefaults.standard.bool(forKey: webProKey) }

    /// Ties RevenueCat's customer to the Supabase account, so that a subscription bought on the web
    /// with the same account is found here. When it is already that customer (each time the app comes back),
    /// asks RevenueCat again: a purchase just made on the web shows at once, not when the cache expires.
    static func identify(_ userId: String) async {
        guard Purchases.isConfigured else { return }
        if Purchases.shared.appUserID != userId {
            _ = try? await Purchases.shared.logIn(userId)
            return
        }
        Purchases.shared.invalidateCustomerInfoCache()
        // The answer arrives through `webProChanges`.
        _ = try? await Purchases.shared.customerInfo()
    }

    /// After signing out or deleting the account: back to an anonymous customer.
    static func forget() async {
        guard Purchases.isConfigured, !Purchases.shared.isAnonymous else { return }
        _ = try? await Purchases.shared.logOut()
    }

    /// True when the account has Artura Pro from somewhere else than the App Store: bought on the web,
    /// or granted from RevenueCat's dashboard. App Store subscriptions stay read by `ProStore`.
    /// When RevenueCat can't be reached, the last known answer.
    static func webPro() async -> Bool {
        guard Purchases.isConfigured else { return savedWebPro }
        let customer = Purchases.shared.appUserID
        var info = try? await Purchases.shared.customerInfo()
        if info == nil { info = try? await Purchases.shared.customerInfo(fetchPolicy: .fromCacheOnly) }
        // Signed in or out meanwhile: this answer is about the previous customer, `webProChanges` has the new one.
        guard let info, Purchases.shared.appUserID == customer else { return savedWebPro }
        return remember(info)
    }

    /// Each change of the customer (sign-in, sign-out, a purchase on the web seen when the app comes back).
    static func webProChanges() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            guard Purchases.isConfigured else { continuation.finish(); return }
            let task = Task {
                for await info in Purchases.shared.customerInfoStream { continuation.yield(remember(info)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The link shown and e-mailed after a purchase on the web (scheme `rc-8c5e78f56b`, see Config/Artura-Info.plist):
    /// gives that purchase to this phone's customer, with or without an account. Other links are ignored.
    static func redeem(_ url: URL) async {
        guard Purchases.isConfigured, let redemption = url.asWebPurchaseRedemption else { return }
        // Success arrives through `webProChanges`. An expired link makes RevenueCat e-mail a new one.
        _ = await Purchases.shared.redeemWebPurchase(redemption)
    }

    private static func remember(_ info: CustomerInfo) -> Bool {
        let stores: Set<Store> = [.rcBilling, .stripe, .paddle, .promotional]
        let active = info.entitlements.active[entitlement].map { stores.contains($0.store) } ?? false
        UserDefaults.standard.set(active, forKey: webProKey)
        return active
    }

    /// Records a purchase made with StoreKit 2, right after `product.purchase()`.
    static func record(_ result: StoreKit.Product.PurchaseResult) async {
        guard Purchases.isConfigured else { return }
        _ = try? await Purchases.shared.recordPurchase(result)
    }

    /// Sends the subscriptions bought before RevenueCat was in the app, once per install.
    static func syncExistingPurchasesOnce() async {
        guard Purchases.isConfigured, !UserDefaults.standard.bool(forKey: syncedKey) else { return }
        do {
            _ = try await Purchases.shared.syncPurchases()
            UserDefaults.standard.set(true, forKey: syncedKey)
        } catch {
            // Tried again at the next launch.
        }
    }

    /// Products of RevenueCat's current offering (see `PlanSet`). nil if RevenueCat can't be reached in
    /// 8 seconds or the offering has no yearly plan the App Store knows: the app keeps the plans it has.
    static func currentPlans() async -> PlanSet? {
        guard Purchases.isConfigured else { return nil }
        return await withTaskGroup(of: PlanSet?.self) { group in
            group.addTask {
                guard let offerings = try? await Purchases.shared.offerings() else { return nil }
                return plans(of: offerings.current)
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private static func plans(of current: Offering?) -> PlanSet? {
        guard let current, let yearly = current.annual?.storeProduct.productIdentifier else { return nil }
        let exitOff = (current.metadata["exit_offer"] as? Bool) == false
        let exit = exitOff ? nil : (current.package(identifier: "exit")?.storeProduct.productIdentifier ?? PlanSet.builtIn.exit)
        return PlanSet(yearly: yearly,
                       monthly: current.monthly?.storeProduct.productIdentifier ?? PlanSet.builtIn.monthly,
                       exit: exit, offering: current.identifier)
    }

    /// After "Restore purchases": lets RevenueCat see the restored subscription too.
    static func syncAfterRestore() async {
        guard Purchases.isConfigured else { return }
        _ = try? await Purchases.shared.syncPurchases()
    }
}
