import Foundation
import StoreKit
import UserNotifications

// MARK: - Reminders

enum Reminder {
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Schedules the daily notification at the chosen time (minutes since midnight).
    static func scheduleDaily(atMinutes minutes: Int) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["artura.daily"])
        let content = UNMutableNotificationContent()
        content.title = L("Your artwork of the day is waiting")
        content.body = L("Five minutes to look, understand, and remember.")
        content.sound = .default
        var components = DateComponents()
        components.hour = minutes / 60
        components.minute = minutes % 60
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        center.add(UNNotificationRequest(identifier: "artura.daily", content: content, trigger: trigger))
    }

    static func cancelDaily() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["artura.daily"])
    }

    /// Notifies one day before the free trial ends (3 days by default).
    static func scheduleTrialEnding(trialDays: Int = 3) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["artura.trial"])
        let content = UNMutableNotificationContent()
        content.title = L("Your free trial ends tomorrow")
        content.body = L("Keep going with Artura Pro, or cancel in one tap.")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(max(1, trialDays - 1)) * 24 * 3600, repeats: false)
        center.add(UNNotificationRequest(identifier: "artura.trial", content: content, trigger: trigger))
    }
}

// MARK: - Artura Pro subscription (StoreKit 2)

/// The 3 products the paywalls show. They come from RevenueCat's current offering, so a price or free
/// trial test is run from the RevenueCat dashboard (Experiments, or by changing the current offering),
/// without a new version of the app. In the offering:
///  - package "$rc_annual" (Annual): the yearly plan of every paywall;
///  - package "$rc_monthly" (Monthly): the monthly plan of the plans screen;
///  - custom package "exit": the offer shown once when the visitor is about to leave the onboarding paywall
///    (more free days and/or a lower price). Missing: the gift offer below. To show no exit offer at all,
///    set `"exit_offer": false` in the offering's metadata.
struct PlanSet: Codable, Equatable, Sendable {
    var yearly: String
    var monthly: String
    /// nil: no exit offer.
    var exit: String?
    /// RevenueCat offering identifier, for the analytics ("built-in" when RevenueCat could not be reached).
    var offering: String

    /// The plans of the app before the tests: shown until RevenueCat answers, and if it never does.
    static let builtIn = PlanSet(yearly: "Artura_yearly", monthly: "Artura_monthly",
                                 exit: "Artura_yearly_gift", offering: "built-in")

    private static let savedKey = "planSet"

    /// The plans RevenueCat gave last time: the same visitor keeps seeing the same prices from one launch to the next.
    static var saved: PlanSet? {
        UserDefaults.standard.data(forKey: savedKey).flatMap { try? JSONDecoder().decode(PlanSet.self, from: $0) }
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.savedKey) }
    }

    var ids: Set<String> { Set([yearly, monthly] + (exit.map { [$0] } ?? [])) }
}

@MainActor
final class ProStore: ObservableObject {
    @Published var products: [Product] = []
    /// Products shown by the paywalls (see `PlanSet`).
    @Published private(set) var plans = PlanSet.saved ?? .builtIn
    @Published var isPro = false
    @Published var isPurchasing = false
    @Published var lastError: String?

    /// An App Store subscription is active on this Apple account.
    private var storePro = false
    /// The Artura account has Pro from the web (see `RevenueCatBridge.webPro`).
    private var webPro = RevenueCatBridge.savedWebPro

    private var updatesTask: Task<Void, Never>?
    private var webTask: Task<Void, Never>?

