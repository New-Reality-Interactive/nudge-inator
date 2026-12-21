import Foundation
import NudgeEngine
import Testing
@testable import NudgeInator

/// Sending needs Pro (#540, GLOSSARY.md): through the app model, for a person without Pro, one with
/// it, and one who lost it, over #475's faked purchase seam. Anyone can receive.
@MainActor
struct SendingNeedsProTests {
    typealias Phone = SharingAdapterTests.Phone

    let maya = UUID()
    let sam = UUID()
    let jordan = InvitedPerson(name: "Jordan Lee", address: "jordan.lee@example.com")
    let riley = InvitedPerson(name: "Riley Park", address: "riley.park@example.com")

    /// Connected with Maya and Sam.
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

    @Test func withoutProEvenOneSendNeedsProAndSendsNothing() async throws {
        let phone = try await phone(pro: false)

        #expect(throws: SharingModel.NeedsPro.self) { try phone.model.send(reminder(), to: [maya]) }
        #expect(phone.sharing.data.sentReminders.isEmpty)
        #expect(phone.adapter.submitted.isEmpty)
    }

    @Test func aProPersonSendsToEveryConnection() async throws {
        let phone = try await phone(pro: true)
        try phone.model.send(reminder(), to: [maya])
        try phone.model.send(reminder("Feed the cat"), to: [sam])
        try phone.model.send(reminder("Water the plants"), to: [maya, sam])
        #expect(phone.sharing.data.sentReminders.count == 3)
    }

    @Test func aProPersonChangesAnyReminderTheySent() async throws {
        let phone = try await phone(pro: true)
        let sent = reminder()
        try phone.model.send(sent, to: [maya, sam])
        var edited = try #require(phone.sharing.data.sentReminders.first).reminder
        edited.title = "Call the vet today"
        try phone.model.reviseSent(edited)
        #expect(phone.sharing.data.sentReminders.first?.revision == 1)
    }

    // MARK: Inviting

    @Test func withoutProAnInviteNeedsProAndNoneIsMade() async throws {
        let phone = try await phone(pro: false, seed: SharingData())
        phone.adapter.inviteAnswer = .sent

        await #expect(throws: SharingModel.NeedsPro.self) { try await phone.sharing.invite(to: jordan, via: .copyLink) }
        #expect(phone.adapter.invited.isEmpty)
        #expect(phone.sharing.data.connections.isEmpty)
    }

    @Test func aProPersonInvitesEveryone() async throws {
        let phone = try await phone(pro: true)
        phone.adapter.inviteAnswer = .sent
        _ = try await phone.sharing.invite(to: jordan, via: .copyLink)
        _ = try await phone.sharing.invite(to: riley, via: .copyLink)
        #expect(phone.adapter.invited.map(\.person) == [jordan, riley])
    }

    // MARK: Accepting and receiving

    /// Maya and Sam, who have Pro, each invite Jordan, who accepts on `jordansPhone`.
    func accept(on jordansPhone: Phone, in network: FakeSharingNetwork) async throws {
        for name in ["Maya Torres", "Sam Okafor"] {
            let sender = try Phone()
            network.add(sender.adapter)
            await sender.launch()
            sender.adapter.inviteAnswer = .sent
            guard case .invited(let invite) = try await sender.sharing.invite(to: jordan, via: .copyLink) else {
                Issue.record("\(name)'s Invite wasn't sent")
                return
            }
            network.share(invite.id, from: sender.adapter, senderName: name, with: [jordansPhone.adapter])
            network.tapInvite(invite.id, on: jordansPhone.adapter)
            await network.settle()
        }
    }

    @Test(arguments: [false, true])
    func anyoneCanAcceptInvites(pro: Bool) async throws {
        let network = FakeSharingNetwork()
        let jordansPhone = try await phone(pro: pro, seed: SharingData())
        network.add(jordansPhone.adapter)
        try await accept(on: jordansPhone, in: network)

        #expect(jordansPhone.sharing.connected.map(\.name) == ["Maya Torres", "Sam Okafor"])
    }

    @Test(arguments: [false, true])
    func anyoneReceivesFromEveryConnection(pro: Bool) async throws {
        let network = FakeSharingNetwork()
        let alex = try await phone(pro: pro)
        let mayasPhone = try Phone(seed: SharingData(connections: [SharingConnection(id: maya, name: "Alex Morgan", state: .connected)]))
        let samsPhone = try Phone(seed: SharingData(connections: [SharingConnection(id: sam, name: "Alex Morgan", state: .connected)]))
        network.join(mayasPhone.adapter, alex.adapter, through: maya)
        network.join(samsPhone.adapter, alex.adapter, through: sam)
        await mayasPhone.launch()
        await samsPhone.launch()

        try mayasPhone.model.send(reminder("From Maya"), to: [maya])
        try samsPhone.model.send(reminder("From Sam"), to: [sam])
        for phone in [mayasPhone, samsPhone, alex] { await phone.model.waitUntilApplied() }
        await network.settle()
        await alex.model.waitUntilApplied()

        #expect(Set(alex.model.engine.reminders.map(\.title)) == ["From Maya", "From Sam"])
    }

