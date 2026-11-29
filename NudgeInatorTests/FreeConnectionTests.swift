import Foundation
import NudgeEngine
import Testing
@testable import NudgeInator

/// Which Connection is the Free connection (#477, GLOSSARY.md): who sent the Invite and when, and
/// when this person first sent each Connection a reminder.
@MainActor
struct FreeConnectionTests {
    let maya = UUID()
    let sam = UUID()
    let jordan = UUID()
    let day = NewYork.local(2026, 10, 15, 8)

    @Test func withNoInviteAndNothingSentNoneIsHeld() {
        let data = SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .connected, connectedAt: day),
        ])
        #expect(data.freeConnectionID == nil)
    }

    @Test func aWaitingInviteHoldsIt() {
        let data = SharingData(connections: [
            SharingConnection(id: sam, name: "Sam Okafor", state: .connected, connectedAt: day),
            SharingConnection(id: maya, name: "Maya Torres", state: .invited, address: "maya@icloud.com", invitedAt: day),
        ])
        #expect(data.freeConnectionID == maya)
    }

    @Test func anInviteTheySentThatWasAcceptedHoldsIt() {
        let data = SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .connected, address: "maya@icloud.com", invitedAt: day, connectedAt: day.addingTimeInterval(60)),
        ])
        #expect(data.freeConnectionID == maya)
    }

    @Test func theEarliestOfSeveralInvitesHoldsIt() {
        let data = SharingData(connections: [
            SharingConnection(id: sam, name: "Sam Okafor", state: .connected, address: "sam@icloud.com", invitedAt: day.addingTimeInterval(60)),
            SharingConnection(id: maya, name: "Maya Torres", state: .connected, address: "maya@icloud.com", invitedAt: day),
        ])
        #expect(data.freeConnectionID == maya)
    }

    @Test func anInviteTheOtherPersonEndedDoesntHoldIt() {
        let data = SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .ended, address: "maya@icloud.com", invitedAt: day),
        ])
        #expect(data.freeConnectionID == nil)
    }

    @Test func withNoInviteTheFirstConnectionSentToHoldsIt() {
        let data = SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .connected, connectedAt: day, firstSentAt: day.addingTimeInterval(120)),
            SharingConnection(id: sam, name: "Sam Okafor", state: .connected, connectedAt: day, firstSentAt: day.addingTimeInterval(60)),
        ])
        #expect(data.freeConnectionID == sam)
    }

    @Test func anInviteHoldsItOverTheFirstSend() {
        let data = SharingData(connections: [
            SharingConnection(id: sam, name: "Sam Okafor", state: .connected, connectedAt: day, firstSentAt: day),
            SharingConnection(id: maya, name: "Maya Torres", state: .invited, address: "maya@icloud.com", invitedAt: day.addingTimeInterval(600)),
        ])
        #expect(data.freeConnectionID == maya)
    }

    @Test func aConnectionSentToThatTheOtherPersonEndedDoesntHoldIt() {
        let data = SharingData(connections: [
            SharingConnection(id: sam, name: "Sam Okafor", state: .ended, connectedAt: day, firstSentAt: day),
        ])
        #expect(data.freeConnectionID == nil)
    }
}

/// The Free connection's rules through the app model, for a person without Pro and one with it,
/// over #475's faked purchase seam (#477, spec #474's decisions).
@MainActor
struct FreeConnectionGateTests {
    typealias Phone = SharingAdapterTests.Phone

    let maya = UUID()
    let sam = UUID()
    let jordan = InvitedPerson(name: "Jordan Lee", address: "jordan.lee@icloud.com")
    let riley = InvitedPerson(name: "Riley Park", address: "riley.park@icloud.com")

