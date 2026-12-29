import Foundation
import StoreKit
import UserNotifications

// MARK: - Reminders

/// Used from the main thread only.
enum Reminder {
    /// What a reminder opens, in its `userInfo` (`ReminderTap`): the id of an artwork, or `LessonLink.today`.
    static let artworkKey = "artwork"
    private static let daily = "artura.daily"

    /// Time chosen, in minutes since midnight. Nil when the reminder is off.
    private static var minutes: Int?
    /// The artworks of the coming days, as the widget has them.
    private static var days: [(day: Date, artwork: Artwork)] = []

    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Schedules the daily reminders at the chosen time (minutes since midnight).
    static func scheduleDaily(atMinutes chosen: Int) {
        minutes = chosen
        plan()
    }

    static func cancelDaily() {
        minutes = nil
        removeDaily()
    }

    /// The setting saved in the profile, each time the app comes to the front.
    static func restore(on: Bool, minutes chosen: Int) {
        guard on else { return }
        scheduleDaily(atMinutes: chosen)
    }

    /// The artworks of the coming days, in the app's language: the reminders name them.
    static func update(_ coming: [(day: Date, artwork: Artwork)]) {
        days = coming
        plan()
    }

    /// All the reminders are written again each time: always the artworks and the language of now, never twice the same day.
    private static func plan() {
        guard let minutes else { return }
        removeDaily()
        let center = UNUserNotificationCenter.current()
        for (index, item) in ReminderPlan.items(days: days.map(\.day), minutes: minutes).enumerated() {
            let content = UNMutableNotificationContent()
            content.title = L("Your artwork of the day is waiting")
            if let named = item.named {
                let artwork = days[named].artwork
                content.body = "\(artwork.title) · \(artwork.artist)"
                content.userInfo = [artworkKey: artwork.id]
            } else {
                content.body = L("Five minutes to look, understand, and remember.")
                content.userInfo = [artworkKey: LessonLink.today]
            }
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: item.date, repeats: item.repeats)
            center.add(UNNotificationRequest(identifier: "\(daily).\(index)", content: content, trigger: trigger))
        }
    }

    private static func removeDaily() {
        // "artura.daily" alone: the reminder of the versions before 2.7.2, the same every day.
        let ids = [daily] + (0..<ReminderPlan.limit).map { "\(daily).\($0)" }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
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

/// A reminder was tapped: the lesson of its artwork opens (`LessonLink`), even if the app was closed.
final class ReminderTap: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderTap()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.content.userInfo[Reminder.artworkKey] as? String
        if let id, response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in LessonLink.shared.request(id, from: "reminder") }
        }
        completionHandler()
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
    /// The plans are being asked to the App Store.
    @Published private(set) var isLoading = false
    /// Products shown by the paywalls (see `PlanSet`).
    @Published private(set) var plans = PlanSet.saved ?? .builtIn
    @Published var isPro = false
    @Published var isPurchasing = false
    @Published var lastError: String?

    /// An App Store subscription is active on this Apple account.
    private var storePro = false
    /// The Artura account has Pro from the web (see `RevenueCatBridge.webPro`).
    private var webPro = RevenueCatBridge.savedWebPro
    /// Subscription groups whose free trial this Apple account has already used: it would be charged at once.
    private var usedTrials: Set<String> = []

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

    /// Free trial of the yearly plan, for the texts that announce it ("Try 3 days free"). Nil: nothing to promise.
    var trialDays: Int? { trialDays(of: yearly) }

    /// "Try 3 days free", or "Unlock Artura Pro" without a free trial.
    var trialLabel: String { trialDays.map { L("Try %@ days free", "\($0)") } ?? L("Unlock Artura Pro") }

    /// Free trial this visitor would really get with a plan.
    func trialDays(of product: Product?) -> Int? {
        guard let product, let days = product.trialDays else { return nil }
        if let group = product.subscription?.subscriptionGroupID, usedTrials.contains(group) { return nil }
        return days
    }

    /// `allowNoTrial`: also a plan without free trial (trialDays 0).
    func offer(_ product: Product?, allowNoTrial: Bool = false) -> TrialOffer? {
        guard let product, let days = trialDays(of: product) ?? (allowNoTrial ? 0 : nil) else { return nil }
        return TrialOffer(product, trialDays: days)
    }

    func loadProducts() async {
        // One request at a time: a second screen waits for the first one's answer (`isLoading`).
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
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
            let loaded: [Product] = try await (AppDebug.flag("noPlans") ? [] : Product.products(for: set.ids.union(PlanSet.builtIn.ids)))
            // An empty answer is a failure too: the plans already known stay.
            guard !loaded.isEmpty else {
                if products.isEmpty { lastError = L("Couldn't load the plans.") }
                return
            }
            var used: Set<String> = []
            var known: Set<String> = []
            for subscription in loaded.compactMap(\.subscription) where known.insert(subscription.subscriptionGroupID).inserted {
                if await !subscription.isEligibleForIntroOffer { used.insert(subscription.subscriptionGroupID) }
            }
            usedTrials = used
            products = loaded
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
                    if transaction.startsFreeTrial { AdCounter.countTrial() }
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

    /// See `ProStore.offer`, which knows the free trial this visitor can really have (0: none).
    init(_ product: Product, trialDays: Int) {
        self.product = product
        self.trialDays = trialDays
        yearlyPrice = product.displayPrice
        yearlyAmount = product.price
        monthlyPrice = (product.price / 12).formatted(product.priceFormatStyle)
        zeroPrice = Decimal(0).formatted(product.priceFormatStyle)
    }

    #if DEBUG
    /// Sample values, for the screenshots only (`-onbPreviewOffer YES`): never a price made up in the real app.
    init(previewDays: Int, gift: Bool = false) {
        product = nil
        trialDays = previewDays
        yearlyPrice = gift ? "$17.99" : "$29.99"
        yearlyAmount = gift ? Decimal(string: "17.99")! : Decimal(string: "29.99")!
        monthlyPrice = gift ? "$1.50" : "$2.50"
        zeroPrice = "$0.00"
    }
    #endif
}
