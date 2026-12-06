import Foundation
import NudgeEngine
import NudgeShared
import Observation
import os

/// The composition root the screens bind to: it owns the engine, the store and both adapters.
/// Every event goes through it, and it saves what the engine holds after each one.
@MainActor
@Observable
final class AppModel {
    /// The screens read everything from the engine's read-outs. Only the model changes it.
    private(set) var engine: Engine
    private(set) var launchState = LaunchState.launching
    /// Why the latest save failed, or `nil` if it worked. Each save writes everything, so the
    /// next one that works makes up for it. The event itself stands: its plan has already
    /// reached the adapters.
    private(set) var saveError: (any Error)?
    /// What the adapters last read, for Settings' status rows (ticket 30), which show not
    /// determined. The banners (ticket 31) read `engine.reach`.
    private(set) var permissions = PermissionStates()
    /// What onboarding still has to show (ticket 31), or `nil` once it's finished.
    private(set) var onboarding: Onboarding?
    /// A second Continue while the prompts are up does nothing.
    private(set) var isAskingForPermissions = false
    /// When onboarding's prompts were answered. The App opened their closing makes comes within a
    /// moment, and leaves AlarmKit's state alone; a later return reads it again.
    private var promptsAnsweredAt: Date?

    enum Onboarding: Equatable {
        /// First launch: the welcome, then both prompts.
        case welcome
        /// Onboarding was finished but alarms were never asked for, as with data restored from a
        /// backup: only the alarm prompt, so no plan's alarm is held back for good.
        case alarmsOnly
    }

    enum LaunchState {
        case launching
        case ready
        /// The store couldn't be read (ticket 17's `StoreError.unreadable`, or the file wouldn't
        /// open). The model then leaves everything alone: a save would replace the file with
        /// nothing, and an empty plan would cancel the nudges already pending, which are better
        /// left to come. The screens say so (ticket 22).
        case storeUnreadable(any Error)
    }

    private let clock: any EngineClock
    /// The time now by the model's clock, which the reminder forms read: the system's time in the
    /// app, a test's or the screenshots harness's own elsewhere (#534).
    var now: Date { clock.now }
    /// Opens the store at launch. A file that won't open is reported like one that can't be
    /// read, and App opened tries again.
    private let openStore: () throws -> ReminderStore
    /// The store, once it has opened.
    private var store: ReminderStore?
    private let notifications: NotificationAdapter
    private let alarms: AlarmAdapter
    private let scheduler: CombinedSchedulerAdapter
    private let timeZone: TimeZone
    private let giveUpLimit: GiveUpLimit
    private let onboardingRecord: OnboardingRecord
    /// The choices Delete All Data clears: the Default Pace and Default Alarm Sound, and the sorts.
    private let settingsRecords: SettingsRecords
    /// Where a Done waits while the store can't be read (ticket 32).
    private let doneQueue: DoneQueue
    /// Settings' Sharing switch (#387, #388), which makes the sharing model and lets it go.
    private let sharingSwitch: SharingSwitch

    /// What sharing keeps and does (ticket 192), or `nil` while Settings' Sharing switch is off
    /// (#387). Every sharing screen shows only with one, and with none no sharing work the person
    /// sees runs. It reads its own store and reports to no one but itself, so nothing here waits for
    /// it or changes with it.
    var sharing: SharingModel? { sharingSwitch.model }

    /// Settings' Sharing switch (#387).
    var isSharingOn: Bool { sharing != nil }

    /// Whether this person has Pro, with Buy and Restore (#475): everything that needs to know asks
    /// it. Started at launch and checked again on each App opened.
    let pro: ProModel

    /// Where How Sharing Works' opening by itself has got to (#424).
    private enum FirstSharingTutorial {
        /// Sharing hasn't just been turned on for the first time with the tutorial unseen, or it
        /// has been closed, or Change These counted it as seen.
        case notPending
        /// Turn On Sharing on an invite's prompt: the tutorial waits for the Connected sheet, or the
        /// message that the invite couldn't be accepted, to close, since one closes before the next
        /// opens.
        case waitingForInviteOutcome
        /// The shell opens it now.
        case due
    }

    private var firstSharingTutorial = FirstSharingTutorial.notPending
    private let sharingTutorial: SharingTutorialRecord
    private let quietHoursTutorial: QuietHoursTutorialRecord

    /// Whether How Quiet Hours Work should open by itself when the Quiet Hours page opens (#468):
    /// it hasn't been seen. Read from the record each time, as the Default Pace is.
    var isQuietHoursTutorialDue: Bool {
        access(keyPath: \.isQuietHoursTutorialDue)
        return !quietHoursTutorial.isSeen
    }

    /// How Quiet Hours Work closed, by Close, Done or a swipe (#468): it never opens by itself again.
    func quietHoursTutorialClosed() {
        withMutation(keyPath: \.isQuietHoursTutorialDue) { quietHoursTutorial.isSeen = true }
    }

    #if DEBUG
    /// The device seed's (#468): How Quiet Hours Work unseen again, for its phone check.
    func markQuietHoursTutorialUnseen() {
        withMutation(keyPath: \.isQuietHoursTutorialDue) { quietHoursTutorial.isSeen = false }
    }

    /// The device seed's (#547): whether onboarding has finished.
    var isOnboardingFinished: Bool { onboardingRecord.isFinished }

    /// The device seed's (#547): onboarding finished, or not, so its Welcome opens over the app as
    /// on a fresh install, for its phone check.
    func seedOnboarding(finished: Bool) {
        onboardingRecord.isFinished = finished
        onboarding = finished ? nil : .welcome
    }
    #endif

    /// Whether How Sharing Works should open by itself now (#424): Sharing has just been turned on
    /// for the first time, and the tutorial hasn't been seen. The shell opens it while this is true,
    /// and closing it calls `sharingTutorialClosed()`.
    var isSharingTutorialDue: Bool { firstSharingTutorial == .due }

    /// Who sent each received reminder, for its "From <name>" label (ticket 199). Read from the
    /// sharing store's data, so a screen that reads it changes when a connection does.
    var senders: Senders {
        sharing.map { Senders(sharing: $0.data) } ?? Senders()
    }

