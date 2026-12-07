import Foundation
import UserNotifications
import NudgeEngine
import os

/// What the notification adapter reports to the app model, which owns the engine (ticket 21).
@MainActor
protocol NotificationAdapterEvents: AnyObject {
    /// The person chose Done on a nudge's notification. Send it on with
    /// `Engine.markDone(_:nudgeFiredAt:)`, which ignores a banner left from an earlier occurrence.
    /// Return only once it is saved and applied: the response handler waits for it, and Apple
    /// says its return tells the system "you are done processing the user's response", after
    /// which an app the action launched in the background can be suspended.
    func markDone(_ nudge: DeliveredNudge) async
    /// The center turned a request down. `notificationsNotAllowed` means the person turned
    /// notifications off, so read `permissions(updating:)` again and hand them to the engine.
    func schedulingFailed(_ error: any Error)
    /// A notification arrived with the app in front. Its occurrence may have just come due, after
    /// the last plan counted, so re-plan for the Icon badge's live count.
    func notificationPresented()
    /// The person tapped a notification about a reminder (#578): open it.
    func open(_ tap: NotificationTap) async
}

/// The reminder a tapped notification is about (#578).
enum NotificationTap: Equatable, Sendable {
    /// A nudge's reminder, or a received reminder whose arrival it was.
    case reminder(Reminder.ID)
    /// The sent reminder a Sender notice is about.
    case sentReminder(Reminder.ID)
}

/// The nudge a delivered notification was for, as its request's `userInfo` carries it.
struct DeliveredNudge: Equatable, Sendable {
    var reminderID: Reminder.ID
    /// The due time of the occurrence it nudged about, which names that occurrence when the store
    /// can't be read (ticket 32).
    var dueTime: Date
    var fireTime: Date
}

/// Applies the plan's notification items through the user notification center.
///
/// `@MainActor`, with a main-actor conformance to `SchedulerAdapter`, because the app model that
/// owns the engine is `@MainActor`: the engine holding this adapter stays on the main actor.
@MainActor
final class NotificationAdapter: @MainActor SchedulerAdapter {
    /// How many requests may be pending, the adapter's and any others. Apple documents that the
    /// system keeps "the soonest-firing 64 notifications ... and discards the rest", but only on
    /// the deprecated `UILocalNotification` page, so a device check confirms it (ticket 18). The
    /// rest wait for the next apply; the app refills on foreground (ticket 21).
    static let pendingLimit = 64
    static let categoryIdentifier = "nudge"
    nonisolated static let doneActionIdentifier = "done"
    /// Marks the adapter's own requests, so a plan never removes one it didn't make, such as
    /// Settings' Send a Test Nudge (ticket 30).
    private static let identifierPrefix = "nudge."
    nonisolated static let testNudgeIdentifier = "test-nudge"
    /// What a received reminder's arrival notification's identifier starts with, before the
    /// reminder's ID (ticket 200). Not `nudge.`, so no plan removes it.
    nonisolated static let arrivalPrefix = "arrival."
    /// What a Sender notice's identifier starts with (ticket 208): a copy Done, removed or
    /// Missed. Not `nudge.`, so no plan removes it.
    nonisolated static let senderNoticePrefix = "sent."
    /// Whether the identifier is an arrival or a Sender notice, which change no count.
    nonisolated static func isNotice(_ identifier: String) -> Bool {
        identifier.hasPrefix(arrivalPrefix) || identifier.hasPrefix(senderNoticePrefix)
    }
    /// Long enough to lock the phone or leave the app and see how a nudge looks there.
    static let testNudgeDelay: TimeInterval = 5
    /// Where a request keeps its nudge, so Done needn't parse the identifier.
    nonisolated private static let reminderIDKey = "reminderID"
    /// Seconds since 2001, `Date`'s own value, so the fire time comes back exactly. Seconds since
    /// 1970 lose a fraction of a second on the way, and the engine then read the Done as one for
    /// an earlier occurrence and ignored it (ticket 21's device check).
    nonisolated private static let fireTimeKey = "fireTime"
    /// Seconds since 2001, like the fire time.
    nonisolated private static let dueTimeKey = "dueTime"
    /// The sent reminder a Sender notice is about (#578), in its `userInfo` as a nudge's reminder is,
    /// so a tap doesn't depend on how the notice's key is made.
    nonisolated private static let sentReminderIDKey = "sentReminderID"