    // MARK: Losing Pro

    /// Sent "Call the vet" to Maya and "Feed the cat" to Sam while Pro; then Pro is gone, as
    /// after a refund or leaving the family.
    func phoneThatLostPro() async throws -> (Phone, toMaya: Reminder, toSam: Reminder) {
        let phone = try await phone(pro: true)
        let toMaya = reminder()
        try phone.model.send(toMaya, to: [maya])
        phone.clock.now += 60
        let toSam = reminder("Feed the cat")
        try phone.model.send(toSam, to: [sam])
        phone.purchasing.transactionChanged(owns: false)
        await phone.model.waitUntilApplied()
        await phone.model.pro.check()
        return (phone, toMaya, toSam)
    }

    /// The first Connection sent to is no different from the rest.
    @Test func afterLosingProChangingAnyReminderSentNeedsPro() async throws {
        let (phone, toMaya, _) = try await phoneThatLostPro()
        var edited = try #require(phone.sharing.data.sentReminders.first { $0.reminder.id == toMaya.id }).reminder
        edited.title = "Call the vet today"

        #expect(throws: SharingModel.NeedsPro.self) { try phone.model.reviseSent(edited) }
        #expect(phone.sharing.data.sentReminders.first { $0.reminder.id == toMaya.id }?.revision == 0)
    }

    @Test func afterLosingProSendingAndInvitingNeedPro() async throws {
        let (phone, _, _) = try await phoneThatLostPro()
        phone.adapter.inviteAnswer = .sent

        #expect(throws: SharingModel.NeedsPro.self) { try phone.model.send(reminder("Water the plants"), to: [maya]) }
        await #expect(throws: SharingModel.NeedsPro.self) { try await phone.sharing.invite(to: jordan, via: .copyLink) }
        #expect(phone.sharing.data.sentReminders.count == 2)
        #expect(phone.adapter.invited.isEmpty)
    }

    /// What was sent stays sent: losing Pro takes nothing back from the recipients.
    @Test func afterLosingProWhatWasSentStays() async throws {
        let (phone, toMaya, toSam) = try await phoneThatLostPro()
        let submitted = phone.adapter.submitted.count

        #expect(phone.sharing.data.sentReminders.map(\.reminder.id) == [toMaya.id, toSam.id])
        #expect(phone.adapter.submitted.count == submitted)
    }

    @Test func afterLosingProCancellingASentReminderAndDisconnectWork() async throws {
        let (phone, toMaya, _) = try await phoneThatLostPro()
        #expect(phone.model.deleteSentLoggingFailure(toMaya.id))
        #expect(!phone.sharing.data.sentReminders.contains { $0.reminder.id == toMaya.id })
        try phone.sharing.disconnect(sam, received: [])
        #expect(phone.sharing.connection(sam) == nil)
    }

    @Test func afterLosingProCancellingAWaitingInviteWorks() async throws {
        let phone = try await phone(pro: true, seed: SharingData())
        phone.adapter.inviteAnswer = .sent
        guard case .invited(let invite) = try await phone.sharing.invite(to: jordan, via: .copyLink) else {
            Issue.record("The Invite wasn't sent")
            return
        }
        phone.purchasing.transactionChanged(owns: false)
        await phone.model.pro.check()

        try phone.sharing.cancelInvite(invite.id)
        #expect(phone.sharing.data.connections.allSatisfy { $0.state != .invited })
    }