    /// `giveUpLimit` is the shipped one; only tests pass another, to reach a take-over. `sharing`
    /// turns Sharing on for this launch with that model whatever the switch's record says (the Debug
    /// stand-in, and tests); otherwise `makeSharing` makes it while the record says on.
    init(
        clock: any EngineClock,
        openStore: @escaping () throws -> ReminderStore,
        notifications: NotificationAdapter,
        alarms: AlarmAdapter,
        onboardingRecord: OnboardingRecord = .standard,
        settingsRecords: SettingsRecords = .standard,
        doneQueue: DoneQueue,
        pro: ProModel,
        sharing: SharingModel? = nil,
        sharingSwitch: SharingSwitchRecord = .standard,
        sharingTutorial: SharingTutorialRecord = .standard,
        quietHoursTutorial: QuietHoursTutorialRecord = .standard,
        makeSharing: @escaping () -> SharingModel? = { nil },
        timeZone: TimeZone = .autoupdatingCurrent,
        giveUpLimit: GiveUpLimit = .shipped
    ) {
        self.clock = clock
        self.openStore = openStore
        self.notifications = notifications
        self.alarms = alarms
        self.timeZone = timeZone
        self.giveUpLimit = giveUpLimit
        self.onboardingRecord = onboardingRecord
        self.settingsRecords = settingsRecords
        self.doneQueue = doneQueue
        self.sharingSwitch = SharingSwitch(model: sharing, record: sharingSwitch, make: makeSharing)
        self.sharingTutorial = sharingTutorial
        self.quietHoursTutorial = quietHoursTutorial
        self.pro = pro
        onboarding = onboardingRecord.isFinished ? nil : .welcome
        scheduler = CombinedSchedulerAdapter(adapters: [notifications, alarms])
        // Never handed an event before `launch()` replaces it, so it never applies a plan.
        engine = Engine(clock: clock, scheduler: scheduler, giveUpLimit: giveUpLimit, timeZone: timeZone)
        // Here rather than after launch, so no report is missed: each one waits for launch.
        notifications.events = self
        alarms.events = self
        self.sharingSwitch.start(reportingTo: self)
    }

    /// Settings' Sharing switch (#387). On makes sharing at once and asks iCloud, so without it the
    /// paused messages (#210) say why. Off happens here only when `sharingOff` is `atOnce`, and a
    /// failure is silent: Settings asks and reports a failure itself, and calls
    /// `turnSharingOff(choosing:)` (#388). Either way the record keeps the choice, even in a launch
    /// the Debug stand-in turned on.
    func setSharing(on: Bool) {
        if on {
            turnSharingOn(thenTutorial: .due)
        } else if sharingOff == .atOnce {
            try? turnSharingOff(choosing: .remove)
        }
    }

    /// How Sharing Works closed, by Close, Done or a swipe (#424): it never opens by itself again.
    func sharingTutorialClosed() {
        firstSharingTutorial = .notPending
        sharingTutorial.isSeen = true
    }

    /// Turns the switch on, and the first time, with the tutorial unseen, moves it on to `next`.
    private func turnSharingOn(thenTutorial next: FirstSharingTutorial) {
        let wasOff = !isSharingOn
        sharingSwitch.turnOn()
        if wasOff, isSharingOn, !sharingTutorial.isSeen { firstSharingTutorial = next }
    }

    /// An invite the person opened while Sharing is off (#389), held with what hands it to the
    /// adapter until they answer.
    private struct HeldInvite {
        var invite: PendingInvite
        /// Gives the invite to the adapter, which Turn On Sharing has made by then.
        var handOver: @MainActor () -> Void
    }

    private var heldInvite: HeldInvite?

    /// The invite waiting for the prompt "Turn on sharing to connect with <name>?" (#389), or `nil`.
    var pendingInvite: PendingInvite? { heldInvite?.invite }

    /// An invite the system handed over (#217, #389): from `senderName`, and `handOver` gives it to
    /// the sharing adapter. With Sharing on it goes straight on. With Sharing off there's no model
    /// and no adapter to take it, so it is held and the person is asked; a newer invite replaces an
    /// unanswered one. A model winding down (#388) counts as off.
    func receiveInvite(from senderName: String, handOver: @escaping @MainActor () -> Void) {
        guard sharing == nil else { return handOver() }
        heldInvite = HeldInvite(invite: PendingInvite(senderName: senderName), handOver: handOver)
    }

    /// The person's answer to the prompt (#389). Turn On Sharing turns Sharing on, which makes the
    /// adapter, and then hands it the invite, so the usual accept runs and ends in Connected. Not
    /// Now drops the invite unanswered: Sharing stays off, no connection is made, and the sender's
    /// invite is still open, so opening it again asks again. Sharing turned on meanwhile, from
    /// Settings, takes the invite whichever the answer.
    func answerPendingInvite(turnOnSharing: Bool) {
        let held = heldInvite
        heldInvite = nil
        guard turnOnSharing || sharing != nil else { return }
        turnSharingOn(thenTutorial: .waitingForInviteOutcome)
        held?.handOver()
    }

    /// What came of an invite has closed (#424): the Connected sheet, after Done or a swipe (the
    /// developer's call, 2026-11-15), or the message that it was unavailable or couldn't be accepted.
    /// The first time Sharing was turned on through an invite, the tutorial opens now, as what was
    /// showing has gone; Sharing is on whether or not the accept worked.
    func inviteOutcomeClosed() {
        guard firstSharingTutorial == .waitingForInviteOutcome else { return }
        firstSharingTutorial = sharingTutorial.isSeen ? .notPending : .due
    }

    /// Change These on the Connected sheet, which opens the connection's page (#424): that counts
    /// as having seen the tutorial, so none follows the sheet, now or later.
    func changeTheseChosen() {
        if firstSharingTutorial == .waitingForInviteOutcome { firstSharingTutorial = .notPending }
        sharingTutorial.isSeen = true
    }

    /// Whether the Sharing switch can turn off yet (#387): its reminders and its store have been
    /// read. Cheap, for a view's body; true while it's off.
    var canTurnSharingOff: Bool {
        guard let sharing else { return true }
        guard sharing.hasReadStore, case .ready = launchState, store != nil else { return false }
        return true
    }

    /// What turning Sharing off takes (#388), or `nil` while it's off. Anything it would delete is
    /// asked about first, as every destructive action is: a connection, an invite, a reminder sent
    /// or received.
    var sharingOff: SharingOff? {
        guard let sharing else { return nil }
        guard canTurnSharingOff else { return .notYet }
        let connections = sharing.data.connections
        let received = engine.reminders.count(where: \.isReceived)
        guard !connections.isEmpty || !sharing.data.sentReminders.isEmpty || received > 0 else { return .atOnce }
        return .confirm(SharingOffSummary(
            connected: connections.count { $0.state == .connected },
            invited: connections.count { $0.state == .invited },
            received: received
        ))
    }

    /// The Turn Off Sharing sheet's confirmation (#388), and Settings' switch with nothing to
    /// delete: Disconnect for everyone at once. Every connection ends as Disconnect ends it, so each
    /// other person sees Connection Ended; every open invite is revoked; the Sent list, its history
    /// and the connection settings go (`SharingModel.deleteEverything`). `choice` is done to every
    /// reminder received, as Disconnect does it. The sharing store goes first, so one that won't
    /// keep it changes nothing. Then the switch turns off, and sharing winds down until the
    /// disconnects have reached iCloud (`SharingSwitch`). Throws if the reminders haven't been read,
    /// or the sharing store won't keep it.
    func turnSharingOff(choosing choice: DisconnectChoice) throws {
        guard sharing != nil else { return }
        guard case .ready = launchState, store != nil else { throw RemindersNotLoaded() }
        let connectionIDs = Set(engine.reminders.compactMap(\.receivedThrough))
        try disconnectEveryoneAndTurnSharingOff()
        endReceiving(through: connectionIDs, choosing: choice)
    }

