import Foundation
import SwiftUI
import Testing
@testable import NudgeInator

/// How the tab shell follows a route (the alarm's Open) and a tap: one selection and one path on
/// Now, so both ways in push the same details.
struct ShellNavigationTests {
    @Test func aReminderRoutePushesItsDetailsOnNow() {
        let id = UUID()
        var navigation = ShellNavigation(selection: .tags)

        navigation.follow(.reminderDetails(id))

        #expect(navigation.selection == .now)
        #expect(navigation.nowPath == [OpenedReminder(id: id)])
    }

    /// Now, with no reminder, is Now's list: whatever was pushed goes.
    @Test func aNowRouteShowsNowsListAgain() {
        var navigation = ShellNavigation(selection: .settings)
        navigation.nowPath = [OpenedReminder(id: UUID()), OpenedReminder(id: UUID())]

        navigation.follow(.now)

        #expect(navigation.selection == .now)
        #expect(navigation.nowPath.isEmpty)
    }

    /// The alarm's Open for a reminder whose details are already on screen leaves one copy, not a
    /// second push on top.
    @Test func aRouteToTheReminderAlreadyOpenLeavesOneCopy() {
        let id = UUID()
        var navigation = ShellNavigation()
        navigation.nowPath = [OpenedReminder(id: id)]

        navigation.follow(.reminderDetails(id))

        #expect(navigation.nowPath == [OpenedReminder(id: id)])
    }

    /// An ID the engine doesn't hold still pushes, and the pushed screen says "not found": the
    /// route carries whatever ID it is given, `AppModel.showReminder`'s unknown IDs included.
    @Test func aRouteToAnyIDPushesItsDetailsScreen() {
        let id = UUID()
        var navigation = ShellNavigation()

        navigation.follow(.reminderDetails(id))

        #expect(navigation.nowPath == [OpenedReminder(id: id)])
    }

    /// My Day has a stack of its own (the mockup's `stacks.day`). The alarm's Open goes to Now and
    /// leaves what was open on My Day where it is.
    @Test func routesLeaveMyDaysStackAlone() {
        let open = OpenedReminder(id: UUID())
        var navigation = ShellNavigation(selection: .myDay)
        navigation.dayPath = [open]

        navigation.follow(.reminderDetails(UUID()))
        #expect(navigation.selection == .now)
        #expect(navigation.dayPath == [open])

        navigation.follow(.now)
        #expect(navigation.dayPath == [open])
    }

    /// A tap on a Sender notice (#578): Reminders, with Sent chosen and only that sent
    /// reminder's details over it, so Back goes to Sent. Now keeps what it had.
    @Test func aSentReminderRouteShowsItsDetailsOverSent() {
        let id = UUID()
        let open = OpenedReminder(id: UUID())
        var navigation = ShellNavigation(selection: .tags)
        navigation.nowPath = [open]
        navigation.remindersPath.append(OpenedReminder(id: UUID()))

        navigation.follow(.sentReminderDetails(id))

        #expect(navigation.selection == .reminders)
        #expect(navigation.mineOrSent == .sent)
        #expect(navigation.remindersPath == NavigationPath([OpenedSentReminder(id: id)]))
        #expect(navigation.nowPath == [open])
    }

    /// Manage People on Sent's empty state (ticket 202): Settings, with Connections over it and
    /// nothing over Connections, so Back goes to Settings. Reminders keeps what it had.
    @Test func managePeopleShowsConnectionsOnSettings() {
        var navigation = ShellNavigation(selection: .reminders)
        navigation.remindersPath.append(OpenedSentReminder(id: UUID()))
        navigation.settingsPath = [.connections, .connection(UUID())]

        navigation.openConnections()

        #expect(navigation.selection == .settings)
        #expect(navigation.settingsPath == [.connections])
        #expect(navigation.remindersPath.count == 1)
    }
}