    init() {
        RevenueCatBridge.configure()
        MetaBridge.configure()
        isPro = webPro
        Analytics.isPro = webPro
        webTask = Task { [weak self] in
            for await active in RevenueCatBridge.webProChanges() { self?.setPro(web: active) }
        }
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                    await self?.refreshEntitlements()
                }
            }
        }
        Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshEntitlements()
        }
    }

    /// The offering's product, or the built-in one if the App Store doesn't return it.
    private func product(_ id: String?, fallback: String?) -> Product? {
        products.first { $0.id == id } ?? products.first { $0.id == fallback }
    }

    var yearly: Product? { product(plans.yearly, fallback: PlanSet.builtIn.yearly) }
    var monthly: Product? { product(plans.monthly, fallback: PlanSet.builtIn.monthly) }
    /// Exit offer of the onboarding paywall (nil: none).
    var yearlyExtended: Product? { plans.exit.flatMap { product($0, fallback: PlanSet.builtIn.exit) } }

    /// Free trial of the yearly plan, for the texts that announce it ("Try 3 days free").
    var trialDays: Int { yearly?.trialDays ?? 3 }

    func loadProducts() async {
        // First the plans known on this phone, so the paywalls never wait for RevenueCat…
        await load(plans)
        // …then the ones of RevenueCat's current offering (they change only with a test or a new offering).
        if let fresh = await RevenueCatBridge.currentPlans(), fresh != plans {
            fresh.save()
            plans = fresh
            await load(fresh)
        }
        Analytics.track("plans_loaded", ["offering": plans.offering, "yearly": yearly?.id ?? "none",
                                         "exit": yearlyExtended?.id ?? "none"])
    }

    private func load(_ set: PlanSet) async {
        do {
            products = try await Product.products(for: set.ids.union(PlanSet.builtIn.ids))
            lastError = nil
        } catch {
            lastError = L("Couldn't load the plans.")
        }
    }

    func refreshEntitlements() async {
        var pro = false
        for await entitlement in Transaction.currentEntitlements {
            // Every Artura subscription unlocks Artura Pro, including the test plans of the offerings.
            if case .verified(let transaction) = entitlement,
               transaction.productType == .autoRenewable,
               transaction.revocationDate == nil {
                pro = true
            }
        }
        setPro(store: pro)
        // Subscriptions started before RevenueCat was added: sent to it once.
        if pro { await RevenueCatBridge.syncExistingPurchasesOnce() }
        // Not awaited: a purchase or a restore doesn't wait for RevenueCat's answer.
        Task { [weak self] in
            let web = await RevenueCatBridge.webPro()
            self?.setPro(web: web)
        }
    }

    /// Artura Pro: an App Store subscription, or Pro bought on the web with the account.
    private func setPro(store: Bool? = nil, web: Bool? = nil) {
        if let store { storePro = store }
        if let web { webPro = web }
        let pro = storePro || webPro
        if isPro != pro { isPro = pro }
        Analytics.isPro = pro
    }

    /// Starts the purchase. Returns true if the subscription is active at the end.
    func purchase(_ product: Product) async -> Bool {
        Analytics.track("purchase_started", ["product": product.id, "price": product.displayPrice])
        isPurchasing = true
        lastError = nil
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            Task { await RevenueCatBridge.record(result) }
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                    Analytics.track("purchase_succeeded", ["product": product.id, "price": product.displayPrice])
                    return true
                }
                lastError = L("The purchase couldn't be verified.")
                return false
            case .userCancelled:
                Analytics.track("purchase_cancelled", ["product": product.id])
                return false
            case .pending:
                Analytics.track("purchase_pending", ["product": product.id])
                return false
            @unknown default:
                return false
            }
        } catch {
            lastError = L("The purchase failed. Try again in a moment.")
            return false
        }
    }

    func restore() async {
        try? await AppStore.sync()
        await refreshEntitlements()
        await RevenueCatBridge.syncAfterRestore()
    }
}

extension Product {
    /// Length of the free trial in days, read from the product's introductory offer.
    var trialDays: Int? {
        guard let offer = subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        let count = offer.period.value * offer.periodCount
        switch offer.period.unit {
        case .day: return count
        case .week: return count * 7
        case .month: return count * 30
        case .year: return count * 365
        @unknown default: return nil
        }
    }
}

/// What the free trial screens display: price and duration, read from the StoreKit product.
struct TrialOffer {
    let product: Product?
    let trialDays: Int
    /// "$29.99"
    let yearlyPrice: String
    /// "$2.50"
    let monthlyPrice: String
    /// "$0.00"
    let zeroPrice: String
    /// Yearly price as a number, to compute the discount of the gift offer.
    let yearlyAmount: Decimal

    /// `allowNoTrial`: also a plan without free trial (trialDays 0), for the exit offer.
    init?(_ product: Product?, allowNoTrial: Bool = false) {
        guard let product, let days = product.trialDays ?? (allowNoTrial ? 0 : nil) else { return nil }
        self.product = product
        trialDays = days
        yearlyPrice = product.displayPrice
        yearlyAmount = product.price
        monthlyPrice = (product.price / 12).formatted(product.priceFormatStyle)
        zeroPrice = Decimal(0).formatted(product.priceFormatStyle)
    }

    /// Sample values, used while the StoreKit product is not available (products not yet created in
    /// App Store Connect, screenshots). Nothing can be bought with it: the trial button just opens the app.
    init(previewDays: Int, gift: Bool = false) {
        product = nil
        trialDays = previewDays
        yearlyPrice = gift ? "$17.99" : "$29.99"
        yearlyAmount = gift ? Decimal(string: "17.99")! : Decimal(string: "29.99")!
        monthlyPrice = gift ? "$1.50" : "$2.50"
        zeroPrice = "$0.00"
    }
}
