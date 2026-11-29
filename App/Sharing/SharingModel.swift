import Foundation
import NudgeEngine
import Observation
import os

/// What the app model keeps for sharing (ticket 192): the sharing store's data, the iCloud account
/// state, and the changes going to and coming from the other person, all through the sharing
/// adapter. Beside the reminder store's model, never in its way: a sharing store that won't open
/// leaves personal reminders exactly as they are, and so does an adapter that never reports.
@MainActor
@Observable
final class SharingModel {
    /// Everything the sharing store holds, as the screens read it. Empty until the store is read.
    private(set) var data = SharingData()
    /// The iCloud account as the adapter last reported it, or `nil` before it has.
    private(set) var accountState: SharingAccountState?
    /// Whether the iPhone can reach iCloud, as the adapter last said (ticket 211). Online until it
    /// says otherwise, so nothing says offline before it has.
    private(set) var isOnline = true

    /// What came of the latest invite this person tapped, for the screens to show until
    /// `dismissAcceptance()`, or `nil` when there's nothing to show.
    private(set) var acceptance: InviteAcceptance?

    /// What came of accepting an invite (ticket 195).
    enum InviteAcceptance: Equatable {
        /// The person is connected with whoever invited them.
        case connected(SharingConnection)
        /// The invite no longer includes them: canceled, or someone else accepted it first.
        case unavailable
        /// It couldn't be accepted now; tapping the invite again tries again.
        case failed
    }

    /// The person has seen what came of accepting.
    func dismissAcceptance() {
        acceptance = nil
    }

    /// Whether the connection with this ID is connected: an invite accepted, or one accepted here.
    func isConnected(_ connectionID: UUID) -> Bool {
        connection(connectionID) != nil
    }

    /// The connection with this ID if it is connected, or `nil`: an invite, ended, or never made.
    func connection(_ connectionID: UUID) -> SharingConnection? {
        data.connections.first { $0.id == connectionID && $0.state == .connected }
    }

    /// The connection with this ID in any state: a person invited, or connected, or `nil` if it was
    /// never made or has gone. Invite Again locks the sheet to the person this finds.
    func listedConnection(_ connectionID: UUID) -> SharingConnection? {
        data.connections.first { $0.id == connectionID }
    }

    /// The people a reminder can be sent to (Send To, ticket 198): every connection that is
    /// connected, in the order Connections lists them. Never an invite, nor one the other person ended.
    var connected: [SharingConnection] {
        data.connections.filter { $0.state == .connected }
    }

    /// The invites this person is accepting now, and those of them taken off their share meanwhile.
    @ObservationIgnored private var accepting: Set<UUID> = []
    @ObservationIgnored private var withdrawnWhileAccepting: Set<UUID> = []

    /// What sharing can do, for the messages that say it is paused, or `nil` before the adapter
    /// has reported the account.
    var reach: SharingReach? { accountState?.reach }

    /// Why sharing is paused (ticket 210), or `nil` while it works or before the adapter has
    /// reported the account. While it is, nothing is sent and no one is invited; received reminders
    /// keep nudging, and what waits in the outbox stays there.
    var pause: SharingReach.Pause? { reach?.pause }

    /// What the banner on Connections, Send To and Sent says (tickets 210 and 211), or `nil` while
    /// sharing works and the iPhone is online. Paused wins: without iCloud, being back online
    /// changes nothing, so offline isn't what to tell the person.
    var banner: SharingBanner? {
        if let pause { return .paused(pause) }
        return isOnline ? nil : .offline
    }

    /// Where a received reminder's copy is kept: the app model, which holds the person's reminders
    /// (ticket 198). Held weakly; until it is set, a send that arrives is turned down, and the
    /// adapter offers it again.
    @ObservationIgnored weak var receivedReminders: (any ReceivedReminders)?

    /// Where the notices to the sender are posted (ticket 208): the app model, which holds the
    /// notification adapter. Held weakly; with none set, nothing is posted and the Sent view is
    /// right all the same.
    @ObservationIgnored weak var noticePoster: (any SenderNoticePosting)?

    /// Whether this person has Pro, for the Free connection's rules (#477): the app model's, set
    /// while the model is on show. Held weakly; with none set, the person counts as free, so
    /// nothing beyond the Free connection is sent by mistake.
    @ObservationIgnored weak var pro: ProModel?

    /// Whether this person has Pro (GLOSSARY.md). Read in a view's body, it updates the view when
    /// Pro changes.
    var isPro: Bool { pro?.isPro ?? false }

    /// Tells the sender how each copy this person holds is going (ticket 206).
    let statusReporter = StatusReporter()