    /// Ends every connection and turns the switch off, so no status report goes out for a copy that
    /// is going. Turn Off Sharing's and Delete All Data's.
    private func disconnectEveryoneAndTurnSharingOff() throws {
        try sharing?.deleteEverything()
        sharingSwitch.turnOff()
    }

    /// Launch, after setting aside a launch that couldn't read the store. Before the first unlock
    /// after a restart, data protection keeps the store shut, and a Done action can launch the
    /// app then. Only call it once the phone is unlocked: App opened, protected data becoming
    /// available, or an Open the person authenticated for.
    private func launchTryingAnUnreadStoreAgain() async {
        if case .storeUnreadable = launchState {
            launching = nil
            launchState = .launching
        }
        await launch()
    }

    private func makeEngine(permissions: PermissionStates) -> Engine {
        Engine(
            clock: clock, scheduler: scheduler, giveUpLimit: giveUpLimit, timeZone: timeZone, permissions: permissions,
            quietHours: quietHours
        )
    }

    /// The one launch, which the app delegate starts and App opened waits for.
    private var launching: Task<Void, Never>?

    /// Reads the store and the permissions, then plans once (ticket 17's order). It runs once;
    /// later calls wait for that run.
    func launch() async {
        if launching == nil {
            launching = Task { await load() }
        }
        await launching?.value
    }

    /// The engine is built with the real permissions, so no throwaway plan reaches the adapters
    /// first.
    private func load() async {
        // First, whatever the store does: Pro is the App Store's, not the store's, and Apple asks
        // for the transaction listener from launch.
        pro.start()
        let stored: StoredData
        do {
            let store = try store ?? openStore()
            self.store = store
            stored = try store.load()
        } catch {
            Self.logger.error("The store couldn't be read: \(error, privacy: .public)")
            launchState = .storeUnreadable(error)
            return
        }
        // `UserDefaults` is shut before the first unlock too, so a launch then read onboarding as
        // not finished. It reads the record again now that the store has opened.
        if onboarding == .welcome, onboardingRecord.isFinished {
            onboarding = nil
        }
        let permissions = await currentPermissions()
        self.permissions = permissions
        if onboarding == nil, await alarms.isKnownNotAskedYet() {
            onboarding = .alarmsOnly
        }
        var engine = makeEngine(permissions: permissions)
        engine.update(tags: stored.tags)
        engine.update(histories: stored.histories)
        // Before the reminders, which plan once with them in place (#368).
        engine.update(replacedQuietHours: settingsRecords.quietHours.replacedQuietHours)
        engine.update(reminders: stored.reminders)
        let queued = loadQueuedDones()
        for done in queued {
            engine.markDone(done.reminderID, occurrenceDueAt: done.dueTime, doneAt: done.doneAt)
        }
        self.engine = engine
        launchState = .ready
        // The switch's record read off before the first unlock, as onboarding's did.
        sharingSwitch.makeAsRecorded()
        // Not awaited: sharing's store and iCloud account must never hold up personal reminders.
        sharing?.refreshAccountState()
        // The file goes only once its Dones are saved; until then the next launch merges them
        // again, and the engine ignores a Done for an occurrence already closed.
        if !queued.isEmpty, save() {
            removeQueuedDones()
        }
    }

    /// The Dones chosen while the store couldn't be read, after making the queue's folder for the
    /// next restart. A file that won't decode is deleted: it never will, and the occurrences it
    /// named keep nudging, so the person can choose Done again. One that couldn't be read is kept
    /// for the next launch.
    private func loadQueuedDones() -> [QueuedDone] {
        do {
            try doneQueue.makeFolder()
        } catch {
            Self.logger.error("The queue's folder couldn't be made: \(error, privacy: .public)")
        }
        do {
            return try doneQueue.dones()
        } catch is DecodingError {
            Self.logger.error("The queued Dones were unreadable and are deleted")
            removeQueuedDones()
            return []
        } catch {
            Self.logger.error("The queued Dones couldn't be read: \(error, privacy: .public)")
            return []
        }
    }

    private func removeQueuedDones() {
        do {
            try doneQueue.removeAll()
        } catch {
            Self.logger.error("The queued Dones couldn't be deleted: \(error, privacy: .public)")
        }
    }

    /// The phone was unlocked for the first time since a restart, so the store can be read
    /// (ticket 32). It is opened, if it couldn't be before, and the Dones queued meanwhile merged.
    func protectedDataBecameAvailable() async {
        await launchTryingAnUnreadStoreAgain()
    }

    /// App opened (ticket 07): badges asked for again if an upgraded install lacks them (#89),
    /// permissions read again, then a fresh plan, which also refills the notifications past the
    /// 64 the system keeps pending (ticket 18).
    func appOpened() async {
        await launchTryingAnUnreadStoreAgain()
        sharing?.refreshAccountState()
        // AlarmKit sent no update for a change made in Settings while the app was suspended
        // (ticket 30's device check), so its state is read again, off the main thread. Not
        // around onboarding's prompts, which each make an App opened: there the answer is the
        // state, and a read right after the prompt froze the iPhone (ticket 22).
        if !isAskingForPermissions, !promptsJustAnswered {
            await alarms.refreshAuthorization()
        }
        // Before the read, so it finds badges on. An install upgraded from 1.1.0 has no Badges
        // row in iOS Settings to turn them on with (#89).
        await notifications.requestBadgesIfMissing()
        refreshPermissions()
        await permissionsRefresh?.value
        replan()
        // A refund or a family removal made while the app was closed may come with no transaction
        // change, so Pro is read again. Last, so the App Store never holds up the plan.
        await pro.check()
    }

    /// The tab shell's minute tick, while the app is in front. An alarm coming due, or an
    /// occurrence closing as Missed, tells the app nothing, so the Icon badge catches up with the
    /// Now badge here: a re-plan, only when the count has changed.
    func minutePassed() {
        // A copy coming due changes its status with no event, and the sender is told (ticket 206).
        sharing?.statusReporter.report()
        guard engine.badgeCount != notifications.plannedBadgeCount else { return }
        replan()
    }

    /// A fresh plan from what the engine holds, for when time has moved on with no event: it
    /// refills the notifications past the 64 the system keeps pending (ticket 18), and sets the
    /// Icon badge to the live count.
    private func replan() {
        perform { $0.update(reminders: $0.reminders) }
    }