    /// Connected with Maya and Sam, both through Invites they sent, so neither holds the Free
    /// connection.
    func phone(pro: Bool, seed: SharingData? = nil) async throws -> Phone {
        let day = NewYork.local(2026, 10, 14, 8)
        let phone = try Phone(seed: seed ?? SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .connected, connectedAt: day),
            SharingConnection(id: sam, name: "Sam Okafor", state: .connected, connectedAt: day),
        ]), ownsPro: pro)
        await phone.launch()
        phone.sharing.allowICloud()
        await phone.sharing.waitUntilApplied()
        return phone
    }

    func reminder(_ title: String = "Call the vet") -> Reminder {
        Reminder(title: title, dueTime: NewYork.local(2026, 10, 15, 9), strength: .firm)
    }

    // MARK: Sending

    @Test func aFreePersonsFirstSendPicksTheFreeConnectionAndAnotherNeedsPro() async throws {
        let phone = try await phone(pro: false)
        try phone.model.send(reminder(), to: [maya])
        #expect(phone.sharing.data.freeConnectionID == maya)

        #expect(throws: SharingModel.NeedsPro.self) { try phone.model.send(reminder("Feed the cat"), to: [sam]) }
        #expect(phone.sharing.data.sentReminders.count == 1)
        #expect(phone.adapter.submitted.map(\.connectionID) == [maya])
        // The Free connection still sends.
        try phone.model.send(reminder("Feed the cat"), to: [maya])
        #expect(phone.sharing.data.sentReminders.count == 2)
    }

    @Test func aFreePersonCantSendTheirFirstReminderToTwo() async throws {
        let phone = try await phone(pro: false)
        #expect(throws: SharingModel.NeedsPro.self) { try phone.model.send(reminder(), to: [maya, sam]) }
        #expect(phone.sharing.data.sentReminders.isEmpty)
        #expect(phone.sharing.data.freeConnectionID == nil)
    }

    @Test func deletingEverythingSentToTheFreeConnectionKeepsIt() async throws {
        let phone = try await phone(pro: false)
        let sent = reminder()
        try phone.model.send(sent, to: [maya])
        #expect(phone.model.deleteSentLoggingFailure(sent.id))

        #expect(phone.sharing.data.sentReminders.isEmpty)
        #expect(phone.sharing.data.freeConnectionID == maya)
        #expect(throws: SharingModel.NeedsPro.self) { try phone.model.send(reminder("Feed the cat"), to: [sam]) }
    }

    @Test func aProPersonSendsToEveryConnection() async throws {
        let phone = try await phone(pro: true)
        try phone.model.send(reminder(), to: [maya])
        try phone.model.send(reminder("Feed the cat"), to: [sam])
        try phone.model.send(reminder("Water the plants"), to: [maya, sam])
        #expect(phone.sharing.data.sentReminders.count == 3)
    }

    // MARK: Inviting

    @Test func aFreePersonCanInviteOnceAndASecondInviteNeedsPro() async throws {
        let phone = try await phone(pro: false)
        phone.adapter.inviteAnswer = .sent
        guard case .invited(let invite) = try await phone.sharing.invite(to: jordan, via: .copyLink) else {
            Issue.record("The first Invite wasn't sent")
            return
        }
        #expect(phone.sharing.data.freeConnectionID == invite.id)
        #expect(!phone.sharing.mayInvite())

        await #expect(throws: SharingModel.NeedsPro.self) { try await phone.sharing.invite(to: riley, via: .copyLink) }
        #expect(phone.adapter.invited.map(\.person) == [jordan])
        #expect(phone.sharing.data.connections.filter { $0.state == .invited }.map(\.id) == [invite.id])
        // Invite Again replaces the waiting Invite, so it is still the one Free connection.
        #expect(phone.sharing.mayInvite(replacing: invite.id))
        _ = try await phone.sharing.invite(to: jordan, via: .messages, replacing: invite.id)
        #expect(phone.adapter.invited.count == 2)
    }

    @Test(arguments: [false, true])
    func cancellingTheWaitingInviteLetsThemInviteAgain(pro: Bool) async throws {
        let phone = try await phone(pro: pro)
        phone.adapter.inviteAnswer = .sent
        guard case .invited(let invite) = try await phone.sharing.invite(to: jordan, via: .copyLink) else {
            Issue.record("The first Invite wasn't sent")
            return
        }
        try phone.sharing.cancelInvite(invite.id)

        #expect(phone.sharing.data.freeConnectionID == nil)
        #expect(phone.sharing.mayInvite())
        guard case .invited(let second) = try await phone.sharing.invite(to: riley, via: .copyLink) else {
            Issue.record("The second Invite wasn't sent")
            return
        }
        #expect(phone.sharing.data.freeConnectionID == second.id)
    }

    @Test func aFreePersonWhoHasSentCantInvite() async throws {
        let phone = try await phone(pro: false)
        try phone.model.send(reminder(), to: [maya])
        #expect(!phone.sharing.mayInvite())
        await #expect(throws: SharingModel.NeedsPro.self) { try await phone.sharing.invite(to: jordan, via: .copyLink) }
        #expect(phone.adapter.invited.isEmpty)
    }

    @Test func aProPersonInvitesEveryone() async throws {
        let phone = try await phone(pro: true)
        phone.adapter.inviteAnswer = .sent
        _ = try await phone.sharing.invite(to: jordan, via: .copyLink)
        #expect(phone.sharing.mayInvite())
        _ = try await phone.sharing.invite(to: riley, via: .copyLink)
        #expect(phone.adapter.invited.map(\.person) == [jordan, riley])
    }

    // MARK: Accepting and receiving

    @Test(arguments: [false, true])
    func acceptingInvitesNeverUsesTheFreeConnection(pro: Bool) async throws {
        let network = FakeSharingNetwork()
        let alex = try await phone(pro: pro, seed: SharingData())
        network.add(alex.adapter)
        for name in ["Maya Torres", "Sam Okafor"] {
            let sender = try Phone()
            network.add(sender.adapter)
            await sender.launch()
            sender.adapter.inviteAnswer = .sent
            guard case .invited(let invite) = try await sender.sharing.invite(to: jordan, via: .copyLink) else {
                Issue.record("\(name)'s Invite wasn't sent")
                return
            }
            network.share(invite.id, from: sender.adapter, senderName: name, with: [alex.adapter])
            network.tapInvite(invite.id, on: alex.adapter)
            await network.settle()
        }

        #expect(alex.sharing.connected.map(\.name) == ["Maya Torres", "Sam Okafor"])
        #expect(alex.sharing.data.freeConnectionID == nil)
        #expect(alex.sharing.mayInvite())
    }

    @Test(arguments: [false, true])
    func theyReceiveFromEveryConnection(pro: Bool) async throws {
        let network = FakeSharingNetwork()
        let alex = try await phone(pro: pro)
        let mayasPhone = try Phone(seed: SharingData(connections: [SharingConnection(id: maya, name: "Alex Morgan", state: .connected)]))
        let samsPhone = try Phone(seed: SharingData(connections: [SharingConnection(id: sam, name: "Alex Morgan", state: .connected)]))
        network.join(mayasPhone.adapter, alex.adapter, through: maya)
        network.join(samsPhone.adapter, alex.adapter, through: sam)
        await mayasPhone.launch()
        await samsPhone.launch()
        try alex.model.send(reminder(), to: [maya])

        try mayasPhone.model.send(reminder("From Maya"), to: [maya])
        try samsPhone.model.send(reminder("From Sam"), to: [sam])
        for phone in [mayasPhone, samsPhone, alex] { await phone.model.waitUntilApplied() }
        await network.settle()
        await alex.model.waitUntilApplied()

        #expect(Set(alex.model.engine.reminders.map(\.title)) == ["From Maya", "From Sam"])
    }

    // MARK: A reminder already sent

    /// Sent to Maya and Sam while Pro, Maya first; then Pro is gone.
    func phoneThatLostPro() async throws -> (Phone, Reminder) {
        let phone = try await phone(pro: true)
        let sent = reminder()
        try phone.model.send(sent, to: [maya])
        phone.clock.now += 60
        try phone.model.send(reminder("Feed the cat"), to: [sam])
        phone.purchasing.transactionChanged(owns: false)
        await phone.model.waitUntilApplied()
        await phone.model.pro.check()
        let toSam = try #require(phone.sharing.data.sentReminders.first { $0.reminder.title == "Feed the cat" })
        return (phone, toSam.reminder)
    }

    @Test func changingAReminderSentToAReceiveOnlyConnectionNeedsPro() async throws {
        let (phone, toSam) = try await phoneThatLostPro()
        #expect(phone.sharing.data.freeConnectionID == maya)
        var edited = toSam
        edited.title = "Feed the cat twice"

        #expect(throws: SharingModel.NeedsPro.self) { try phone.model.reviseSent(edited) }
        #expect(phone.sharing.data.sentReminders.first { $0.reminder.id == toSam.id }?.revision == 0)
    }

    @Test func cancellingAReminderSentToAReceiveOnlyConnectionAlwaysWorks() async throws {
        let (phone, toSam) = try await phoneThatLostPro()
        #expect(phone.model.deleteSentLoggingFailure(toSam.id))
        #expect(!phone.sharing.data.sentReminders.contains { $0.reminder.id == toSam.id })
    }

    @Test func disconnectingAReceiveOnlyConnectionAlwaysWorks() async throws {
        let (phone, _) = try await phoneThatLostPro()
        try phone.sharing.disconnect(sam, received: [])
        #expect(phone.sharing.connection(sam) == nil)
    }

    @Test func aProPersonCancelsAnyReminderAndDisconnectsAnyone() async throws {
        let phone = try await phone(pro: true)
        try phone.model.send(reminder(), to: [maya])
        let toSam = reminder("Feed the cat")
        try phone.model.send(toSam, to: [sam])

        #expect(phone.model.deleteSentLoggingFailure(toSam.id))
        try phone.sharing.disconnect(sam, received: [])
        try phone.sharing.disconnect(maya, received: [])
        #expect(phone.sharing.connected.isEmpty)
    }

    @Test func aProPersonChangesAnyReminderTheySent() async throws {
        let phone = try await phone(pro: true)
        let sent = reminder()
        try phone.model.send(sent, to: [maya])
        try phone.model.send(reminder("Feed the cat"), to: [sam])
        let toSam = try #require(phone.sharing.data.sentReminders.first { $0.reminder.title == "Feed the cat" })
        var edited = toSam.reminder
        edited.title = "Feed the cat twice"
        try phone.model.reviseSent(edited)
        #expect(phone.sharing.data.sentReminders.first { $0.reminder.id == edited.id }?.revision == 1)
    }

    // MARK: Ending it

    @Test func endingTheFreeConnectionFreesItAndPicksNothing() async throws {
        let phone = try await phone(pro: false)
        try phone.model.send(reminder(), to: [maya])
        try phone.sharing.disconnect(maya, received: [])

        #expect(phone.sharing.data.freeConnectionID == nil)
        #expect(phone.sharing.mayInvite())
        // The next first send picks it again.
        try phone.model.send(reminder("Feed the cat"), to: [sam])
        #expect(phone.sharing.data.freeConnectionID == sam)
    }

    @Test func aProPersonEndingAConnectionKeepsSendingToTheRest() async throws {
        let phone = try await phone(pro: true)
        try phone.model.send(reminder(), to: [maya, sam])
        try phone.sharing.disconnect(maya, received: [])

        try phone.model.send(reminder("Feed the cat"), to: [sam])
        #expect(phone.sharing.data.sentReminders.count == 2)
        #expect(phone.sharing.mayInvite())
    }

    @Test func theOtherPersonEndingTheFreeConnectionFreesIt() async throws {
        let phone = try await phone(pro: false)
        try phone.model.send(reminder(), to: [maya])
        try await phone.sharing.received(.disconnect(maya))

        #expect(phone.sharing.data.freeConnectionID == nil)
        try phone.model.send(reminder("Feed the cat"), to: [sam])
        #expect(phone.sharing.data.freeConnectionID == sam)
    }

    /// The sharing model reads Pro from the app model whenever the switch makes one, so a Pro
    /// person who turns Sharing on after launch, or off and on again, still sends to everyone.
    @Test func aProPersonWhoTurnsSharingOnAfterLaunchSendsToEveryone() async throws {
        let phone = try TurnOffSharingTests.Phone(seed: SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .connected),
            SharingConnection(id: sam, name: "Sam Okafor", state: .connected),
        ]), sharingOn: false)
        await phone.launch()
        await phone.model.pro.check()
        phone.model.setSharing(on: true)
        await phone.model.waitUntilApplied()

        #expect(phone.sharing.isPro)
        try phone.model.send(reminder(), to: [maya, sam])
        phone.model.setSharing(on: false)
        phone.model.setSharing(on: true)
        await phone.model.waitUntilApplied()
        #expect(phone.sharing.isPro)
    }
}

