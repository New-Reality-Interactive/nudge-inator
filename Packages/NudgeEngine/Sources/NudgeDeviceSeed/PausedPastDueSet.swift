#if DEBUG
import Foundation

extension SeedSet {
    /// #628's phone check of Resume through Choose a New Time: one one-time reminder, paused at the
    /// load and due at the next whole minute, so it falls due while paused, as #266's VO7 reminder
    /// did. Resume then has no time left and asks Choose a New Time. Paused, it schedules nothing.
    static let pausedPastDue = SeedSet(
        name: "paused-past-due",
        reminders: [
            SeedReminder(id: SeedReminder.fixedID(81), title: "Call the plumber", dueIn: minute, createdAgo: day, paused: true),
        ]
    )
}

private let minute: TimeInterval = 60
private let day: TimeInterval = 86400
#endif
