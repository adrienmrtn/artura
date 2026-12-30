import Foundation

/// App Store rating prompt during the first lesson read in the app, at the last "Continue" but one.
/// Asked once ever. The onboarding's guided tour is not concerned (it asks on its own screen).
enum RatingPrompt {
    private static let askedKey = "ratingLessonAsked"

    /// The last "Continue" but one: a single block is still hidden.
    static func isMoment(revealed: Int, total: Int) -> Bool { revealed >= total - 1 }

    /// True once ever: at the last "Continue" but one of the first lesson read that far. Marks the prompt as asked.
    static func shouldAsk(revealed: Int, total: Int) -> Bool {
        let defaults = UserDefaults.standard
        guard isMoment(revealed: revealed, total: total), !defaults.bool(forKey: askedKey) else { return false }
        defaults.set(true, forKey: askedKey)
        return true
    }
}