    private let center: any UserNotificationCenter
    private let clock: any EngineClock
    /// The latest apply. The center's calls are async but `apply(_:)` isn't, so each apply runs in
    /// a task that waits for the one before, and plans reach the center in the order given.
    private var applying: Task<Void, Never>?
    /// Kept here because the center holds its delegate weakly.
    private var responder: NotificationResponder?
    /// Dones that came before anyone listened: the Done action can launch the app in the
    /// background, and the response may beat the app model's setup.
    private var unreportedDones: [DeliveredNudge] = []
    /// A tap that came before anyone listened (#578): a tap launches the app, and the response may
    /// beat the app model's setup. Only the latest matters, since each opens a screen.
    private var unreportedTap: NotificationTap?

    /// The current count of the last plan handed to `apply(_:)`, which the Icon badge shows once
    /// that plan is applied. `nil` before the first.
    private(set) var plannedBadgeCount: Int?

    weak var events: (any NotificationAdapterEvents)? {
        didSet { Task { await reportDones(); await reportTap() } }
    }

    init(center: any UserNotificationCenter, clock: any EngineClock) {
        self.center = center
        self.clock = clock
        // Empty options: .foreground would open the app and .authenticationRequired would need an
        // unlocked phone, and Done should run from the Lock Screen. One action, since the system
        // shows only two when space is short.
        // String needed: notification action, whose title is a String.
        let done = UNNotificationAction(identifier: Self.doneActionIdentifier, title: String(localized: "Done", comment: "Notification action: marks the reminder Done and stops its nudges."), options: [])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.categoryIdentifier, actions: [done], intentIdentifiers: []),
        ])
        let responder = NotificationResponder(adapter: self)
        self.responder = responder
        center.setDelegate(responder)
    }

    /// The nudge a request's `userInfo` carries. Nonisolated so the delegate can read it before
    /// hopping to the main actor: `userInfo` isn't `Sendable`, a `DeliveredNudge` is.
    nonisolated static func deliveredNudge(in userInfo: [AnyHashable: Any]) -> DeliveredNudge? {
        guard let text = userInfo[reminderIDKey] as? String,
              let reminderID = UUID(uuidString: text),
              let dueSeconds = userInfo[dueTimeKey] as? TimeInterval,
              let fireSeconds = userInfo[fireTimeKey] as? TimeInterval
        else { return nil }
        return DeliveredNudge(
            reminderID: reminderID,
            dueTime: Date(timeIntervalSinceReferenceDate: dueSeconds),
            fireTime: Date(timeIntervalSinceReferenceDate: fireSeconds)
        )
    }

    func apply(_ plan: SchedulePlan) {
        plannedBadgeCount = plan.currentBadgeCount
        let previous = applying
        applying = Task {
            await previous?.value
            let allPending = await center.pendingNotificationRequests()
            let pending = allPending.filter { Self.isNudge($0.identifier) }
            // Others count toward the system's limit too, so they take places from the plan.
            let room = max(0, Self.pendingLimit - (allPending.count - pending.count))
            // One reading of the clock, after the wait above, for the filter and the triggers: an
            // interval trigger raises an exception for an interval that isn't above zero.
            let now = clock.now
            let wanted = plan.items
                .filter { $0.deliveryKind != .alarm && $0.fireTime > now }
                .sorted { ($0.fireTime, $0.reminderID.uuidString) < ($1.fireTime, $1.reminderID.uuidString) }
                .prefix(room)
                .map { request(for: $0, now: now) }
            let wantedIdentifiers = Set(wanted.map(\.identifier))
            let stale = pending.map(\.identifier).filter { !wantedIdentifiers.contains($0) }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            // The identifier fixes the reminder and fire time, but a title Edit or a permission
            // change alters the content, and adding under the same identifier replaces it.
            let pendingByIdentifier = Dictionary(pending.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
            // The rest are still tried, but one report per plan: a refusal such as
            // `notificationsNotAllowed` would otherwise come once for each of 64 requests.
            var firstError: (any Error)?
            for request in wanted where !Self.hasSameContent(request, pendingByIdentifier[request.identifier]) {
                do {
                    try await center.add(request)
                } catch {
                    firstError = firstError ?? error
                }
            }
            if let firstError {
                events?.schedulingFailed(firstError)
            }
            // In this task, so `waitUntilApplied()` waits for it: a Done chosen on a locked phone
            // wakes the app only until its response handler returns.
            do {
                try await center.setBadgeCount(plan.currentBadgeCount)
            } catch {
                Self.logger.error("The icon badge wasn't set: \(error, privacy: .public)")
            }
        }
    }

    /// `states` with the notifications, Time Sensitive and badges fields read from the center.
    /// Alarms are the alarm adapter's (ticket 19). Read at launch and on every foreground: the
    /// person can turn Time Sensitive or Badges off in iOS Settings at any time.
    func permissions(updating states: PermissionStates) async -> PermissionStates {
        let settings = await center.notificationSettings()
        var states = states
        switch settings.authorizationStatus {
        case .denied:
            states.notifications = .denied
        // Not determined plans as allowed (see `NotificationPermission`). Provisional and
        // ephemeral both let the app schedule.
        case .notDetermined, .authorized, .provisional, .ephemeral:
            states.notifications = .allowed
        @unknown default:
            states.notifications = .allowed
        }
        switch (settings.authorizationStatus, settings.timeSensitiveSetting) {
        // Before the prompt the setting means nothing yet, so it reads as a fresh install's.
        case (.notDetermined, _), (_, .enabled):
            states.timeSensitive = .on
        default:
            states.timeSensitive = .off
        }
        // From the badge setting, never from the prompt's answer, which says only that some
        // option was granted (spec #80, decision 5). Apple ("Asking permission to use
        // notifications") gives a provisional app no badges.
        switch (settings.authorizationStatus, settings.badgeSetting) {
        case (.notDetermined, _):
            states.badges = .notDetermined
        case (.denied, _), (.provisional, _):
            states.badges = .denied
        case (_, .enabled):
            states.badges = .allowed
        // Allowed by a prompt that didn't ask for badges: an install upgraded from 1.1.0, until
        // the app asks again (#89). Off would point at a switch that isn't there.
        case (_, .notSupported):
            states.badges = .notDetermined
        // `.disabled`, and any setting a later iOS adds.
        default:
            states.badges = .denied
        }
        return states
    }

    /// Settings' Send a Test Nudge (ticket 30): one ordinary notification, no reminder's, so the
    /// person sees how a nudge arrives. It has no `nudge.` prefix, so no plan removes it, and it
    /// offers Done like a nudge; its Done names no reminder, so the system just clears it. A
    /// refusal is reported like any other.
    func sendTestNudge() async {
        let content = UNMutableNotificationContent()
        // String needed: notification, whose title and body are Strings.
        content.title = String(localized: "Test nudge", comment: "Title of the notification that Settings' Send a Test Nudge sends.")
        // String needed: notification, whose title and body are Strings.
        content.body = String(localized: "Nudges will look like this.", comment: "Body of the notification that Settings' Send a Test Nudge sends.")
        content.interruptionLevel = .active
        content.categoryIdentifier = Self.categoryIdentifier
        let request = UNNotificationRequest(
            identifier: Self.testNudgeIdentifier,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: Self.testNudgeDelay, repeats: false)
        )
        do {
            try await center.add(request)
        } catch {
            events?.schedulingFailed(error)
        }
    }

    /// A received reminder arrived (ticket 200): one notification now, with its title and `body`,
    /// which names the sender and the strength. It has no Done, since it isn't a nudge, and leaves
    /// the badge alone. A refusal is reported like any other. Joins the same chain as the plans, so
    /// `waitUntilApplied()` waits for it.
    func postArrival(of reminderID: Reminder.ID, title: String, body: String) {
        postNotice(identifier: Self.arrivalPrefix + reminderID.uuidString, title: title, body: body)
    }

    /// The notice to the sender that a copy they sent is Done, removed or Missed (ticket 208): the
    /// reminder's title and what happened, shown at once. Its key names the event, so the same one
    /// delivered again replaces its banner. Posted like an arrival.
    func postSenderNotice(_ notice: SenderNotice) {
        postNotice(
            identifier: Self.senderNoticePrefix + notice.key, title: notice.title, body: notice.body,
            userInfo: [Self.sentReminderIDKey: notice.sentReminderID.uuidString]
        )
    }

    /// One active notification, shown at once, that isn't a nudge.
    private func postNotice(identifier: String, title: String, body: String, userInfo: [String: String] = [:]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = userInfo
        content.interruptionLevel = .active
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        let previous = applying
        applying = Task {
            await previous?.value
            do {
                try await center.add(request)
            } catch {
                events?.schedulingFailed(error)
            }
        }
    }

    /// Delete All Data (ticket 30): every pending request, the test nudge too, and every nudge
    /// already in Notification Center. After the plans handed over so far, so none lands later.
    func cancelAll() async {
        let previous = applying
        let cancelling = Task {
            await previous?.value
            center.removeAllPendingNotificationRequests()
            center.removeAllDeliveredNotifications()
        }
        applying = cancelling
        await cancelling.value
    }

    /// Delete (#156): takes the reminder's nudges already in Notification Center out, so none is
    /// left for a reminder that no longer exists, and a received reminder's arrival (ticket 200).
    /// Matched by identifier prefix, so another reminder's notifications, the test nudge and other
    /// apps' stay. Not part of a plan, which can't tell a deleted reminder from a finished
    /// occurrence: Done leaves its banners. Joins the same chain as the plans, so
    /// `waitUntilApplied()` waits for it.
    func removeDeliveredNotifications(of reminderID: Reminder.ID) {
        let previous = applying
        applying = Task {
            await previous?.value
            let prefix = Self.reminderPrefix(of: reminderID)
            let arrival = Self.arrivalPrefix + reminderID.uuidString
            let identifiers = await center.deliveredNotificationIdentifiers().filter { $0.hasPrefix(prefix) || $0 == arrival }
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
        }
    }

    /// Removes the pending nudges of the reminder's occurrence due at `dueTime`, for a Done chosen
    /// while the store can't be read (ticket 32): the identifiers name the occurrence, so no plan
    /// is needed. The next occurrence's nudges stay. After the plans handed over so far.
    func cancelNudges(of reminderID: Reminder.ID, dueAt dueTime: Date) async {
        let previous = applying
        let cancelling = Task {
            await previous?.value
            let prefix = Self.occurrencePrefix(of: reminderID, dueAt: dueTime)
            let identifiers = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: identifiers)
        }
        applying = cancelling
        await cancelling.value
    }

    /// Shows the notification prompt, when onboarding asks (ticket 31). Returns whether the
    /// person allowed notifications.
    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: Self.authorizationOptions)
    }

    /// Badges for the Icon badge. Not .timeSensitive, which is deprecated: the entitlement and
    /// each request's interruption level make a nudge Time Sensitive, so it isn't part of the
    /// prompt.
    private static let authorizationOptions: UNAuthorizationOptions = [.alert, .sound, .badge]

    /// Asks again, with badges, for an install upgraded from 1.1.0, whose answer to the prompt
    /// predates `.badge`: iOS shows no prompt and turns badges on (#89, device experiment #82).
    /// Only when notifications are authorized and the badge setting is `notSupported`. Not
    /// determined would show the prompt before onboarding; `disabled` is the person's choice.
    func requestBadgesIfMissing() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized, settings.badgeSetting == .notSupported else { return }
        do {
            _ = try await center.requestAuthorization(options: Self.authorizationOptions)
        } catch {
            Self.logger.error("The request for badges failed: \(error, privacy: .public)")
        }
    }

    /// The person's response to a delivered notification, from the center's delegate: Done, or a
    /// tap on the notification itself (#578). A Done returns once `events` has handled it, or
    /// straight away if no one is listening yet. A tap returns once it's recorded, since it needs
    /// no save and the system waits on the delegate's handler (Q62): `events` opens it after,
    /// once it's set.
    func handleResponse(actionIdentifier: String, nudge: DeliveredNudge?, tap: NotificationTap? = nil) async {
        if actionIdentifier == Self.doneActionIdentifier, let nudge {
            unreportedDones.append(nudge)
            await reportDones()
        } else if actionIdentifier == UNNotificationDefaultActionIdentifier, let tap {
            unreportedTap = tap
            Task { await reportTap() }
        }
    }

    /// The reminder a delivered notification is about, or `nil` for one that names none, such as
    /// the test nudge. A nudge and a Sender notice carry theirs in their `userInfo`; an arrival's
    /// identifier ends in the received reminder's ID. A Sender notice 1.7.0 posted has no key, so
    /// its identifier gives the sent reminder's ID, the first part of its key (#592). Nonisolated,
    /// as `deliveredNudge(in:)` is.
    nonisolated static func tap(identifier: String, userInfo: [AnyHashable: Any]) -> NotificationTap? {
        if let nudge = deliveredNudge(in: userInfo) {
            return .reminder(nudge.reminderID)
        }
        if identifier.hasPrefix(arrivalPrefix) {
            return UUID(uuidString: String(identifier.dropFirst(arrivalPrefix.count))).map { .reminder($0) }
        }
        if let text = userInfo[sentReminderIDKey] as? String {
            return UUID(uuidString: text).map { .sentReminder($0) }
        }
        if identifier.hasPrefix(senderNoticePrefix),
           let id = identifier.dropFirst(senderNoticePrefix.count).split(separator: ".").first {
            return UUID(uuidString: String(id)).map { .sentReminder($0) }
        }
        return nil
    }

    /// A notification arrived with the app in front, from the center's delegate.
    func handlePresentation() {
        events?.notificationPresented()
    }

    /// Returns once every plan handed to `apply(_:)` so far has reached the center.
    func waitUntilApplied() async {
        await applying?.value
    }

    private func reportTap() async {
        guard let events, let tap = unreportedTap else { return }
        unreportedTap = nil
        await events.open(tap)
    }

    private func reportDones() async {
        guard let events else { return }
        // Taken before the first wait, so a second call meanwhile doesn't report them again.
        let dones = unreportedDones
        unreportedDones.removeAll()
        for done in dones {
            await events.markDone(done)
        }
    }

    private func request(for item: SchedulePlan.Item, now: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        content.interruptionLevel = item.deliveryKind == .timeSensitiveNotification ? .timeSensitive : .active
        content.categoryIdentifier = Self.categoryIdentifier
        // The system applies it on arrival, even with the app closed. The engine predicted it.
        content.badge = NSNumber(value: item.predictedBadgeCount)
        content.userInfo = [
            Self.reminderIDKey: item.reminderID.uuidString,
            Self.dueTimeKey: item.dueTime.timeIntervalSinceReferenceDate,
            Self.fireTimeKey: item.fireTime.timeIntervalSinceReferenceDate,
        ]
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: item.fireTime.timeIntervalSince(now),
            repeats: false
        )
        return UNNotificationRequest(identifier: Self.identifier(for: item), content: content, trigger: trigger)
    }

    /// The fire time, not the nudge number, names the nudge: a plan can hold two ladders for one
    /// reminder (ticket 15). Milliseconds, so two nudges can't share an identifier. The occurrence's
    /// due time comes first, so its nudges share a prefix (ticket 32).
    static func identifier(for item: SchedulePlan.Item) -> String {
        "\(occurrencePrefix(of: item.reminderID, dueAt: item.dueTime))\(milliseconds(of: item.fireTime))"
    }

    /// What every identifier of the occurrence's nudges starts with.
    private static func occurrencePrefix(of reminderID: Reminder.ID, dueAt dueTime: Date) -> String {
        "\(reminderPrefix(of: reminderID))\(milliseconds(of: dueTime))."
    }

    /// What every identifier of the reminder's nudges, of any occurrence, starts with.
    private static func reminderPrefix(of reminderID: Reminder.ID) -> String {
        "\(identifierPrefix)\(reminderID.uuidString)."
    }

    private static func milliseconds(of date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    private static func hasSameContent(_ request: UNNotificationRequest, _ pending: UNNotificationRequest?) -> Bool {
        guard let pending else { return false }
        return request.content.title == pending.content.title
            && request.content.body == pending.content.body
            && request.content.interruptionLevel == pending.content.interruptionLevel
            && request.content.badge == pending.content.badge
    }

    private static func isNudge(_ identifier: String) -> Bool {
        identifier.hasPrefix(identifierPrefix)
    }
}

