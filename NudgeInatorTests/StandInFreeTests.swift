#if DEBUG
import Foundation
import NudgeEngine
import Testing
@testable import NudgeInator

/// The stand-in sharing's `free` set (#540): Maya Torres and Sam Okafor connected and one reminder
/// already sent to Maya, for the phone check of a person without Pro.
@MainActor
struct StandInFreeTests {
    let clock = FakeClock(now: NewYork.local(2026, 11, 28, 9))

    @Test func mayaAndSamAreConnectedAndMayaHasAReminderSent() async throws {
        let model = try #require(StandInSharing.modelIfAsked(clock: clock, environment: [StandInSharing.variable: "free"]))
        model.refreshAccountState()
        await model.waitUntilApplied()

        #expect(model.connected.map(\.name) == ["Maya Torres", "Sam Okafor"])
        let maya = try #require(model.connected.first)
        #expect(model.data.sentReminders.map(\.reminder.title) == ["Take the bins out"])
        #expect(model.data.sentCopies.map(\.connectionID) == [maya.id])
    }
}
#endif