    private let adapter: any SharingAdapter
    /// When an invite was sent.
    private let clock: any EngineClock
    /// Opens the store, as the reminder store's opener does. A store that won't open is tried
    /// again by whatever needs it next: the account read on App opened, a change coming or going.
    private let openStore: () throws -> SharingStore
    @ObservationIgnored private var store: SharingStore?
    /// Whether the store has been read, so `data` is what it holds. Until then an empty `data`
    /// says nothing, and the Sharing switch can't turn off (#387): not even while the store won't
    /// open, as it may hold connections the other people would never hear were ended.
    private(set) var hasReadStore = false
    /// Whether `allowICloud()` was called this launch.
    @ObservationIgnored private var iCloudAllowedThisLaunch = false
    /// The latest read of the account. Each waits for the one before, so reads that overlap can't
    /// finish out of order and put an older state back (as the permission reads do).
    @ObservationIgnored private var accountRefresh: Task<Void, Never>?

    init(adapter: any SharingAdapter, clock: any EngineClock, openStore: @escaping () throws -> SharingStore) {
        self.adapter = adapter
        self.clock = clock
        self.openStore = openStore
        adapter.events = self
        statusReporter.host = self
    }

    /// Opens and reads the store if that hasn't worked yet, and returns it. Synchronous, so two
    /// callers can't both open it and calls keep their order: the open is quick, and awaiting it
    /// would let changes overtake each other.
    private func openedStore() throws -> SharingStore {
        if let store { return store }
        do {
            let store = try openStore()
            data = try store.load()
            self.store = store
            hasReadStore = true
            return store
        } catch {
            Self.logger.error("The sharing store couldn't be read: \(error, privacy: .public)")
            throw error
        }
    }

    /// Reads the account from the adapter, after the store is read (and tried again if it wouldn't
    /// open). At launch and on App opened, since the system may have changed it while the app was
    /// suspended, and when the adapter says it changed. It starts the read and returns: asking
    /// iCloud may take a while, and no event waits for it.
    func refreshAccountState() {
        let previous = accountRefresh
        accountRefresh = Task {
            await previous?.value
            guard !isStopped else { return }
            _ = try? openedStore()
            isOnline = adapter.isOnline
            guard mayAskICloud else { return }
            adapter.start()
            let account = await adapter.signedInAccount()
            // Sharing was switched off while iCloud answered (#387).
            guard !isStopped else { return }
            accountState = account.state
            record(account)
            finishWindingDownIfDone()
            sendHeartbeats(if: account.state)
        }
    }

    /// Lets the other people know this app is still there (#435), for each connection that is
    /// connected with this person's Status sharing on. Only while iCloud is available, and never
    /// while winding down or once stopped: nothing new goes then.
    private func sendHeartbeats(if state: SharingAccountState) {
        guard state == .available, !isStopped, !isWindingDown else { return }
        let choices = data.connections.filter { $0.state == .connected && $0.mine.sharesStatus }
            .reduce(into: [UUID: ConnectionChoices]()) { $0[$1.id] = $1.mine }
        guard !choices.isEmpty else { return }
        adapter.heartbeat(for: choices, at: clock.now)
    }

    /// The time the connection with `connectionID` last synced, if it is Quiet (#435): what its
    /// page shows as Last synced. `nil` for any other connection.
    func lastSyncedIfQuiet(of connectionID: UUID) -> Date? {
        data.connections.first { $0.id == connectionID }?.lastSyncedIfQuiet(at: clock.now)
    }

    /// Whether the app may ask iCloud (spec #127, decision 4): only while Settings' Sharing switch
    /// is on (#387), once this launch the person has opened Connections or an invite has reached
    /// them (`allowICloud()`), or the sharing store holds sharing from before, an invite the app
    /// was closed during included (#400), which starting the adapter revokes; and never once
    /// stopped. Until then the adapter isn't started and the account isn't read, so a person who
    /// never shares is never asked about iCloud.
    var mayAskICloud: Bool {
        !isStopped && (iCloudAllowedThisLaunch || data.holdsSharing || adapter.holdsLeftoverInvite)
    }

    /// The person opened Connections, an invite reached them, or Settings' Sharing switch is on
    /// (#387): from now on, the app may ask iCloud. `refreshing` false leaves the account read to a
    /// caller that starts one next, as launch does.
    func allowICloud(refreshing: Bool = true) {
        guard !iCloudAllowedThisLaunch else { return }
        iCloudAllowedThisLaunch = true
        if refreshing { refreshAccountState() }
    }

    /// Sharing was switched off (#387) and nothing is left to send (#388): the account read in
    /// flight is dropped and the adapter stops.
    func stop() {
        isStopped = true
        adapter.stop()
    }

    /// Set by `stop()`. Each queued account read checks it, before asking and once iCloud answers.
    @ObservationIgnored private var isStopped = false