extension NotificationAdapter {
    static let logger = Logger(subsystem: "com.newrealityinteractive.nudgeinator", category: "NotificationAdapter")
}

/// The center's delegate. Apple: it must be set before the app finishes launching, and without
/// `didReceive` "your app never responds to custom actions". Not the adapter itself, because the
/// center may call it off the main actor; `Sendable` since its one property is a `weak let` to a
/// main-actor class.
///
/// The completion-handler forms, each calling its handler from the main actor. With the async
/// forms the handler ran on whatever thread the method returned on, and on the iPhone a nudge
/// arriving with the app in front crashed it: "Call must be made on main thread", inside UIKit
/// (ticket 21's device check). Apple's docs don't say which thread the handler needs. The async
/// forms can't be made `@MainActor` instead: the center's arguments aren't `Sendable`.
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate, Sendable {
    weak let adapter: NotificationAdapter?

    init(adapter: NotificationAdapter) {
        self.adapter = adapter
    }

    /// The handler is called only once a Done is saved and applied, and a tap recorded: Apple says
    /// it tells the system "you are done", and the app may be suspended after it.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void
    ) {
        // Read here: `userInfo` isn't `Sendable`, these are.
        let actionIdentifier = response.actionIdentifier
        let request = response.notification.request
        let nudge = NotificationAdapter.deliveredNudge(in: request.content.userInfo)
        let tap = NotificationAdapter.tap(identifier: request.identifier, userInfo: request.content.userInfo)
        Task { @MainActor [adapter] in
            await adapter?.handleResponse(actionIdentifier: actionIdentifier, nudge: nudge, tap: tap)
            completionHandler()
        }
    }

    /// Without this, a nudge that fires while the app is open isn't shown at all. No `.badge`: the
    /// model re-plans instead, so the icon gets the live count. A received reminder's arrival
    /// (ticket 200) and a notice to the sender (ticket 208) change no count, so they are shown
    /// with no re-plan.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void
    ) {
        let isNotice = NotificationAdapter.isNotice(notification.request.identifier)
        Task { @MainActor [adapter] in
            if !isNotice { adapter?.handlePresentation() }
            completionHandler([.banner, .list, .sound])
        }
    }
}
