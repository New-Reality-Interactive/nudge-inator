#if DEBUG
import Foundation
import NudgeEngine

/// A setting a set can change, by the name the record keeps it under. Its value is text the app
/// reads and writes (`created.ascending` for the Reminders tab's sort, `consistent.600` for the
/// Default Pace, a sound's ID such as `chime` for the Default Alarm Sound); the seed only keeps and restores it.
public enum SeedSetting: String, Sendable {
    case defaultPace
    case defaultAlarmSound
    case remindersSort
    /// The quiet hours schedules (#370), as `SeedSettingText` in the app writes them.
    case quietHours
    /// Whether How Quiet Hours Work has been seen (#468): `seen` or `unseen`.
    case quietHoursTutorial
    /// Whether onboarding has finished (#547): `seen` or `unseen`.
    case onboarding
}

/// The value of a seen-flag setting, such as `.quietHoursTutorial`: how a set and the record write it.
public enum SeedSeenText {
    public static let seen = "seen"
    public static let unseen = "unseen"
}

/// One reminder of a set. Its ID is fixed, so a second load replaces it and removal finds it
/// without looking at its title. It is built with Break Through Focus off: it defaults to on, which
/// can schedule a real alarm, and uninstalling the app doesn't remove those.
public struct SeedReminder: Sendable {
    public var id: UUID
    public var title: String
    public var notes: String
    /// Names from the set's `tags`.
    public var tagNames: [String]
    /// Seconds from the load to the due time, rounded down to the whole minute, since nothing on
    /// screen shows seconds; negative is already due.
    public var dueIn: TimeInterval
    /// Seconds before the load it was created, so the Reminders tab has dates to sort by.
    public var createdAgo: TimeInterval
    public var strength: Strength
    public var repeatRule: RepeatRule?
    /// Mine, or a copy received through a connection (ticket 197's set).
    public var origin: ReminderOrigin
    /// Default Alarm unless a set gives a tone (#458's set).
    public var alarmSound: AlarmSound
    /// Escalating unless a set gives a shorter wait, so a check needn't sit through a ladder's waits.
    public var pace: Pace
    /// Off unless a set rings on purpose (#379): with it on, a Firm or Relentless reminder's Urgent
    /// nudges are real AlarmKit alarms, which uninstalling the app doesn't remove, so `clean` is
    /// what cancels them. Only the sets the tests name may turn it on.
    public var breakThroughFocus: Bool
    /// Paused at the load (#628), through the app's own pause, once the set's reminders are added.
    public var paused: Bool

    public init(
        id: UUID,
        title: String,
        notes: String = "",
        tagNames: [String] = [],
        dueIn: TimeInterval,
        createdAgo: TimeInterval = 0,
        strength: Strength = .gentle,
        repeatRule: RepeatRule? = nil,
        origin: ReminderOrigin = .mine,
        alarmSound: AlarmSound = .default,
        pace: Pace = .escalating,
        breakThroughFocus: Bool = false,
        paused: Bool = false
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.tagNames = tagNames
        self.dueIn = dueIn
        self.createdAgo = createdAgo
        self.strength = strength
        self.repeatRule = repeatRule
        self.origin = origin
        self.alarmSound = alarmSound
        self.pace = pace
        self.breakThroughFocus = breakThroughFocus
        self.paused = paused
    }

    /// A reminder ID that never changes, so the same set always has the same IDs. `number` is
    /// unique within the module's sets (a test checks).
    public static func fixedID(_ number: UInt8) -> UUID {
        UUID(uuid: (0x5E, 0xED, 0x00, 0x01, 0x00, 0x00, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, number))
    }

    private static func wholeMinute(of date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    func reminder(tagIDs: [Tag.ID], now: Date) -> Reminder {
        Reminder(
            id: id,
            title: title,
            notes: notes,
            tagIDs: tagIDs,
            dueTime: Self.wholeMinute(of: now.addingTimeInterval(dueIn)),
            repeatRule: repeatRule,
            strength: strength,
            pace: pace,
            breakThroughFocus: breakThroughFocus,
            alarmSound: alarmSound,
            createdAt: now.addingTimeInterval(-createdAgo),
            origin: origin
        )
    }
}

/// A span before the load that reads as quiet hours (#369): quiet hours that were on over it and
/// were turned off at the load, so the set's nudges due in it count as held and a reminder that gave
/// up since closes Missed with a held count. The person's own quiet hours aren't changed.
public struct SeedQuietSpan: Sendable {
    /// Seconds from the load to the span's start; negative, as it is in the past.
    public var startIn: TimeInterval
    public var length: TimeInterval