    /// Settings' Sharing switch turned off (#388), with the model already emptied: it keeps
    /// sending until the disconnects and revoked invites have reached iCloud, then stops and calls
    /// `done`. Meanwhile it takes in no invite and shows nowhere. With nothing left to send it stops
    /// at once; otherwise it opens the store and starts the adapter, which sends what it holds,
    /// from before a relaunch too.
    func windDown(then done: @escaping () -> Void) {
        isWindingDown = true
        onWoundDown = done
        finishWindingDownIfDone()
        guard isWindingDown else { return }
        iCloudAllowedThisLaunch = true
        refreshAccountState()
    }

    /// The switch turned on again while winding down: the model is on show again, as empty as
    /// turning off left it.
    func stopWindingDown() {
        isWindingDown = false
        onWoundDown = nil
    }

    /// Whether the switch turned off and this model still has something to send (`windDown`).
    @ObservationIgnored private var isWindingDown = false
    @ObservationIgnored private var onWoundDown: (() -> Void)?

    /// Stops a model winding down once the store has been read and neither its outbox nor the
    /// adapter holds anything still to go.
    private func finishWindingDownIfDone() {
        guard isWindingDown, hasReadStore, data.outbox.isEmpty, !adapter.hasUnsentDisconnects else { return }
        isWindingDown = false
        stop()
        let done = onWoundDown
        onWoundDown = nil
        done?()
    }

    /// Returns once the account read started so far has finished.
    func waitUntilApplied() async {
        await accountRefresh?.value
    }

    /// Hands a change to the adapter and keeps it in the outbox until the adapter says it has gone
    /// through iCloud. The one door every outgoing change goes through. Throws, sending nothing, if
    /// the store can't be opened or can't keep the outbox entry, since a change that isn't kept is a
    /// change the person can't see as Waiting to sync.
    func submit(_ change: SharingChange) throws {
        var kept = try currentData()
        kept.addToOutbox([change.entry])
        try keep(kept)
        adapter.submit(change)
    }

    /// Send To (ticket 198): sends `reminder` to each person whose connection is in `connectionIDs`,
    /// each getting a copy of their own. It is kept as sent, with one sent copy per person, and never
    /// joins this person's own reminders, so it doesn't nudge them (spec #127, Decisions, Q2). Its
    /// tags stay here: a sent reminder has none. Sending to no one sends nothing. Throws, keeping and
    /// sending nothing, if one of them isn't connected any more, sharing is paused (ticket 210),
    /// one of them is receive-only for a person without Pro (#477), or the store can't keep the send.
    func send(_ reminder: Reminder, to connectionIDs: [UUID]) throws {
        var kept = try currentData()
        guard !connectionIDs.isEmpty else { return }
        guard pause == nil else { throw SharingPaused() }
        guard connectionIDs.allSatisfy({ connection($0) != nil }) else { throw NotConnected() }
        guard kept.maySend(to: connectionIDs, isPro: isPro) else { throw NeedsPro() }
        var stripped = reminder
        stripped.tagIDs = []
        stripped.origin = .mine
        stripped.createdAt = clock.now
        // Revision 0 is a send; the record mapping reads anything later as a revision (#193).
        let sent = SentReminder(reminder: stripped, revision: 0)
        kept.sentReminders.append(sent)
        let changes = connectionIDs.map { SharingChange.send(sent, to: $0) }
        for connectionID in connectionIDs {
            kept.sentCopies.append(SentCopy(connectionID: connectionID, reminderID: stripped.id, createdAt: clock.now, receipt: .notDelivered, statusRecord: nil))
        }
        kept.noteSent(to: connectionIDs, at: clock.now)
        kept.addToOutbox(changes.map(\.entry))
        try keep(kept)
        changes.forEach(adapter.submit)
    }

    /// The Free connection a send to `recipients` would use (#477): the one held, or, while none
    /// is, the first of them. `nil` with Pro, which has none.
    func freeConnectionID(choosing recipients: [UUID]) -> UUID? {
        isPro ? nil : data.freeConnectionID(choosing: recipients)
    }

    /// Someone chosen in Send To is no longer connected, so nothing was sent.
    struct NotConnected: Error {}

    /// The person has no Pro, and this would send beyond their Free connection (#477): nothing was
    /// sent, and the Pro screen says what Pro adds.
    struct NeedsPro: Error {}

    /// Sharing is paused without iCloud (ticket 210), so nothing was sent and no one invited.
    struct SharingPaused: Error {}

