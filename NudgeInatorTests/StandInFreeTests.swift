#if DEBUG
import Foundation
import NudgeEngine
import Testing
@testable import NudgeInator

/// The stand-in sharing's `free` set (#477): Maya Torres holds the Free connection and Sam Okafor
/// is receive-only, as the mockup's Pro badge state, for the phone check of a person without Pro.
@MainActor
struct StandInFreeTests {
    let clock = FakeClock(now: NewYork.local(2026, 11, 28, 9))

    @Test func mayaIsTheFreeConnectionAndSamIsReceiveOnly() async throws {
        let model = try #require(StandInSharing.modelIfAsked(clock: clock, environment: [StandInSharing.variable: "free"]))
        model.refreshAccountState()
        await model.waitUntilApplied()

        #expect(model.connected.map(\.name) == ["Maya Torres", "Sam Okafor"])
        let maya = try #require(model.connected.first)
        #expect(model.data.freeConnectionID == maya.id)
        #expect(model.data.sentReminders.map(\.reminder.title) == ["Take the bins out"])
        #expect(!model.mayInvite())
    }

    /// Every set's Connections sent to carry their first send, as a send keeps it.
    @Test(arguments: ["sent", "names", "free"])
    func eachConnectionSentToHasItsFirstSend(set: String) async throws {
        let model = try #require(StandInSharing.modelIfAsked(clock: clock, environment: [StandInSharing.variable: set]))
        model.refreshAccountState()
        await model.waitUntilApplied()

        let sentTo = Set(model.data.sentCopies.map(\.connectionID))
        #expect(!sentTo.isEmpty)
        #expect(model.data.connections.filter { sentTo.contains($0.id) }.allSatisfy { $0.firstSentAt != nil })
    }
}
#endif