    /// Onboarding's Continue: the notification prompt, then the alarm prompt whatever the person
    /// chose, then the new permissions reach the engine, whose re-plan schedules the alarms held
    /// back until now. A prompt already answered returns at once without showing. Onboarding is
    /// finished only once both have answered, so if the app is killed in between it shows again.
    func askForPermissions() async {
        guard let step = onboarding, !isAskingForPermissions else { return }
        isAskingForPermissions = true
        defer { isAskingForPermissions = false }
        if step == .welcome {
            do {
                _ = try await notifications.requestAuthorization()
            } catch {
                Self.logger.error("The notification prompt failed: \(error, privacy: .public)")
            }
        }
        do {
            _ = try await alarms.requestAuthorization()
        } catch {
            Self.logger.error("The alarm prompt failed: \(error, privacy: .public)")
        }
        onboardingRecord.isFinished = true
        onboarding = nil
        promptsAnsweredAt = clock.now
        refreshPermissions()
        await permissionsRefresh?.value
    }

    /// Within a moment of the prompts' answer, when the App opened a prompt's closing makes
    /// comes. Two seconds, by the model's clock.
    private var promptsJustAnswered: Bool {
        promptsAnsweredAt.map { clock.now.timeIntervalSince($0) < 2 } ?? false
    }

    /// Where the app was asked to go from outside its screens. The tab shell (ticket 22) follows
    /// it, and sets it back to `nil` once it has.
    var route: Route?

    enum Route: Equatable {
        case now
        /// Reminder details (ticket 27), where its occurrence's Done is.
        case reminderDetails(Reminder.ID)
        /// A sent reminder's details, in Reminders' Sent (#578).
        case sentReminderDetails(Reminder.ID)
    }

    /// The alarm's Open button (ticket 20's intent, which also stops the ring): the reminder's
    /// details. If the app no longer holds the reminder, the details say it isn't found, so the
    /// person isn't left on Now wondering where it went (ticket 27).
    func showReminder(_ reminderID: Reminder.ID) {
        route = .reminderDetails(reminderID)
    }

    /// The alarm's Open button, through ticket 20's intent. Ticket 02 B: Open doesn't silence the
    /// ring, and C: on a locked phone it opens the app once the person authenticates, so without
    /// a stop here the ring would go on with no alert left to stop it from. The stop comes first,
    /// before anything that waits. The route waits for the store to be read, when Open is what
    /// launched the app: set sooner, the details would say "Reminder Not Found" until it was.
    func open(alarmID: UUID, reminderID: Reminder.ID) async {
        do {
            try alarms.stop(alarmID)
        } catch {
            Self.logger.error("The alarm wouldn't stop: \(error, privacy: .public)")
        }
        await launchTryingAnUnreadStoreAgain()
        showReminder(reminderID)
    }

    /// What `OpenReminderIntent` calls, registered with `AppDependencyManager` at launch. The model
    /// lives as long as the app, so holding it here keeps nothing alive that wouldn't be.
    var alarmOpener: AlarmOpener {
        AlarmOpener { [self] alarmID, reminderID in
            await open(alarmID: alarmID, reminderID: reminderID)
        }
    }

    /// The alarm's Stop, through ticket 87's intent: the Icon badge set to the live count, since a
    /// Relentless reminder that came due while the app was suspended changed nothing on the icon
    /// (icon-badge spec, decision 6). Always a re-plan, unlike the minute tick: the icon may have
    /// drifted from the last plan while the app was suspended. Nothing else: Stop only silences
    /// the ring (ADR 0001), and a re-plan never cancels an alarm that is ringing. Not the unlock
    /// retry, since the phone may be locked; before the first unlock there is no count to set.
    /// Returns once the badge is set, for the intent to wait on.
    func refreshBadge() async {
        await launch()
        replan()
        await waitUntilApplied()
    }

    /// What `RefreshBadgeIntent` calls, registered with `AppDependencyManager` at launch, as
    /// `alarmOpener` is.
    var badgeRefresher: BadgeRefresher {
        BadgeRefresher { [self] in
            await refreshBadge()
        }
    }

    /// The route, which is then cleared: the tab shell follows each one once.
    func takeRoute() -> Route? {
        defer { route = nil }
        return route
    }

    func add(_ reminder: Reminder) {
        perform { $0.add(reminder) }
    }

    #if DEBUG
    /// The device seed's add (docs/agents/device-testing.md): the reminder joins the list as the
    /// engine's add would put it, but keeps the creation date it carries instead of being stamped
    /// with now, so the Created sort has dates to sort by. The engine keeps stamping a reminder
    /// made by hand with now; this exists in Debug builds only.
    func addKeepingCreationDate(_ reminder: Reminder) {
        perform { $0.update(reminders: $0.reminders + [reminder]) }
    }

    /// The device seed's quiet span (#369): `start` to `end` reads as quiet hours that were on
    /// then and turned off at `replacedAt`, kept with the replaced schedules in the record and the
    /// engine, so a seeded reminder's nudges in it count as held. The current schedules don't change.
    /// A span that crosses midnight is one schedule on its first day, as the Quiet Hours page makes.
    func addSeedQuietSpan(from start: Date, to end: Date, replacedAt: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        func time(of date: Date) -> TimeOfDay? {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return try? TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        }
        guard
            let startTime = time(of: start), let endTime = time(of: end),
            let day = RepeatRule.Weekday(rawValue: calendar.component(.weekday, from: start)),
            let schedule = try? QuietHoursSchedule(start: startTime, end: endTime, days: [day])
        else {
            Self.logger.error("The seed's quiet span from \(start, privacy: .public) to \(end, privacy: .public) couldn't be made")
            return
        }
        let span = Replaced(value: QuietHours(schedules: [schedule]), replacedAt: replacedAt)
        setReplacedQuietHours((engine.replacedQuietHours + [span]).sorted { $0.replacedAt < $1.replacedAt })
    }

    /// Takes away the seed's span added with `replacedAt`, and no other replaced schedules.
    func removeSeedQuietSpan(replacedAt: Date) {
        setReplacedQuietHours(engine.replacedQuietHours.filter { $0.replacedAt != replacedAt })
    }

    private func setReplacedQuietHours(_ replaced: [Replaced<QuietHours>]) {
        settingsRecords.quietHours.replacedQuietHours = replaced
        perform { $0.update(replacedQuietHours: replaced) }
    }
    #endif

    func markDone(_ reminderID: Reminder.ID) {
        performDone(of: reminderID) { $0.markDone(reminderID) }
    }

    /// A Done on the engine, and the ring of the occurrence it closed silenced (spec #104, decision
    /// 52): that occurrence's only, and none if the engine ignored the Done.
    private func performDone(of reminderID: Reminder.ID, _ done: (inout Engine) -> Void) {
        perform { engine in
            let open = engine.openOccurrence(for: reminderID)
            done(&engine)
            if let open, engine.occurrence(of: reminderID, dueAt: open.dueTime)?.state == .done {
                alarms.stopRinging(of: reminderID, dueAt: [open.dueTime])
            }
        }
    }