    /// The sender's Edit (ticket 201): keeps `edited`'s content as the sent reminder with its ID, at
    /// the next revision, and sends that to each person still connected who has a copy. What their
    /// copy does with it, and the change note, are `receive`'s (ticket 204). It keeps no tags, and its
    /// creation date stays the send's. A change to nothing sends nothing. Throws, changing and sending
    /// nothing, if the sent reminder was deleted meanwhile, it went to a Connection that is
    /// receive-only for a person without Pro (#477), or the store can't keep it.
    func reviseSent(_ edited: Reminder) throws {
        var kept = try currentData()
        guard let index = kept.sentReminders.firstIndex(where: { $0.reminder.id == edited.id }) else { throw SentReminderGone() }
        var reminder = edited
        reminder.tagIDs = []
        reminder.origin = .mine
        reminder.createdAt = kept.sentReminders[index].reminder.createdAt
        guard reminder != kept.sentReminders[index].reminder else { return }
        kept.sentReminders[index].reminder = reminder
        kept.sentReminders[index].revision += 1
        let revised = kept.sentReminders[index]
        let recipients = kept.sentCopies.filter { $0.reminderID == edited.id }.map(\.connectionID)
        // A change is a send to each person who has a copy (#477).
        guard kept.maySend(to: recipients.filter { connection($0) != nil }, isPro: isPro) else { throw NeedsPro() }
        try keep(kept, sending: recipients) { .revise(revised, for: $0) }
    }

    /// The sent reminder being changed is no longer kept: deleted while its form was open.
    struct SentReminderGone: Error {}

    /// The sender's Delete (ticket 201): the sent reminder with `reminderID` and every sent copy of
    /// it leave the store, and each person still connected is sent a cancel. What their copy does
    /// with it is `cancelCopy(sentThrough:)`'s. Throws, changing and sending nothing, if the store can't keep it.
    func deleteSent(_ reminderID: Reminder.ID) throws {
        var kept = try currentData()
        guard kept.sentReminders.contains(where: { $0.reminder.id == reminderID }) else { return }
        let recipients = kept.sentCopies.filter { $0.reminderID == reminderID }.map(\.connectionID)
        kept.sentReminders.removeAll { $0.reminder.id == reminderID }
        kept.sentCopies.removeAll { $0.reminderID == reminderID }
        try keep(kept, sending: recipients) { .cancel(reminderID, for: $0) }
    }

    /// Keeps `kept` with `change` for each of `connectionIDs` still connected in the outbox, and
    /// only then hands the changes to the adapter, so nothing goes out that the store doesn't hold.
    private func keep(_ kept: SharingData, sending connectionIDs: [UUID], _ change: (UUID) -> SharingChange) throws {
        var kept = kept
        let changes = connectionIDs.filter { connection($0) != nil }.map(change)
        kept.addToOutbox(changes.map(\.entry))
        try keep(kept)
        changes.forEach(adapter.submit)
    }

    /// What came of Invite Someone.
    enum InviteOutcome: Equatable {
        /// The invite was sent, and the person is listed as Invited.
        case invited(SharingConnection)
        /// The person is already connected, so no second connection was made.
        case alreadyConnected(SharingConnection)
        /// The person canceled the delivery (the compose screen): nothing was sent.
        case canceled
    }

    /// The invite to `person` that is waiting to be accepted, if there is one: inviting them again
    /// replaces it, so the sheet asks first.
    func invitedConnection(for person: InvitedPerson) -> SharingConnection? {
        data.connections.first { $0.state == .invited && $0.isSamePerson(as: person) }
    }

    /// Invites `person`, delivering the invite by `route` through the adapter (ticket 194, #217),
    /// and lists them as Invited. Someone already connected is not connected twice: nothing is
    /// made and the outcome names them. An invite to someone already Invited, or Invite Again from
    /// the invite with `replacedID`, takes the old invite's place and revokes it. Throws, keeping
    /// nothing, if the store can't be opened or sharing is paused (ticket 210), both checked before
    /// any iCloud work, or the person has no Pro and holds a Free connection (#477), or the store
    /// can't keep the invite, or the invite couldn't be made.
    func invite(to person: InvitedPerson, via route: InviteRoute, replacing replacedID: UUID? = nil) async throws -> InviteOutcome {
        _ = try openedStore()
        guard pause == nil else { throw SharingPaused() }
        guard try mayInvite(person, replacing: replacedID, in: currentData()) else { throw NeedsPro() }
        if let already = try currentData().connections.first(where: { $0.state == .connected && $0.isSamePerson(as: person) }) {
            return .alreadyConnected(already)
        }
        let connectionID = UUID()
        guard try await adapter.invite(connectionID, to: person, via: route) else { return .canceled }
        do {
            // Read after the delivery: the data may have changed while its screen was up.
            var kept = try currentData()
            if let already = kept.connections.first(where: { $0.state == .connected && $0.isSamePerson(as: person) }) {
                adapter.revokeInvite(connectionID)
                return .alreadyConnected(already)
            }
            // Both people's choices start as the defaults (spec #127), so neither is sent until changed.
            let connection = SharingConnection(id: connectionID, name: person.name, state: .invited, address: person.address, invitedAt: clock.now)
            let replaced = kept.list(connection, replacingInvitesTo: person, or: replacedID)
            try keep(kept)
            replaced.forEach { adapter.revokeInvite($0.id) }
            return .invited(connection)
        } catch {
            // The invite went out but the app can't list it, so it mustn't stay working.
            adapter.revokeInvite(connectionID)
            throw error
        }
    }