    public init(startIn: TimeInterval, length: TimeInterval) {
        self.startIn = startIn
        self.length = length
    }
}

/// A quiet hours schedule timed from the load (#379), for a check of what a window does to nudges
/// that are due minutes away: on every day, from `startIn` seconds after the load, rounded down to
/// the whole minute as a due time is, and lasting `length`. It replaces the person's schedules for
/// the check, and `clean` puts them back. Read from the phone's clock at the load, so a load within
/// minutes of a daylight saving change, or a change of time zone before the check, can put it an
/// hour off.
public struct SeedQuietWindow: Equatable, Sendable {
    public var startIn: TimeInterval
    public var length: TimeInterval

    public init(startIn: TimeInterval, length: TimeInterval) {
        self.startIn = startIn
        self.length = length
    }

    /// The schedule's start and end as the clock reads them. The end is not included, and a window
    /// that crosses midnight wraps onto the next day's clock.
    public func times(from load: Date, calendar: Calendar) -> (start: TimeOfDay, end: TimeOfDay) {
        let start = Date(timeIntervalSinceReferenceDate: (load.addingTimeInterval(startIn).timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        return (timeOfDay(start, calendar), timeOfDay(start.addingTimeInterval(length), calendar))
    }

    private func timeOfDay(_ date: Date, _ calendar: Calendar) -> TimeOfDay {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return TimeOfDay(wrappingMinutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    /// As `SeedSettingText` in the app reads a schedule: `22:00-07:00 SU,MO,TU,WE,TH,FR,SA on`.
    func text(from load: Date, calendar: Calendar) -> String {
        let times = times(from: load, calendar: calendar)
        return "\(times.start.clockText)-\(times.end.clockText) SU,MO,TU,WE,TH,FR,SA on"
    }
}

extension TimeOfDay {
    /// `07:05`, as a schedule's text writes a time.
    var clockText: String { String(format: "%02d:%02d", hour, minute) }
}

/// A named set of test data for one manual device check. Add one by writing a file like
/// `SearchSet.swift` and listing it in `SeedSet.all`.
public struct SeedSet: Sendable {
    /// What a launch names it by: `NUDGE_SEED=<name>`. Not `clean`, which removes.
    public var name: String
    /// Tag names the reminders use. A tag the person already has under a name is used as it is.
    public var tags: [String]
    /// Settings the check needs; removal puts them back as they were.
    public var settings: [SeedSetting: String]
    /// A span before the load that reads as quiet hours, or `nil`.
    public var quietHoursBefore: SeedQuietSpan?
    /// A schedule timed from the load, or `nil`. It is written as the `quietHours` setting, so it
    /// replaces any `settings` value for it.
    public var quietWindow: SeedQuietWindow?
    public var reminders: [SeedReminder]

    public init(
        name: String,
        tags: [String] = [],
        settings: [SeedSetting: String] = [:],
        quietHoursBefore: SeedQuietSpan? = nil,
        quietWindow: SeedQuietWindow? = nil,
        reminders: [SeedReminder]
    ) {
        self.name = name
        self.tags = tags
        self.settings = settings
        self.quietHoursBefore = quietHoursBefore
        self.quietWindow = quietWindow
        self.reminders = reminders
    }
}

extension SeedSet {
    /// The settings a load applies: `settings`, with the `quietHours` one written from `quietWindow`
    /// as of the load, so the schedule and the reminders' due times count from the same instant.
    func settings(at load: Date, calendar: Calendar) -> [SeedSetting: String] {
        var settings = settings
        if let quietWindow {
            settings[.quietHours] = quietWindow.text(from: load, calendar: calendar)
        }
        return settings
    }

    /// Every set a launch can name.
    public static let all: [SeedSet] = [.search, .dueDates, .swipeTiles, .tagSearch, .lastTag, .nameOrder, .deliveredNudges, .keptOrder, .received, .fromOthers, .rowSwipes, .urgencyCards, .alarmSound, .detailsSound, .useForAll, .missedNote, .quietHoursPage, .quietHoursNone, .quietHoursTutorial, .quietHoursBanner, .quietHoursBannerEmpty, .quietHoursWindow, .quietHoursRinging, .quietHoursEdit, .quietHoursQuietNow, .myDayDays, .onboarding, .nowCardTitles, .pausedPastDue]
}
#endif