    func edit(_ edited: Reminder) throws(EditError) {
        try perform { engine throws(EditError) in try engine.edit(edited) }
    }

    /// Pausing asks the reminder to stop nudging, so its ring stops too (spec #104, decision 52).
    func pause(_ reminderID: Reminder.ID) {
        perform { engine in
            engine.pause(reminderID)
            alarms.stopRinging(of: reminderID, dueAt: engine.dueTimesAnAlarmMayBeRinging(for: reminderID))
        }
    }

    func resume(_ reminderID: Reminder.ID) throws(ResumeError) {
        try perform { engine throws(ResumeError) in try engine.resume(reminderID) }
    }

    /// The new tag, or `nil` if the store hasn't been read (see `launchState`).
    @discardableResult
    func createTag(named name: String) throws(TagNameError) -> Tag? {
        var tag: Tag?
        try perform { engine throws(TagNameError) in tag = try engine.createTag(named: name) }
        return tag
    }

    func renameTag(_ tagID: Tag.ID, to name: String) throws(TagNameError) {
        try perform { engine throws(TagNameError) in try engine.renameTag(tagID, to: name) }
    }

    /// The tag goes from the engine and the store; its reminders stay (ticket 16).
    func deleteTag(_ tagID: Tag.ID) {
        perform({ $0.deleteTag(tagID) }, storeChange: { try $0.deleteTag(tagID) })
    }

    /// The reminder and its whole history go, from the engine and the store (ticket 12), and its
    /// alarm stops if it is ringing (#124), and its nudges already in Notification Center go (#156).
    /// The due times are read first: Delete forgets them. A received reminder's Remove (ticket 200)
    /// is the same, and its sync state goes from the sharing store; a sharing store that won't keep
    /// that leaves a sync state with no reminder, which nothing reads. Returns whether the reminder
    /// was there and is gone, so VoiceOver confirms only a Remove that took (#221).
    @discardableResult
    func delete(_ reminderID: Reminder.ID) -> Bool {
        guard engine.reminders.contains(where: { $0.id == reminderID }) else { return false }
        if let copy = engine.reminders.first(where: { $0.id == reminderID && $0.isReceived }) {
            // Before the sync state goes: it holds "Don't share this one" (ticket 206).
            sharing?.statusReporter.removing(copy)
            do {
                try sharing?.forgetReceived(reminderID)
            } catch {
                Self.logger.error("A removed reminder's sync state couldn't be forgotten: \(error, privacy: .public)")
            }
        }
        perform({ engine in
            let dueTimes = engine.dueTimesAnAlarmMayBeRinging(for: reminderID)
            engine.delete(reminderID)
            alarms.stopRinging(of: reminderID, dueAt: dueTimes)
            notifications.removeDeliveredNotifications(of: reminderID)
        }, storeChange: { try $0.delete(reminderID) })
        return !engine.reminders.contains { $0.id == reminderID }
    }

    /// Accept on a received reminder waiting to be accepted (Ask me first, ticket 203): it starts as
    /// the engine's `accept(_:)` says, and the sender is told it started. Accepting anything else is
    /// ignored and tells no one. A sharing store that won't keep the receipt leaves the copy started
    /// and the sender seeing it waiting; that is logged. Returns whether it started, so VoiceOver
    /// confirms only an Accept that took (#221).
    @discardableResult
    func accept(_ reminderID: Reminder.ID) -> Bool {
        guard let waiting = engine.reminders.first(where: { $0.id == reminderID && $0.isWaiting }) else { return false }
        perform { $0.accept(reminderID) }
        guard engine.reminders.contains(where: { $0.id == reminderID && !$0.isWaiting }) else { return false }
        do {
            try sharing?.accepted(waiting)
        } catch {
            Self.logger.error("An accepted reminder's receipt couldn't be sent: \(error, privacy: .public)")
        }
        return true
    }

    /// Disconnect, and the other person's Continue on Connection Ended (ticket 197): ends the
    /// connection with `connectionID` and does the person's choice to what they received through
    /// it. The sharing store goes first, so one that won't keep it changes nothing, reminders
    /// included. What Remove deletes stops ringing and leaves Notification Center, as Delete does;
    /// what Keep keeps is planned as before. Throws if the reminders or the sharing store can't be
    /// read, or the sharing store won't keep it.
    func disconnect(_ connectionID: UUID, choosing choice: DisconnectChoice) throws {
        guard let sharing else { return }
        guard case .ready = launchState, store != nil else { throw RemindersNotLoaded() }
        let received = engine.reminders.filter { $0.receivedThrough == connectionID }.map(\.id)
        try sharing.disconnect(connectionID, received: Set(received))
        endReceiving(through: [connectionID], choosing: choice)
    }

    /// Does `choice` to what was received through each of `connectionIDs`, as the engine's
    /// `disconnect(_:choosing:)` does: what it removes stops ringing and leaves Notification Center,
    /// as Delete does; what it keeps is planned as before. Disconnect's, and a change of Apple
    /// Account's (ticket 212).
    private func endReceiving(through connectionIDs: Set<UUID>, choosing choice: DisconnectChoice) {
        perform { engine in
            let received = engine.reminders.filter { $0.receivedThrough.map(connectionIDs.contains) ?? false }
            let dueTimes = Dictionary(uniqueKeysWithValues: received.map { ($0.id, engine.dueTimesAnAlarmMayBeRinging(for: $0.id)) })
            for connectionID in connectionIDs {
                for reminderID in engine.disconnect(connectionID, choosing: choice) {
                    alarms.stopRinging(of: reminderID, dueAt: dueTimes[reminderID] ?? [])
                    notifications.removeDeliveredNotifications(of: reminderID)
                }
            }
        }
    }

    /// The reminder store hasn't been read, so what was received can't be removed or kept yet.
    struct RemindersNotLoaded: Error {}

    /// Send To (ticket 198): sends `reminder` to the people whose connections are in
    /// `connectionIDs`, through sharing, never adding it to this person's own reminders. Throws,
    /// sending nothing, with no sharing, or if sharing turns it down (`SharingModel.send`).
    func send(_ reminder: Reminder, to connectionIDs: [UUID]) throws {
        guard let sharing else { throw NoSharing() }
        try sharing.send(reminder, to: connectionIDs)
    }

    /// The sender's Edit of a sent reminder (ticket 201): it goes to its recipients through sharing.
    /// Throws, changing and sending nothing, with no sharing, or if the sharing store won't keep it.
    func reviseSent(_ edited: Reminder) throws {
        guard let sharing else { throw NoSharing() }
        try sharing.reviseSent(edited)
    }