    /// Whether Invite Someone sends an Invite, or Invite Again the one with `replacedID` (#477):
    /// always with Pro. Without it, only while no Free connection is held, or to replace the
    /// waiting Invite that holds it. Otherwise the Pro screen shows instead, and nothing is sent.
    func mayInvite(replacing replacedID: UUID? = nil) -> Bool {
        mayInvite(nil, replacing: replacedID, in: data)
    }

    /// `mayInvite(replacing:)`, where inviting `person` again also replaces their waiting Invite.
    private func mayInvite(_ person: InvitedPerson?, replacing replacedID: UUID?, in data: SharingData) -> Bool {
        guard !isPro, let free = data.freeConnectionID else { return true }
        if free == replacedID { return true }
        guard let person else { return false }
        return data.connections.contains { $0.id == free && $0.state == .invited && $0.isSamePerson(as: person) }
    }

    /// What Settings › Connections lists, now by the model's clock, with days in `calendar`.
    func connectionsList(calendar: Calendar) -> ConnectionsList {
        ConnectionsList(data, now: clock.now, calendar: calendar)
    }

    /// Cancel Invite: revokes the invite to the connection with `connectionID`, so it stops
    /// working even for someone who already has it, and takes them off the list. Leaves a
    /// connection that is no longer an invite alone: ending one is Disconnect's (#197). Throws,
    /// revoking nothing, if the store can't keep it.
    func cancelInvite(_ connectionID: UUID) throws {
        var kept = try currentData()
        guard kept.connections.contains(where: { $0.id == connectionID && $0.state == .invited }) else { return }
        kept.connections.removeAll { $0.id == connectionID }
        try keep(kept)
        adapter.revokeInvite(connectionID)
    }

    /// A connection the other person ended, which waits for this person to choose what happens to
    /// what they received from them (ticket 197): the Connection Ended sheet's. The first, if the
    /// other people ended more than one.
    var endedConnection: SharingConnection? {
        data.connections.first { $0.state == .ended }
    }

    /// Disconnect, and the other person's choice on Connection Ended (ticket 197): ends the
    /// connection with `connectionID`, connected or ended by the other person, with what this
    /// person sent through it and the sync states of `receivedIDs` (`SharingData.removeConnection`).
    /// A connection still connected sends the other person a disconnect; one they ended sends
    /// nothing back. Throws, changing and sending nothing, if the store can't keep it.
    func disconnect(_ connectionID: UUID, received receivedIDs: Set<Reminder.ID>) throws {
        var kept = try currentData()
        guard let ended = kept.removeConnection(connectionID, received: receivedIDs) else { return }
        guard ended.state == .connected else { return try keep(kept) }
        let change = SharingChange.disconnect(connectionID)
        kept.addToOutbox([change.entry], knownAs: ended.name)
        try keep(kept)
        adapter.submit(change)
    }

    /// Whether anyone is connected or an invite is open: what Delete All Data's confirmation warns
    /// about. A connection the other person ended doesn't count.
    var hasLiveConnections: Bool {
        data.connections.contains { $0.state != .ended }
    }

    /// Delete All Data (ticket 214): empties the sharing store, and ends every connection as
    /// Disconnect does, so each other person sees Connection Ended. Open invites are revoked. The
    /// disconnects stay in the outbox until iCloud has them, so they survive the app being
    /// stopped or iCloud being out of reach (#211); everything else goes, `CKSyncEngine`'s saved
    /// state included. The account ID stays, as it is still the account signed in. Throws, sending
    /// nothing, if the store can't be emptied.
    func deleteEverything() throws {
        let kept = try currentData()
        var emptied = SharingData(accountID: kept.accountID)
        let disconnects = kept.connections.filter { $0.state == .connected }.map { SharingChange.disconnect($0.id) }
        // An earlier Disconnect still on its way stays, so it still shows as waiting to go.
        emptied.outbox = kept.outbox.filter { $0.kind == .disconnect }
        // Named as the connections are known now: `emptied` no longer holds them.
        for (connection, change) in zip(kept.connections.filter { $0.state == .connected }, disconnects) {
            emptied.addToOutbox([change.entry], knownAs: connection.name)
        }
        try keep(emptied)
        for connection in kept.connections where connection.state == .invited {
            adapter.revokeInvite(connection.id)
        }
        disconnects.forEach(adapter.submit)
    }