    /// Sent while Pro and still waiting when Pro is gone: Riley accepts, and both are connected.
    @Test func anInviteSentWithProCanStillBeAcceptedAfterLosingIt() async throws {
        let network = FakeSharingNetwork()
        let phone = try await phone(pro: true, seed: SharingData())
        network.add(phone.adapter)
        phone.adapter.inviteAnswer = .sent
        guard case .invited(let invite) = try await phone.sharing.invite(to: riley, via: .copyLink) else {
            Issue.record("The Invite wasn't sent")
            return
        }
        phone.purchasing.transactionChanged(owns: false)
        await phone.model.pro.check()
        #expect(!phone.sharing.isPro)

        let rileysPhone = try Phone(ownsPro: false)
        network.add(rileysPhone.adapter)
        await rileysPhone.launch()
        network.share(invite.id, from: phone.adapter, senderName: "Alex Morgan", with: [rileysPhone.adapter])
        network.tapInvite(invite.id, on: rileysPhone.adapter)
        await network.settle()
        await phone.model.waitUntilApplied()

        #expect(rileysPhone.sharing.connected.map(\.name) == ["Alex Morgan"])
        #expect(phone.sharing.connected.map(\.id) == [invite.id])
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
/// it (#540): every Connection has the Pro badge without Pro, under one footer line, and Add or Save
/// asks for the Pro screen.
@MainActor
struct SendingNeedsProFormTests {
    typealias Phone = SharingAdapterTests.Phone

    let maya = UUID()
    let sam = UUID()

    func phone(pro: Bool, connections: [SharingConnection]? = nil) async throws -> Phone {
        let phone = try Phone(seed: SharingData(connections: connections ?? [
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

    func reminder(_ title: String) -> Reminder {
        Reminder(title: title, dueTime: NewYork.local(2026, 10, 15, 9), strength: .firm)
    }

    /// Even one Connection: there is no free one any more.
    @Test func withoutProEveryConnectionHasTheBadgeAndNoneCanBeChosen() async throws {
        let phone = try await phone(pro: false, connections: [SharingConnection(id: maya, name: "Maya Torres", state: .connected)])
        let form = newForm(on: phone)

        #expect(form.sendingNeedsPro)
        #expect(form.sendToFooter == .needsPro)
        form.toggleRecipient(maya)
        #expect(form.recipients.isEmpty)
    }

    @Test func withProNoOneHasTheBadgeAndAddSendsToEveryoneChosen() async throws {
        let phone = try await phone(pro: true)
        let form = newForm(on: phone)
        form.toggleRecipient(maya)
        form.toggleRecipient(sam)

        #expect(!form.sendingNeedsPro)
        #expect(form.sendToFooter == .anyNumber)
        #expect(form.save(to: phone.model))
        #expect(phone.sharing.data.sentCopies.map(\.connectionID) == [maya, sam])
    }

    /// Chosen with Pro, which is gone by Add (a refund while the form was open).
    @Test func anAddAfterLosingProAsksForTheProScreenAndSendsNothing() async throws {
        let phone = try await phone(pro: true)
        let form = newForm(on: phone)
        form.toggleRecipient(maya)
        phone.purchasing.transactionChanged(owns: false)
        await phone.model.pro.check()

        #expect(!form.save(to: phone.model))
        #expect(form.needsProToSend)
        #expect(!form.isShowingCouldntSend)
        #expect(phone.sharing.data.sentReminders.isEmpty)
    }

    /// Invite Someone New, on the form's Send To row and page, opens Invite Someone's sheet.
    func inviteSomeoneNew(from form: ReminderForm) throws -> InviteOrPro {
        InviteOrPro(sharing: try #require(form.sharing))
    }

    @Test func withoutProInviteSomeoneNewOpensTheProScreen() async throws {
        let phone = try await phone(pro: false, connections: [])
        let sheet = try inviteSomeoneNew(from: newForm(on: phone))

        #expect(sheet.page(pro: phone.model.pro) == .pro)
    }

    @Test func withProInviteSomeoneNewOpensTheInviteSheet() async throws {
        let phone = try await phone(pro: true, connections: [])
        let sheet = try inviteSomeoneNew(from: newForm(on: phone))

        #expect(sheet.page(pro: phone.model.pro) == .invite)
    }

    @Test func buyingProOnInviteSomeoneNewsProScreenTurnsItIntoTheInviteSheet() async throws {
        let phone = try await phone(pro: false, connections: [])
        let sheet = try inviteSomeoneNew(from: newForm(on: phone))
        phone.purchasing.transactionChanged(owns: true)
        await phone.model.pro.check()

        #expect(sheet.page(pro: phone.model.pro) == .invite)
    }

    /// Opened with Pro, which is gone by Send (a refund while the sheet was open).
    @Test func anInviteTurnedDownAfterLosingProTurnsTheSheetIntoTheProScreen() async throws {
        let phone = try await phone(pro: true, connections: [])
        var sheet = try inviteSomeoneNew(from: newForm(on: phone))
        phone.purchasing.transactionChanged(owns: false)
        await phone.model.pro.check()
        #expect(sheet.page(pro: phone.model.pro) == .invite)

        await #expect(throws: SharingModel.NeedsPro.self) { try await phone.sharing.invite(to: InvitedPerson(name: "Jordan Lee", address: "jordan.lee@example.com"), via: .copyLink) }
        sheet.inviteNeededPro()

        #expect(sheet.page(pro: phone.model.pro) == .pro)
        #expect(phone.sharing.data.connections.isEmpty)
    }

    @Test func savingAChangeToASentReminderAfterLosingProAsksForTheProScreen() async throws {
        let phone = try await phone(pro: true)
        let sent = reminder("Water the plants")
        try phone.model.send(sent, to: [maya])
        phone.purchasing.transactionChanged(owns: false)
        await phone.model.pro.check()
        let form = try #require(ReminderForm(editingSent: sent.id, in: phone.model))
        form.title = "Water the plants twice"

        #expect(!form.save(to: phone.model))
        #expect(form.needsProToSend)
        #expect(!form.isShowingCouldntSend)
    }
}