    /// `deleteSent`, for a sent reminder's details and its Sent row (#429): false, with the error
    /// logged, when it wasn't kept. The reminder then stays on screen and on every copy, and the
    /// screen says so (`couldntDeleteSentAlert`).
    func deleteSentLoggingFailure(_ reminderID: Reminder.ID) -> Bool {
        do {
            try deleteSent(reminderID)
            return true
        } catch {
            Self.logger.error("A sent reminder couldn't be deleted: \(error, privacy: .public)")
            return false
        }
    }

    /// The sender's Delete on a sent reminder's details (ticket 201). Throws, changing and sending
    /// nothing, with no sharing, or if the sharing store won't keep it.
    func deleteSent(_ reminderID: Reminder.ID) throws {
        guard let sharing else { throw NoSharing() }
        try sharing.deleteSent(reminderID)
    }

    /// A received reminder's "Don't share this one" (ticket 200). Throws with no sharing, or if the
    /// sharing store won't keep it.
    func setNotSharing(_ notSharing: Bool, for reminderID: Reminder.ID) throws {
        guard let sharing else { throw NoSharing() }
        try sharing.setNotSharingThisOne(notSharing, for: reminderID)
    }

    /// Sharing is switched off (#387), so nothing can be sent.
    struct NoSharing: Error {}

    /// Settings' Default Pace (ticket 09), what a new reminder starts with. Read from the record
    /// each time, not kept from launch: before the first unlock `UserDefaults` reads as empty, so
    /// a launch then would see Consistent · 10 min whatever the person chose.
    var defaultPace: DefaultPace {
        get {
            access(keyPath: \.defaultPace)
            return settingsRecords.defaultPace.defaultPace
        }
        set {
            withMutation(keyPath: \.defaultPace) { settingsRecords.defaultPace.defaultPace = newValue }
        }
    }

    /// Settings' Default Alarm Sound (#228). Read from the record each time, as the Default Pace
    /// is. Changing it changes no reminder already made.
    var defaultAlarmSound: AlarmSound {
        get {
            access(keyPath: \.defaultAlarmSound)
            return settingsRecords.defaultAlarmSound.sound
        }
        set {
            withMutation(keyPath: \.defaultAlarmSound) { settingsRecords.defaultAlarmSound.sound = newValue }
        }
    }

    /// How many reminders Use for All Reminders would change (#458): those, one's own and received,
    /// not on the Default Alarm Sound. What the confirmation counts, and none dims the row.
    /// Reminders the person sent have no sound on this iPhone, so they aren't among them.
    var remindersToChangeByUseForAll: Int {
        engine.reminderCount(notUsing: defaultAlarmSound)
    }

    /// Use for All Reminders (#458): every reminder, one's own and received, takes the Default
    /// Alarm Sound. A nudging reminder's alarms yet to ring are replaced with the new tone; one
    /// ringing now isn't cut off, since a re-plan never cancels a ring. Nothing reaches a sender:
    /// a copy's sound is the recipient's own and is in no status report.
    func useDefaultAlarmSoundForAllReminders() {
        let sound = defaultAlarmSound
        perform { $0.useAlarmSoundForAllReminders(sound) }
    }

    /// The Reminders tab's Sort menu choice (#115). Read from the record each time, as the Default
    /// Pace is, so a launch before the first unlock doesn't fix it at Created, Oldest First.
    var remindersSort: RemindersSort {
        get {
            access(keyPath: \.remindersSort)
            return settingsRecords.remindersSort.sort
        }
        set {
            withMutation(keyPath: \.remindersSort) { settingsRecords.remindersSort.sort = newValue }
        }
    }

    /// The Tags tab's Sort menu choice (#140), apart from the Reminders tab's. Read from the record
    /// each time, as `remindersSort` is.
    var tagsSort: TagSort {
        get {
            access(keyPath: \.tagsSort)
            return settingsRecords.tagsSort.sort
        }
        set {
            withMutation(keyPath: \.tagsSort) { settingsRecords.tagsSort.sort = newValue }
        }
    }

    /// The quiet hours schedules (#366), none until a person sets one, which means off. Read from
    /// the record each time, as the Default Pace is, so a launch before the first unlock doesn't
    /// fix it at none. A change after launch re-plans (#368): nudges now inside a window are
    /// cancelled, ones no longer inside are scheduled, and the schedules it replaced are saved with
    /// them. Before launch it only saves: the launch builds its engine from the record.
    var quietHours: QuietHours {
        get {
            access(keyPath: \.quietHours)
            return settingsRecords.quietHours.quietHours
        }
        set {
            withMutation(keyPath: \.quietHours) {
                settingsRecords.quietHours.quietHours = newValue
                // The engine's list is only the saved one once launch has handed it back.
                guard case .ready = launchState else { return }
                perform { $0.update(quietHours: newValue) }
                settingsRecords.quietHours.replacedQuietHours = engine.replacedQuietHours
            }
        }
    }

    /// The Quiet Hours page's switch (#370): turns the schedule `id` on or off and keeps it in its
    /// place. Like saving and deleting, it writes through `quietHours`, so the re-plan follows and
    /// the schedules it replaced are kept for past Missed notes; a change that leaves the schedules
    /// as they were changes nothing.
    func switchQuietHoursSchedule(_ id: QuietHoursSchedule.ID, on: Bool) {
        changeQuietHours { $0.switchSchedule(id, on: on) }
    }

    /// Add Schedule's and a schedule's sheet (#371): a new schedule at the end of the list, an
    /// edited one in its place.
    func saveQuietHoursSchedule(_ schedule: QuietHoursSchedule) {
        changeQuietHours { $0.saveSchedule(schedule) }
    }

    /// Delete Schedule (#371), once the person has confirmed it.
    func deleteQuietHoursSchedule(_ id: QuietHoursSchedule.ID) {
        changeQuietHours { $0.deleteSchedule(id) }
    }

    /// Quiet Now (#497): on holds every nudge from now until it is turned off, whatever the
    /// schedules say. Written through `quietHours`, as a schedule's change is, so it re-plans at
    /// once. Turning it on while it is on keeps the first moment.
    func turnQuietNow(on: Bool) {
        let now = clock.now
        changeQuietHours { quietHours in
            if on { quietHours.turnOnQuietNow(at: now) } else { quietHours.turnOffQuietNow() }
        }
    }

    private func changeQuietHours(_ change: (inout QuietHours) -> Void) {
        var changed = quietHours
        change(&changed)
        quietHours = changed
    }

    /// Whether quiet hours hold nudges at `date` and until when, or when the next schedule
    /// starts: what Settings' Quiet Hours row reads (#370).
    func quietHoursState(at date: Date) -> QuietHoursState {
        engine.quietHoursState(at: date)
    }

    /// The line under the holding banner's title on Now, My Day and Reminders at `date`, or nil
    /// while nothing is held: the same state and Quiet Now that Settings' row reads (#499).
    func quietHoursHoldingDetail(at date: Date) -> LocalizedStringResource? {
        QuietHoursWording(calendar: .autoupdatingCurrent)
            .holdingBannerDetail(quietHoursState(at: date), quietNowSince: quietHours.quietNowSince)
    }