    /// Changes this person's own Status sharing and Delivery mode for the connection with
    /// `connectionID` (ticket 196), and sends them to the other person, whose app shows them as
    /// theirs. Changes nothing for a connection that isn't connected, or choices already set.
    /// Throws, sending nothing, if the store can't keep the choices and the outbox entry together.
    func change(_ choices: ConnectionChoices, for connectionID: UUID) throws {
        var kept = try currentData()
        guard let index = kept.connections.firstIndex(where: { $0.id == connectionID && $0.state == .connected }),
              kept.connections[index].mine != choices
        else { return }
        let wasSharing = kept.connections[index].mine.sharesStatus
        kept.connections[index].mine = choices
        let change = SharingChange.settings(.init(choices), for: connectionID)
        kept.addToOutbox([change.entry])
        try keep(kept)
        adapter.submit(change)
        // Turning Status sharing off deletes what the sender was sent, whether or not this launch
        // sent it; turning it on sends where each copy stands now (ticket 206).
        statusReporter.report(retractingThrough: wasSharing && !choices.sharesStatus ? connectionID : nil)
    }

    /// A received reminder's "Don't share this one" (ticket 200), kept with its sync state, or with a
    /// new one if the store holds none, and the sender's view of it changed to match: held back
    /// while status sharing is on, and the current status sent when it goes off (ticket 206).
    /// Throws, changing nothing, if the store can't keep it.
    func setNotSharingThisOne(_ notSharing: Bool, for reminderID: Reminder.ID) throws {
        var kept = try currentData()
        guard kept.receivedSyncStates.first(where: { $0.reminderID == reminderID })?.notSharingThisOne != notSharing else { return }
        kept.updateReceivedState(of: reminderID) { $0.notSharingThisOne = notSharing }
        try keep(kept)
        statusReporter.report()
    }

    /// Remove (ticket 200): the received reminder with `reminderID` is gone, so its sync state goes
    /// too. Throws if the store can't keep that.
    func forgetReceived(_ reminderID: Reminder.ID) throws {
        var kept = try currentData()
        guard kept.receivedSyncStates.contains(where: { $0.reminderID == reminderID }) else { return }
        kept.receivedSyncStates.removeAll { $0.reminderID == reminderID }
        try keep(kept)
    }

    /// Accept (ticket 203): tells the sender of `copy`, a received reminder that was waiting, that it
    /// has started, so their Sent stops saying "Waiting for them to accept". A copy of the person's
    /// own sends nothing. Throws, sending nothing, if the store can't keep the receipt.
    func accepted(_ copy: Reminder) throws {
        guard case let .received(connectionID, sendersReminderID, _, _, _) = copy.origin else { return }
        try submit(.receipt(.started, for: sendersReminderID, from: connectionID))
    }

    /// What the store holds, opening it first if it isn't open.
    /// A Share Activity entry made now, by the model's clock.
    func activityEntry(_ event: ShareActivityEntry.Event, concerning connectionNames: [String]) -> ShareActivityEntry {
        ShareActivityEntry(at: clock.now, connectionNames: connectionNames, event: event)
    }

    func currentData() throws -> SharingData {
        _ = try openedStore()
        return data
    }

    /// Saves `kept` and only then makes it the model's data, so what the model shows is what the store
    /// holds. The one way anything the model holds is saved.
    func keep(_ kept: SharingData) throws {
        try openedStore().save(kept)
        data = kept
    }
}

extension SharingModel: StatusReportHost {}

private extension SharingData {
    /// Lists a new invite: in the place of the invites it replaces (Invite Again's, `replacedID`,
    /// and any other to the same person), or last. Returns the invites it replaced.
    mutating func list(_ connection: SharingConnection, replacingInvitesTo person: InvitedPerson, or replacedID: UUID?) -> [SharingConnection] {
        let replaced = connections.filter { $0.state == .invited && ($0.id == replacedID || $0.isSamePerson(as: person)) }
        if let index = connections.firstIndex(where: { replaced.contains($0) }) {
            connections[index] = connection
            connections.removeAll { replaced.contains($0) }
        } else {
            connections.append(connection)
        }
        return replaced
    }
}

private extension SharingConnection {
    /// Whether `person` is this connection's person: the same address, however
    /// it's written. Never the name alone, which two people can share (the developer's call at
    /// #194's phone check, over the mockup's `sendInvite`, which matches either).
    func isSamePerson(as person: InvitedPerson) -> Bool {
        guard let address else { return false }
        return Self.comparable(address) == Self.comparable(person.address)
    }

    /// An email address ignoring case and spaces; a phone number as its digits alone, so
    /// "+1 (555) 010-4477" is "+15550104477".
    static func comparable(_ address: String) -> String {
        let trimmed = address.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("@") ? trimmed.lowercased() : trimmed.filter(\.isNumber)
    }
}

extension SharingModel {
    static let logger = Logger(subsystem: "com.newrealityinteractive.nudgeinator", category: "SharingModel")
}

