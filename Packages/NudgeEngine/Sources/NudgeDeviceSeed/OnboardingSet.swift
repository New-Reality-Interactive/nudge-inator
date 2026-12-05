#if DEBUG
import Foundation

extension SeedSet {
    /// #547's phone check of onboarding's Continue: onboarding not finished, so its Welcome opens over
    /// the app as on a fresh install, without uninstalling. Continue finishes it again, and `clean`
    /// puts back whatever the phone had. No reminders.
    static let onboarding = SeedSet(
        name: "onboarding",
        settings: [.onboarding: SeedSeenText.unseen],
        reminders: []
    )
}
#endif