    /// Settings' Send a Test Nudge (ticket 30): one ordinary notification a few seconds away. It is
    /// no reminder's, so the engine and the store know nothing of it.
    func sendTestNudge() async {
        await notifications.sendTestNudge()
    }

    /// Settings' Delete All Data (ticket 30, 214): the store, sharing, the Default Pace, the Default
    /// Alarm Sound, the Reminders and Tags tabs' sorts and the quiet hours schedules and Quiet Now,
    /// then the engine, then everything the adapters hold, including the test nudge and the nudges already
    /// in Notification Center. Not through `perform`: the store goes first and a store that turns
    /// the delete down stops it, so the reminders and their nudges stay as they were. A disk failure is likelier than a failed
    /// cancel, and a nudge left pending for deleted data is cancelled by the next App opened, which
    /// plans from nothing. Every ring stops, with no reminder left for Stop or Open to act on. Before
    /// the store has been read there is nothing to delete.
    func deleteAllData() async throws {
        guard case .ready = launchState, let store else { return }
        try store.deleteAllData()
        // Sharing goes after the reminders, so one that fails leaves a connection the person can
        // delete again; the rest of the delete still happens and the failure is thrown last.
        let sharingFailure = deleteSharing()
        saveError = nil
        withMutation(keyPath: \.defaultPace) { settingsRecords.defaultPace.clear() }
        withMutation(keyPath: \.defaultAlarmSound) { settingsRecords.defaultAlarmSound.clear() }
        withMutation(keyPath: \.remindersSort) { settingsRecords.remindersSort.clear() }
        withMutation(keyPath: \.tagsSort) { settingsRecords.tagsSort.clear() }
        withMutation(keyPath: \.quietHours) { settingsRecords.quietHours.clear() }
        // A new engine, not emptied lists: the old one keeps a key for every history it held, and
        // its alarm-limit records. Its empty plan still reaches the adapters.
        var empty = makeEngine(permissions: permissions)
        empty.update(reminders: [])
        engine = empty
        alarms.stopEveryRing()
        await waitUntilApplied()
        await notifications.cancelAll()
        if let sharingFailure { throw sharingFailure }
    }

    /// Delete All Data's sharing step: disconnects everyone and turns Sharing off (#388), with the
    /// received reminders already gone. `nil` when it worked or there is no sharing, else why not,
    /// and then Sharing stays on.
    private func deleteSharing() -> (any Error)? {
        do { try disconnectEveryoneAndTurnSharingOff(); return nil } catch { return error }
    }

    /// Returns once both adapters have applied every plan handed to them so far, including the
    /// plan a permission change started.
    func waitUntilApplied() async {
        await permissionsRefresh?.value
        await alarms.waitUntilApplied()
        await notifications.waitUntilApplied()
        await sharing?.waitUntilApplied()
        await pro.waitUntilStarted()
    }

    /// The latest re-read of the permissions, from App opened or an adapter's report.
    private var permissionsRefresh: Task<Void, Never>?

    /// Reads both adapters' permissions again and hands them to the engine, which re-plans if
    /// they changed. Each read waits for the one before, so reads that overlap can't finish out
    /// of order and put older states back. Each waits for launch too, so a change reported
    /// while the store is read isn't dropped.
    private func refreshPermissions() {
        let previous = permissionsRefresh
        permissionsRefresh = Task {
            await previous?.value
            await launch()
            let permissions = await currentPermissions()
            self.permissions = permissions
            perform { $0.update(permissions: permissions) }
        }
    }

    /// The two adapters between them set every field, so the states they start from don't matter.
    private func currentPermissions() async -> PermissionStates {
        await notifications.permissions(updating: alarms.permissions(updating: PermissionStates()))
    }

    /// Runs an event on the engine, then saves what it holds. Before launch has read the store,
    /// or when it couldn't, the event is dropped: there's nothing loaded for it to act on.
    /// `storeChange` is the store's own half of an event that has one (ticket 17), run before the save.
    /// An event the engine turns down throws its error, and nothing is saved.
    private func perform<Failure: Error>(
        _ event: (inout Engine) throws(Failure) -> Void,
        storeChange: ((ReminderStore) throws -> Void)? = nil
    ) throws(Failure) {
        guard case .ready = launchState, store != nil else { return }
        try event(&engine)
        save(storeChange: storeChange)
        // Whatever the event did to a received copy, its sender hears of (ticket 206).
        sharing?.statusReporter.report()
    }

    /// Saves what the engine holds, after the event's own store change, if any. Returns whether
    /// the store took it.
    @discardableResult
    private func save(storeChange: ((ReminderStore) throws -> Void)? = nil) -> Bool {
        guard let store else { return false }
        do {
            try storeChange?(store)
            try store.save(StoredData(reminders: engine.reminders, tags: engine.tags, histories: engine.histories))
            saveError = nil
            return true
        } catch {
            Self.logger.error("The store turned a save down: \(error, privacy: .public)")
            saveError = error
            return false
        }
    }
}

extension AppModel: ReceivedReminders {
    func copy(of sendersReminderID: Reminder.ID, through connectionID: UUID) throws -> Reminder? {
        guard case .ready = launchState, store != nil else { throw RemindersNotLoaded() }
        return engine.reminders.first { $0.receivedThrough == connectionID && $0.sendersReminderID == sendersReminderID }
    }

    /// Saved before the engine has it, so a store that won't keep it leaves nothing planned. Its
    /// creation date is now, as the engine's add stamps one.
    func keep(_ copy: Reminder) throws {
        guard case .ready = launchState, let store else { throw RemindersNotLoaded() }
        var added = copy
        added.createdAt = clock.now
        try store.save(StoredData(reminders: engine.reminders + [added], tags: engine.tags, histories: engine.histories))
        saveError = nil
        engine.update(reminders: engine.reminders + [added])
        // Anything the plan wrote, such as a history for an occurrence that opened on arrival.
        save()
        postArrival(of: added)
    }

    /// The sender's revision of a copy held (ticket 204): the engine applies it, passing the lock, and
    /// plans from the new values; a ringing alarm of a due time it moved stops, as Pause stops it.
    /// Returns what changed: nothing for a revision that isn't newer or changes nothing. A change
    /// posts a notification saying what, in place of the copy's last one. Throws if the reminders
    /// haven't been read.
    func applySendersRevision(_ revised: Reminder) throws -> [ReceivedChange] {
        guard case .ready = launchState, store != nil else { throw RemindersNotLoaded() }
        var changes: [ReceivedChange] = []
        perform { engine in
            let dueTimes = engine.dueTimesAnAlarmMayBeRinging(for: revised.id)
            changes = engine.applySendersRevision(revised)
            if changes.contains(where: \.movesNudging) {
                alarms.stopRinging(of: revised.id, dueAt: dueTimes)
            }
        }
        if !changes.isEmpty { postChange(of: revised.id, changes) }
        return changes
    }