extension SharingModel: SharingAdapterEvents {
    func received(_ change: SharingChange) async throws {
        if case .reminder(let sent) = change.content, change.kind == .send || change.kind == .revise {
            return try receive(sent, through: change.connectionID, isRevision: change.kind == .revise)
        }
        if change.kind == .cancel {
            return try cancelCopy(sentThrough: change)
        }
        var applied = try currentData()
        let notice = SenderNotice(for: change, in: applied)
        let ending = applied.connections.first { $0.id == change.connectionID && $0.state == .connected }
        if applied.apply(incoming: change) {
            if change.kind == .disconnect {
                applied.record(activityEntry(change.content == .lost ? .connectionLost : .otherPersonLeft, concerning: ending.map(\.name).map { [$0] } ?? []))
            }
            try keep(applied)
            // After the status is kept: a store that won't keep it has the change offered again,
            // and that run posts the notice.
            if let notice { noticePoster?.postSenderNotice(notice) }
        } else {
            Self.logger.info("An incoming \(String(describing: change.kind), privacy: .public) change wasn't applied")
        }
    }

    func sent(_ changeID: OutboxChange.ID) async throws {
        var remaining = try currentData()
        remaining.outbox.removeAll { $0.id == changeID }
        try keep(remaining)
        finishWindingDownIfDone()
    }

    func gaveUp(_ changeID: OutboxChange.ID) async throws {
        var remaining = try currentData()
        // A model winding down has been emptied, by Delete All Data or Turn Off Sharing: nothing
        // more is recorded into what they cleared.
        if !isWindingDown, let change = remaining.outbox.first(where: { $0.id == changeID }) {
            // As the connection is known now, or as it was when the change joined the outbox (#397).
            let name = remaining.connections.first { $0.id == change.connectionID }?.name ?? change.connectionName
            remaining.record(activityEntry(.changeGivenUp(change.kind), concerning: name.map { [$0] } ?? []))
        }
        remaining.outbox.removeAll { $0.id == changeID }
        try keep(remaining)
        finishWindingDownIfDone()
    }

    func accountStateChanged() {
        refreshAccountState()
    }

    func connectivityChanged() {
        isOnline = adapter.isOnline
    }

    func invited(_ invite: IncomingInvite) async {
        // Sharing is off (#388): nothing connects through a model on its way out.
        guard !isWindingDown else { return }
        let id = invite.connectionID
        allowICloud()
        do {
            // Opened first, so a store that won't open accepts nothing.
            if try showsConnection(id) { return }
            accepting.insert(id)
            defer { accepting.remove(id) }
            try await adapter.accept(id)
            // Taken off the share while accepting: someone else was first (spec #127, A6).
            if withdrawnWhileAccepting.remove(id) != nil { throw InviteUnavailable() }
            // Read after accepting: the data may have changed while it waited.
            if try showsConnection(id) { return }
            var kept = try currentData()
            // Both people's choices start as the defaults (spec #127), so neither is sent until changed.
            let connection = SharingConnection(id: invite.connectionID, name: invite.senderName, state: .connected, connectedAt: clock.now)
            kept.connections.append(connection)
            try keep(kept)
            acceptance = .connected(connection)
        } catch is InviteUnavailable {
            acceptance = .unavailable
        } catch {
            // Accepting again does no harm, so tapping the invite again tries it all again.
            Self.logger.error("An invite couldn't be accepted: \(error, privacy: .public)")
            acceptance = .failed
        }
    }

    func inviteAccepted(_ connectionID: UUID, by participant: SharingParticipant) async throws {
        var kept = try currentData()
        // By its ID, never by name: the person accepting has no address for the sender to match.
        guard let index = kept.connections.firstIndex(where: { $0.id == connectionID }) else {
            // Canceled before the acceptance arrived: it stays revoked.
            adapter.revokeInvite(connectionID)
            return
        }
        // Already connected: whoever accepted first was kept, and the rest taken off then.
        guard kept.connections[index].state == .invited else { return }
        kept.connections[index].state = .connected
        kept.connections[index].connectedAt = clock.now
        try keep(kept)
        adapter.keepOnly(participant, in: connectionID)
    }

    func savedSyncState() -> SharingSyncState? {
        guard let kept = try? currentData() else { return nil }
        return SharingSyncState(engines: kept.engineStates, cache: kept.syncCache)
    }

    func listedConnectionIDs() -> Set<UUID>? {
        (try? currentData()).map { Set($0.connections.map(\.id)) }
    }

    func keepSyncState(_ state: SharingSyncState) throws {
        var kept = try currentData()
        guard kept.engineStates != state.engines || kept.syncCache != state.cache else { return }
        kept.engineStates = state.engines
        kept.syncCache = state.cache
        try keep(kept)
    }

    func inviteWithdrawn(_ connectionID: UUID) async throws {
        // Still accepting it: `invited` says it's unavailable once the accept returns, rather than
        // keeping a connection that no longer works.
        if accepting.contains(connectionID) {
            withdrawnWhileAccepting.insert(connectionID)
            return
        }
        var kept = try currentData()
        guard kept.connections.contains(where: { $0.id == connectionID }) else { return }
        kept.connections.removeAll { $0.id == connectionID }
        try keep(kept)
        acceptance = .unavailable
    }

