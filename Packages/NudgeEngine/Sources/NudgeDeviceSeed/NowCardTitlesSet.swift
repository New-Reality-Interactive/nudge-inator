#if DEBUG
import Foundation

extension SeedSet {
    /// #599's phone check of the Now card's title in landscape at the accessibility sizes. Reply to
    /// Alex about the lease is the title that was cut off ("Reply to Alex about the l…"), and the
    /// longer one wraps to more lines still; Stretch break is the short card whose Done is pressed,
    /// so the long titles are seen before and after Done on another card. All three are Nudging and
    /// Gentle, as every set is, so no alarm is scheduled.
    static let nowCardTitles = SeedSet(
        name: "now-card-titles",
        reminders: [
            SeedReminder(id: SeedReminder.fixedID(78), title: "Reply to Alex about the lease", dueIn: -5 * minute, createdAgo: day),
            SeedReminder(
                id: SeedReminder.fixedID(79),
                title: "Book the car's annual service and ask about the squeaky brakes",
                dueIn: -10 * minute, createdAgo: day
            ),
            SeedReminder(id: SeedReminder.fixedID(80), title: "Stretch break", dueIn: -15 * minute, createdAgo: day),
        ]
    )
}

private let minute: TimeInterval = 60
private let day: TimeInterval = 86400
#endif
