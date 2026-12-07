import Foundation
import NudgeEngine
import Testing
@testable import NudgeInator

/// A tap on a notification (#578, spec #589 seam 2): the app model shows the reminder it's about,
/// once the store is read, and only while the app still holds it. What a test asserts is the route
/// the tab shell follows.
@MainActor
struct NotificationTapTests {
    typealias Phone = SharingAdapterTests.Phone

    let pills = Reminder(
        title: "Take the pills",
        dueTime: NewYork.local(2026, 10, 15, 8, 30),
        repeatRule: .everyDay,
        strength: .firm,
        pace: .consistent(wait: 10 * 60),
        breakThroughFocus: true
    )

    @Test func tappingANotificationForAReminderTheAppHoldsShowsItsDetails() async throws {
        let phone = try Phone()
        await phone.launch()
        phone.model.add(pills)

        await phone.model.open(.reminder(pills.id))

        #expect(phone.model.route == .reminderDetails(pills.id))
    }

    /// Deleted or removed since the notification came: the app opens as it was, with no "not found"
    /// page (#578), unlike the alarm's Open. A received reminder its sender deleted is canceled but
    /// still held, so its details open (Q59).
    @Test func tappingANotificationForAReminderTheAppNoLongerHoldsGoesNowhere() async throws {
        let phone = try Phone()
        await phone.launch()

        await phone.model.open(.reminder(pills.id))

        #expect(phone.model.route == nil)
    }

    /// A tap can launch the app: the route waits for the store to be read, as the alarm's Open's
    /// does, or the reminder would look missing.
    @Test func aTapThatLaunchesTheAppShowsTheReminderOnceTheStoreIsRead() async throws {
        let phone = try Phone()
        await phone.launch()
        phone.model.add(pills)
        await phone.model.waitUntilApplied()
        phone.relaunch()

        await phone.model.open(.reminder(pills.id))

        #expect(phone.model.route == .reminderDetails(pills.id))
    }

    @Test func tappingASenderNoticeShowsTheSentRemindersDetails() async throws {
        let phone = try Phone(seed: SharingData(sentReminders: [SentReminder(reminder: pills, revision: 0)]))
        await phone.launch()

        await phone.model.open(.sentReminder(pills.id))

        #expect(phone.model.route == .sentReminderDetails(pills.id))
    }

    /// A Sender notice that launches the app: the tap comes before the account read that opens the
    /// sharing store has run, and still finds the sent reminder.
    @Test func aSenderNoticeThatLaunchesTheAppShowsTheSentRemindersDetails() async throws {
        let phone = try Phone(seed: SharingData(sentReminders: [SentReminder(reminder: pills, revision: 0)]))

        await phone.model.open(.sentReminder(pills.id))

        #expect(phone.model.route == .sentReminderDetails(pills.id))
    }

    @Test func tappingANoticeAboutASentReminderSinceDeletedGoesNowhere() async throws {
        let phone = try Phone()
        await phone.launch()

        await phone.model.open(.sentReminder(pills.id))

        #expect(phone.model.route == nil)
    }
}