    func everyReceived() throws -> [Reminder] {
        guard case .ready = launchState, store != nil else { throw RemindersNotLoaded() }
        return engine.reminders.filter(\.isReceived)
    }

    /// Disconnect's Remove, through every connection anything was received through.
    func removeEveryReceived() {
        endReceiving(through: Set(engine.reminders.compactMap(\.receivedThrough)), choosing: .remove)
    }

    /// The copies the sender may be told about (ticket 206): every received reminder but a Canceled
    /// one, each with the engine's status report of it.
    func statusReports() -> [(copy: Reminder, report: StatusReport)] {
        engine.reminders.filter { $0.isReceived && !$0.isCanceled }.compactMap { copy in
            engine.statusReport(of: copy.id).map { (copy, $0) }
        }
    }

    /// The sender's Delete of a copy held (ticket 205): the engine cancels it, so nothing is planned
    /// and a ringing alarm stops as Pause stops it. The copy's banners already in Notification Center
    /// stay, as Pause and a sender's change leave them (#204's phone check). The copy stays, with its
    /// tags and change note, until the person removes it. Throws if the reminders haven't been read.
    func cancel(_ copyID: Reminder.ID) throws {
        guard case .ready = launchState, store != nil else { throw RemindersNotLoaded() }
        perform { engine in
            let dueTimes = engine.dueTimesAnAlarmMayBeRinging(for: copyID)
            engine.cancel(copyID)
            if engine.reminders.contains(where: { $0.id == copyID && $0.isCanceled }) {
                alarms.stopRinging(of: copyID, dueAt: dueTimes)
            }
        }
    }

    /// The notification of a sender's change (ticket 204): the reminder's title, then "<name> changed
    /// this: <what changed>". It takes the place of the copy's arrival or last change in Notification
    /// Center, which share an identifier.
    private func postChange(of reminderID: Reminder.ID, _ changes: [ReceivedChange]) {
        guard let copy = engine.reminders.first(where: { $0.id == reminderID }), let name = senders.name(of: copy) else { return }
        let words = ChangeNoteText(ReceivedChangeNote(changes: changes, at: clock.now), dueTime: copy.dueTime, engine: engine)
        notifications.postArrival(of: copy.id, title: copy.title, body: words.notificationBody(from: name))
    }

    /// The arrival notification (ticket 200): the title, then who sent it and its strength in
    /// words, "From Alex Morgan · Firm: rings as an alarm from nudge 4".
    private func postArrival(of copy: Reminder) {
        guard let from = senders.label(of: copy) else { return }
        let strength = StrengthLine(of: copy, in: engine)
        // String needed: notification, whose body is a String.
        let body = String(localized: "\(from) · \(strength.text)", comment: "Body of the notification that a reminder someone sent has arrived. 1: who sent it, such as \"From Alex Morgan\". 2: its strength in words, such as \"Firm: rings as an alarm from nudge 4\".")
        notifications.postArrival(of: copy.id, title: copy.title, body: body)
    }
}

extension AppModel: SenderNoticePosting {
    func postSenderNotice(_ notice: SenderNotice) {
        notifications.postSenderNotice(notice)
    }
}

extension AppModel: ProOwning {}

extension AppModel {
    static let logger = Logger(subsystem: "com.newrealityinteractive.nudgeinator", category: "AppModel")
}

extension AppModel: NotificationAdapterEvents, AlarmAdapterEvents {
    /// Done from a notification: the same path as Done in the app, but it closes the occurrence
    /// only if the nudge was its own (ticket 18), not a banner left from an earlier one.
    /// It launches first if it has to (the action launches the app in the background), and
    /// returns once the Done is saved and applied, for the response handler to wait on.
    /// Before the first unlock the store can't be read, so the Done is queued instead (ticket 32).
    func markDone(_ nudge: DeliveredNudge) async {
        await launch()
        if case .storeUnreadable = launchState {
            await queueDone(nudge)
            return
        }
        let open = engine.openOccurrence(for: nudge.reminderID)
        performDone(of: nudge.reminderID) { $0.markDone(nudge.reminderID, nudgeFiredAt: nudge.fireTime) }
        // A Done the engine ignores applies no plan, yet the icon may be stale from occurrences
        // that came due or Missed while the app was suspended. The app is awake, so it sets the
        // live count.
        if engine.openOccurrence(for: nudge.reminderID) == open {
            replan()
        }
        await waitUntilApplied()
    }

    /// Writes the Done to the queue, to be merged once the store opens, and stops its occurrence's
    /// nudges by their identifiers, since there are no reminders to plan from. A Done that can't
    /// be written leaves the nudges to come, so what's pending still matches the store.
    private func queueDone(_ nudge: DeliveredNudge) async {
        do {
            try doneQueue.add(QueuedDone(reminderID: nudge.reminderID, dueTime: nudge.dueTime, doneAt: clock.now))
        } catch {
            Self.logger.error("A Done couldn't be queued: \(error, privacy: .public)")
            return
        }
        await notifications.cancelNudges(of: nudge.reminderID, dueAt: nudge.dueTime)
        await alarms.cancelNudges(of: nudge.reminderID, dueAt: nudge.dueTime)
        alarms.stopRinging(of: nudge.reminderID, dueAt: [nudge.dueTime])
        await alarms.waitUntilApplied()
    }

    /// The plan the engine hands back reaches both adapters, with that nudge as a notification.
    func markAlarmLimitReached(_ reminderID: Reminder.ID, firingAt fireTime: Date) {
        perform { $0.markAlarmLimitReached(reminderID, firingAt: fireTime) }
    }

    /// Both adapters report through this one: a refusal usually means a permission was taken
    /// away, which the app hears of no other way for notifications.
    func schedulingFailed(_ error: any Error) {
        refreshPermissions()
    }

    func alarmAuthorizationChanged() {
        refreshPermissions()
    }

    /// A nudge arrived with the app in front: the plan built when its occurrence was still to come
    /// counted it out, so a fresh one sets the Icon badge to match the Now badge.
    func notificationPresented() {
        replan()
    }

    /// A tap on a notification (#578): the reminder it's about, once the store is read, as the
    /// alarm's Open does when it launches the app. Unlike Open, a reminder the app no longer holds
    /// (deleted or removed since) leaves the app as it was, with no "not found" page. A canceled
    /// received reminder is still held, so its details open (Q59).
    func open(_ tap: NotificationTap) async {
        await launchTryingAnUnreadStoreAgain()
        switch tap {
        case .reminder(let id):
            guard engine.reminders.contains(where: { $0.id == id }) else { return }
            showReminder(id)
        case .sentReminder(let id):
            guard sharing?.holdsSentReminder(id) == true else { return }
            route = .sentReminderDetails(id)
        }
    }
}
