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