    /// A reminder someone sent through the connection with `connectionID` (ticket 198): kept as a
    /// copy of this person's own, which starts right away or waits, as their Delivery mode for that
    /// connection says, and a receipt saying which goes back (#189's comment on #198). A send already
    /// kept is kept once. A revision of a copy not held yet creates it, since a person offline across
    /// a send and a revision hears of the revision first (#193); one of a copy held is applied to it
    /// (`applyRevision`, ticket 204). Through a connection that isn't connected, it is ignored.
    ///
    /// The reminder store goes first, so a sharing store that then won't keep the receipt leaves a
    /// copy the next delivery finds, and keeps the receipt then. Throws, for the adapter to offer it
    /// again, if either store can't keep it, or the reminders haven't been read.
    private func receive(_ sent: SentReminder, through connectionID: UUID, isRevision: Bool) throws {
        var kept = try currentData()
        guard let connection = connection(connectionID) else {
            Self.logger.info("A reminder sent through a connection that isn't connected wasn't kept")
            return
        }
        guard let receivedReminders else { throw ReceivedRemindersNotReady() }
        let held = try receivedReminders.copy(of: sent.reminder.id, through: connectionID)
        if let held, isRevision {
            return try applyRevision(sent, to: held, through: connection, in: receivedReminders)
        }
        let copy: Reminder
        if let held {
            copy = held
        } else {
            copy = sent.copy(through: connectionID, deliveryMode: connection.mine.deliveryMode, alarmSound: receivedReminders.defaultAlarmSound)
            try receivedReminders.keep(copy)
        }
        guard !kept.receivedSyncStates.contains(where: { $0.reminderID == copy.id }) else { return }
        kept.receivedSyncStates.append(ReceivedSyncState(reminderID: copy.id, notSharingThisOne: false))
        let receipt = SharingChange.receipt(copy.isWaiting ? .waitingForAcceptance : .started, for: sent.reminder.id, from: connectionID)
        kept.addToOutbox([receipt.entry])
        try keep(kept)
        adapter.submit(receipt)
        // The copy's status as it arrives, if status sharing is on (ticket 206).
        statusReporter.report()
    }

    /// The sender's revision of a copy held (ticket 204): the app model applies it, and a revision that
    /// changed something leaves the copy's change note, the latest change only. A sharing store that
    /// won't keep the note logs and carries on: the copy has changed, and the revision offered again
    /// would be ignored as not newer.
    private func applyRevision(_ sent: SentReminder, to held: Reminder, through connection: SharingConnection, in receivedReminders: any ReceivedReminders) throws {
        // The held copy with the sender's content laid over it, so what is the recipient's own (their
        // tags and alarm sound) stays theirs.
        let senders = sent.copy(through: connection.id, deliveryMode: connection.mine.deliveryMode, alarmSound: held.alarmSound)
        var revised = held
        revised.title = senders.title
        revised.notes = senders.notes
        revised.dueTime = senders.dueTime
        revised.repeatRule = senders.repeatRule
        revised.strength = senders.strength
        revised.pace = senders.pace
        revised.breakThroughFocus = senders.breakThroughFocus
        revised.origin = senders.origin
        let changes = try receivedReminders.applySendersRevision(revised)
        guard !changes.isEmpty else { return }
        do {
            var kept = try currentData()
            let note = ReceivedChangeNote(changes: changes, at: clock.now)
            kept.updateReceivedState(of: held.id) { $0.changeNote = note }
            try keep(kept)
        } catch {
            Self.logger.error("A change note couldn't be kept: \(error, privacy: .public)")
        }
    }

    /// The sender's Delete (ticket 205): the copy held of their reminder is Canceled, with its
    /// nudges and alarms. A cancel for a copy not held, delivered again, or through a connection
    /// that isn't connected changes nothing. Throws, for the adapter to offer it again, if the
    /// reminders haven't been read.
    private func cancelCopy(sentThrough change: SharingChange) throws {
        guard connection(change.connectionID) != nil, let sendersReminderID = change.reminderID else {
            Self.logger.info("A cancel through a connection that isn't connected, or for no reminder, wasn't applied")
            return
        }
        guard let receivedReminders else { throw ReceivedRemindersNotReady() }
        guard let held = try receivedReminders.copy(of: sendersReminderID, through: change.connectionID) else { return }
        try receivedReminders.cancel(held.id)
    }

    /// The app model hasn't been joined to sharing yet.
    struct ReceivedRemindersNotReady: Error {}

    /// Shows the connection with this ID if it is already connected, and returns whether it did.
    /// Opens the store first.
    private func showsConnection(_ connectionID: UUID) throws -> Bool {
        guard let known = try currentData().connections.first(where: { $0.id == connectionID && $0.state == .connected }) else { return false }
        acceptance = .connected(known)
        return true
    }
}