/// Send To in the New Reminder form, and the sender's Edit, for a person without Pro and one with
/// it (#477): which Connections have the Pro badge, what the footer says, and when Add or Save asks
/// for the Pro screen.
@MainActor
struct FreeConnectionFormTests {
    typealias Phone = SharingAdapterTests.Phone

    let maya = UUID()
    let sam = UUID()

    func phone(pro: Bool) async throws -> Phone {
        let phone = try Phone(seed: SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .connected),
            SharingConnection(id: sam, name: "Sam Okafor", state: .connected),
        ]), ownsPro: pro)
        await phone.launch()
        return phone
    }

    func newForm(on phone: Phone) -> ReminderForm {
        let form = ReminderForm(engine: { phone.model.engine }, now: { phone.clock.now }, defaultPace: .shipped, defaultAlarmSound: .default, sharing: phone.model.sharing)
        form.title = "Call the vet"
        form.dueTime = NewYork.local(2026, 10, 15, 9)
        return form
    }

    @Test func withNoFreeConnectionNoOneHasTheBadgeUntilOneIsChosen() async throws {
        let phone = try await phone(pro: false)
        let form = newForm(on: phone)
        #expect(!form.needsPro(toSendTo: maya))
        #expect(!form.needsPro(toSendTo: sam))
        #expect(form.sendToFooter == .oneConnection)

        form.toggleRecipient(maya)
        #expect(!form.needsPro(toSendTo: maya))
        #expect(form.needsPro(toSendTo: sam))
        #expect(form.sendToFooter == .freeConnection(name: "Maya Torres"))

        // Choosing no one frees it again.
        form.toggleRecipient(maya)
        #expect(!form.needsPro(toSendTo: sam))
    }

    @Test func onceHeldEveryOtherConnectionHasTheBadgeAndCantBeChosen() async throws {
        let phone = try await phone(pro: false)
        try phone.model.send(Reminder(title: "Feed the cat", dueTime: NewYork.local(2026, 10, 15, 9), strength: .firm), to: [maya])
        let form = newForm(on: phone)

        #expect(form.needsPro(toSendTo: sam))
        #expect(!form.needsPro(toSendTo: maya))
        #expect(form.sendToFooter == .freeConnection(name: "Maya Torres"))
        form.toggleRecipient(sam)
        #expect(form.recipients.isEmpty)
    }

    @Test func aProPersonSeesNoBadgeAndNoFooterName() async throws {
        let phone = try await phone(pro: true)
        try phone.model.send(Reminder(title: "Feed the cat", dueTime: NewYork.local(2026, 10, 15, 9), strength: .firm), to: [maya])
        let form = newForm(on: phone)
        form.toggleRecipient(maya)
        form.toggleRecipient(sam)

        #expect(!form.needsPro(toSendTo: sam))
        #expect(form.sendToFooter == .anyNumber)
        #expect(form.recipients == [maya, sam])
        #expect(form.save(to: phone.model))
    }

    /// A waiting Invite holds the Free connection, and the one person connected has the badge.
    @Test func withTheFreeConnectionInvitedTheFooterSaysOneConnection() async throws {
        let phone = try Phone(seed: SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .connected),
            SharingConnection(id: sam, name: "Sam Okafor", state: .invited, address: "sam@icloud.com", invitedAt: NewYork.local(2026, 10, 14, 8)),
        ]), ownsPro: false)
        await phone.launch()
        let form = newForm(on: phone)

        #expect(form.needsPro(toSendTo: maya))
        #expect(form.sendToFooter == .oneConnection)
    }

    /// One person connected and nothing held: they can be chosen, so nothing is said about Pro.
    @Test func withOneConnectionAndNoneHeldTheFooterIsTheUsualOne() async throws {
        let phone = try Phone(seed: SharingData(connections: [
            SharingConnection(id: maya, name: "Maya Torres", state: .connected),
        ]), ownsPro: false)
        await phone.launch()
        let form = newForm(on: phone)

        #expect(form.sendToFooter == .anyNumber)
        form.toggleRecipient(maya)
        #expect(form.sendToFooter == .anyNumber)
    }

    @Test func anAddThatNeedsProAsksForTheProScreenAndSendsNothing() async throws {
        let phone = try await phone(pro: false)
        let form = newForm(on: phone)
        form.toggleRecipient(maya)
        // Maya's chosen, then Sam holds the Free connection from elsewhere while the form is open.
        try phone.model.send(Reminder(title: "Feed the cat", dueTime: NewYork.local(2026, 10, 15, 9), strength: .firm), to: [sam])

        #expect(!form.save(to: phone.model))
        #expect(form.needsProToSend)
        #expect(!form.isShowingCouldntSend)
        #expect(phone.sharing.data.sentReminders.count == 1)
    }

    @Test func savingAChangeToAReminderSentToAReceiveOnlyConnectionAsksForTheProScreen() async throws {
        let phone = try await phone(pro: true)
        try phone.model.send(Reminder(title: "Feed the cat", dueTime: NewYork.local(2026, 10, 15, 9), strength: .firm), to: [maya])
        phone.clock.now += 60
        try phone.model.send(Reminder(title: "Water the plants", dueTime: NewYork.local(2026, 10, 15, 9), strength: .firm), to: [sam])
        phone.purchasing.transactionChanged(owns: false)
        await phone.model.pro.check()
        let toSam = try #require(phone.sharing.data.sentReminders.first { $0.reminder.title == "Water the plants" })
        let form = try #require(ReminderForm(editingSent: toSam.reminder.id, in: phone.model))
        form.title = "Water the plants twice"

        #expect(!form.save(to: phone.model))
        #expect(form.needsProToSend)
        #expect(!form.isShowingCouldntSend)
    }
}
