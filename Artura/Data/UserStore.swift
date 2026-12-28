import Foundation

/// The user's profile and progress, stored on the device.
final class UserStore: ObservableObject {
    struct Profile: Codable, Equatable {
        var onboarded = false
        var gender: String?
        var flashKnown: [String] = []
        var phoneHours: Double = 4
        var arts: [String] = ["peinture"]
        var goal: String?
        var level: String?
        var liked: [String] = []
        var movements: [String] = []
        var minutes = 5
        var firstCourse: String?
        var reminderMinutes = 510
        var reminderOn = false
        var avatar = 0
        var playedDays: [String] = []
        var opened: [String] = []
        var favorites: [String] = []
        var completedLessons: [String] = []
        var gamesWon = 0
        var appleUserId: String?
        var googleUserId: String?
        var firstName: String?
        /// Day (yyyy-MM-dd) each lesson was last completed.
        var lessonDays: [String: String]?
        /// Today's practice: the day it applies to and the number of questions already answered.
        var trainingDay: String?
        var trainingCount: Int?
        /// Réponses aux questions de l'onboarding (optionnelles : absentes des anciens profils).
        var unknownArt: String?
        var museumHabit: String?
        /// Where the person heard about the app ("TikTok", "A friend or family"…).
        var heardFrom: String?
        /// Motivations choisies à l'onboarding (plusieurs possibles).
        var goals: [String]?
        /// Artworks bookmarked from the feed ("save for later"), separate from favorites.
        var saved: [String]?
        /// Daily review: the day it was last completed.
        var reviewDay: String?
        /// The lesson a free reader can read in full today: the day, and the first lesson opened that day.
        var freeLessonDay: String?
        var freeLessonId: String?
    }

    @Published var profile: Profile {
        didSet {
            save()
            if profile != oldValue { scheduleUpload() }
        }
    }

    /// "apple" or "google" when the progress is saved online (Supabase account), nil otherwise.
    @Published private(set) var accountProvider: String? = SupabaseAuth.provider

    private let key = "artura.profile.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(Profile.self, from: data) {
            profile = decoded
        } else {
            profile = Profile()
        }
        OnboardingDebug.prepare(&profile)
        AppDebug.prepare(&profile)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: Streak

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func dayKey(_ date: Date) -> String { dayFormatter.string(from: date) }

    var playedToday: Bool { profile.playedDays.contains(Self.dayKey(Date())) }

    /// Number of consecutive days, counting today or yesterday as the last day.
    var streak: Int {
        let days = Set(profile.playedDays)
        let cal = Calendar.current
        var cursor = Date()
        if !days.contains(Self.dayKey(cursor)) {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: cursor),
                  days.contains(Self.dayKey(yesterday)) else { return 0 }
            cursor = yesterday
        }
        var count = 0
        while days.contains(Self.dayKey(cursor)) {
            count += 1
            guard let previous = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }

    struct WeekDay: Identifiable {
        let id: Int
        let label: String
        let played: Bool
        let isToday: Bool
    }

    /// The 7 days of the current week (Monday → Sunday) with their state.
    var week: [WeekDay] {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let today = Date()
        // One-letter day names in the app's language, Monday first (the calendar's list starts on Sunday).
        var symbolCalendar = Calendar(identifier: .gregorian)
        symbolCalendar.locale = AppLanguage.locale
        let symbols = symbolCalendar.veryShortStandaloneWeekdaySymbols
        let labels = symbols.count == 7 ? Array(symbols[1...]) + [symbols[0]] : ["M", "T", "W", "T", "F", "S", "S"]
        guard let start = cal.dateInterval(of: .weekOfYear, for: today)?.start else { return [] }
        let days = Set(profile.playedDays)
        var result: [WeekDay] = []
        for i in 0..<7 {
            guard let d = cal.date(byAdding: .day, value: i, to: start) else { continue }
            result.append(WeekDay(id: i, label: labels[i], played: days.contains(Self.dayKey(d)), isToday: cal.isDate(d, inSameDayAs: today)))
        }
        return result
    }

    // MARK: Actions

    func markPlayedToday() {
        let k = Self.dayKey(Date())
        if !profile.playedDays.contains(k) { profile.playedDays.append(k) }
    }

    func recordGame(won: Bool) {
        Analytics.track("game_finished", ["won": won])
        markPlayedToday()
        if won { profile.gamesWon += 1 }
    }

    /// True if a free reader can read this lesson in full today.
    /// The first lesson opened in a day is the free one, and stays free all day.
    func claimFreeLesson(_ id: String) -> Bool {
        let today = Self.dayKey(Date())
        if profile.freeLessonDay != today {
            profile.freeLessonDay = today
            profile.freeLessonId = id
        }
        return profile.freeLessonId == id
    }

    func markOpened(_ id: String) {
        if !profile.opened.contains(id) { profile.opened.append(id) }
    }

    func completeLesson(_ id: String) {
        markOpened(id)
        if !profile.completedLessons.contains(id) { profile.completedLessons.append(id) }
        var days = profile.lessonDays ?? [:]
        days[id] = Self.dayKey(Date())
        profile.lessonDays = days
        markPlayedToday()
    }

    /// True if this lesson was completed today.
    func finishedToday(_ id: String) -> Bool {
        profile.lessonDays?[id] == Self.dayKey(Date())
    }

    // MARK: Today's practice

    static let trainingDailyGoal = 30

    var trainingDoneToday: Int {
        profile.trainingDay == Self.dayKey(Date()) ? (profile.trainingCount ?? 0) : 0
    }

    var trainingRemaining: Int { max(0, Self.trainingDailyGoal - trainingDoneToday) }

    var trainingFinished: Bool { trainingRemaining == 0 }

    func recordTrainingAnswer() {
        let count = trainingDoneToday + 1
        profile.trainingDay = Self.dayKey(Date())
        profile.trainingCount = count
    }

    func toggleFavorite(_ id: String) {
        Analytics.track("favorite_toggled", ["artwork": id, "on": !profile.favorites.contains(id)])
        if let i = profile.favorites.firstIndex(of: id) {
            profile.favorites.remove(at: i)
        } else {
            profile.favorites.append(id)
        }
    }

    func isFavorite(_ id: String) -> Bool { profile.favorites.contains(id) }

    // MARK: Saved artworks

    func toggleSaved(_ id: String) {
        Analytics.track("saved_toggled", ["artwork": id, "on": !(profile.saved?.contains(id) ?? false)])
        var saved = profile.saved ?? []
        if let i = saved.firstIndex(of: id) {
            saved.remove(at: i)
        } else {
            saved.append(id)
        }
        profile.saved = saved
    }

    func isSaved(_ id: String) -> Bool { profile.saved?.contains(id) ?? false }

    // MARK: Daily review

    /// True if today's review has already been completed.
    var reviewDoneToday: Bool { profile.reviewDay == Self.dayKey(Date()) }

    func completeReview() {
        Analytics.track("review_completed")
        profile.reviewDay = Self.dayKey(Date())
        markPlayedToday()
    }

    func toggleLiked(_ id: String, limit: Int = 3) {
        if let i = profile.liked.firstIndex(of: id) {
            profile.liked.remove(at: i)
        } else if profile.liked.count < limit {
            profile.liked.append(id)
        }
    }

    func toggleMovement(_ id: String) {
        if let i = profile.movements.firstIndex(of: id) {
            profile.movements.remove(at: i)
        } else {
            profile.movements.append(id)
        }
    }

    /// Returns the masculine or feminine form, based on the answer to the gender step.
    func agree(_ masculine: String, _ feminine: String) -> String {
        profile.gender == "femme" ? feminine : masculine
    }

    func resetAll() {
        profile = Profile()
    }

    // MARK: Account (progress saved online)

    private var uploadTask: Task<Void, Never>?
    /// The account whose saved progress was brought in since the app was opened. Nothing is sent before that:
    /// this phone's profile could be an empty one, and would take the place of the saved one.
    private var mergedAccount: String?

    /// Sends the profile a couple of seconds after the last change (several changes, one request).
    private func scheduleUpload() {
        guard accountProvider != nil else { return }
        uploadTask?.cancel()
        let snapshot = profile
        uploadTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, let session = await SupabaseAuth.validSession() else { return }
            if mergedAccount == session.userId {
                try? await ProgressSync.push(snapshot, session)
            } else {
                await pullAndMerge(session)
            }
        }
    }

    /// After Sign in with Apple or Google: opens (or creates) the Supabase account, brings back the
    /// progress saved online and combines it with this phone's, then saves the result online.
    @MainActor
    func connectAccount(provider: String, idToken: String, nonce: String?) async {
        do {
            let session = try await SupabaseAuth.signIn(provider: provider, idToken: idToken, nonce: nonce)
            await adopt(session)
        } catch {
            // stage "supabase": the provider gave a token, Supabase refused it (the reason says why).
            Analytics.track("account_failed", ["provider": provider, "stage": "supabase", "reason": SupabaseAuth.reason(error)])
        }
    }

    /// With an e-mail and a password: signs in, or creates the account when `create` is true.
    /// Throws so the screen can say what went wrong (wrong password, address already used…).
    @MainActor
    func connectEmail(_ email: String, password: String, create: Bool) async throws {
        do {
            let session = create
                ? try await SupabaseAuth.signUp(email: email, password: password)
                : try await SupabaseAuth.signIn(email: email, password: password)
            if create { Analytics.track("account_created", ["provider": "email"]) }
            await adopt(session)
        } catch {
            Analytics.track("account_failed", ["provider": "email", "stage": create ? "signup" : "signin",
                                               "reason": SupabaseAuth.reason(error)])
            throw error
        }
    }

    /// A new session: the account is this phone's, Pro bought with it follows, progress is combined.
    @MainActor
    private func adopt(_ session: SupabaseAuth.Session) async {
        accountProvider = session.provider
        Analytics.track("account_connected", ["provider": session.provider])
        await RevenueCatBridge.identify(session.userId)
        await pullAndMerge(session)
    }

    /// At launch and when the app comes back: brings in what was saved from another phone.
    @MainActor
    func refreshFromAccount() async {
        guard accountProvider != nil else { return }
        guard let session = await SupabaseAuth.validSession() else {
            accountProvider = SupabaseAuth.provider
            // The account was refused (not just offline): Pro bought with it on the web leaves this phone too.
            if accountProvider == nil { await RevenueCatBridge.forget() }
            return
        }
        await RevenueCatBridge.identify(session.userId)
        await pullAndMerge(session)
    }

    @MainActor
    private func pullAndMerge(_ session: SupabaseAuth.Session) async {
        let saved: Profile?
        do {
            saved = try await ProgressSync.pull(session)
        } catch {
            // Offline, or an answer that can't be read: not "nothing saved". Tried again at the next change or return.
            return
        }
        mergedAccount = session.userId
        guard let remote = saved else {
            try? await ProgressSync.push(profile, session)
            return
        }
        let merged = profile.merged(with: remote)
        if merged != profile { profile = merged }
        if merged != remote { try? await ProgressSync.push(merged, session) }
    }

    /// Signs out: the progress stays on this phone, and stays saved online for the next sign-in.
    @MainActor
    func signOut() async {
        uploadTask?.cancel()
        mergedAccount = nil
        await SupabaseAuth.signOut()
        await RevenueCatBridge.forget()
        accountProvider = nil
        Analytics.track("account_signed_out")
    }

    /// Deletes the account and its online copy. The progress stays on this phone. Throws if offline.
    @MainActor
    func deleteAccount() async throws {
        uploadTask?.cancel()
        try await SupabaseAuth.deleteAccount()
        mergedAccount = nil
        await RevenueCatBridge.forget()
        accountProvider = nil
        profile.appleUserId = nil
        profile.googleUserId = nil
        Analytics.track("account_deleted")
    }
}

/// Formats minutes since midnight (0..<1440) as a time in the app's language, e.g. "8:30 AM" in English, "08:30" in French.
func formatMinutes(_ minutes: Int) -> String {
    let h = (minutes / 60) % 24
    let m = minutes % 60
    guard let date = minutesCalendar.date(from: DateComponents(year: 2000, month: 1, day: 1, hour: h, minute: m)) else {
        return "\(h):\(m < 10 ? "0" : "")\(m)"
    }
    return minutesFormatter.string(from: date)
}

private let minutesCalendar: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC") ?? .current
    return cal
}()

private let minutesFormatter: DateFormatter = {
    let f = DateFormatter()
    f.calendar = minutesCalendar
    f.timeZone = minutesCalendar.timeZone
    f.locale = AppLanguage.locale
    f.setLocalizedDateFormatFromTemplate("jmm")
    return f
}()
