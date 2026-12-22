# #671 Research: sharing the reminders between the iPhone app and a Watch app

Researched 2026-12-22 for Apple Watch spec #343 (1.8.0). Sources are Apple's developer documentation, WWDC transcripts
(read through apple-rag-mcp) and this repo. Nothing here changes code, `project.yml` or a target. Statements marked
(reasoning) are my inference from the cited sources, not something Apple states. Anything the docs don't settle is marked
**DEVICE CHECK** (needs a paired iPhone and Apple Watch).

## Question

If 1.8.0 ships a Pro watchOS app (forwarded system notifications stay free): how does a dependent Watch app get the
reminders it shows, how does a Done or Stop on the wrist reach the iPhone (including when the iPhone is out of reach),
what existing code can the Watch use, who owns the data, and does the privacy policy stay true?

## Short answer

**Move the data with WatchConnectivity, and keep the iPhone the only owner.**

- **iPhone to Watch:** the iPhone app sends a read-only snapshot of the open (Nudging) reminders with
  `updateApplicationContext` after every change. Latest wins, and Apple says it "may" be called when the counterpart
  isn't reachable.
- **Watch to iPhone:** a Done on the wrist is sent with `transferUserInfo` (queued, in order, "ensure that it's
  delivered"), with an optional `sendMessage` fast path when the iPhone is reachable. The iPhone applies it with the
  engine's existing `markDone(_:occurrenceDueAt:doneAt:)`, which already ignores a late or repeated Done.
- **While the iPhone can't be reached,** the Done waits in the Watch's outbound queue. The phone's alarm and
  notifications go on as scheduled, because only the iPhone's code cancels them. The Watch shows the Done as
  "waiting for iPhone", never as finished.
- **Reuse:** `NudgeEngine` (pure Swift) can be compiled for watchOS. `NudgeShared`, the AlarmKit adapter, the store, the
  notification adapter and the Open/Refresh intents stay on the iPhone; AlarmKit is not on watchOS.
- **Privacy policy:** it has no "no network connections" sentence, but it says reminders "do not sync to other devices"
  and "stay on your iPhone". Both become false once a Watch app holds them, so the policy needs a short Watch
  paragraph. WatchConnectivity adds no server, so "no server, nothing collected" stays true.

## 1. How the data moves

### Docs confirm

- **Reminders to the Watch.** `updateApplicationContext` "replaces the previous dictionary", "the system sends context
  data when the opportunity arises, with the goal of having the data ready to use by the time the counterpart wakes up",
  and "You may call this method when the counterpart is not currently reachable"
  ([updateApplicationContext](https://developer.apple.com/documentation/watchconnectivity/wcsession/updateapplicationcontext(_:))).
  The counterpart can also read `receivedApplicationContext` on launch (same page).
- **Done to the iPhone.** `transferUserInfo`: "Call this method when you want to send a dictionary of data to the
  counterpart and ensure that it's delivered. Dictionaries ... are queued on the other device and delivered in the order
  in which they were sent. After a transfer begins, the transfer operation continues even if the app is suspended"
  ([transferUserInfo](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferuserinfo(_:))).
  The queue can be inspected and cancelled with `outstandingUserInfoTransfers`
  ([source](https://developer.apple.com/documentation/watchconnectivity/wcsession/outstandinguserinfotransfers)).
- **`sendMessage` needs both sides reachable.** "The `isReachable` property must currently be `true` for these methods to
  succeed" ([WCSession](https://developer.apple.com/documentation/watchconnectivity/wcsession)); with an unreachable
  counterpart "the `errorHandler` block is executed"
  ([sendMessage](https://developer.apple.com/documentation/watchconnectivity/wcsession/sendmessage(_:replyhandler:errorhandler:))).
  Calling it from the Watch app "wakes up the corresponding iOS app in the background"; the reverse does not (same page).
  WWDC21 10003: the Watch app "won't be reachable a lot of the time", while the iPhone app is reachable from the Watch
  "far more of the time", and background transfers are "like posting a letter" with no promised time
  ([There and back again](https://developer.apple.com/videos/play/wwdc2021/10003)).
- **Both devices can be offline from each other.** "None of the background communication requires your counterpart app to
  be reachable when you send data" (WWDC21 10003). Reachability means Bluetooth range or the same Wi-Fi (same talk).
- **Several watches.** The iPhone session must implement `sessionDidBecomeInactive` / `sessionDidDeactivate`, or the app
  "opts out of multiple Apple Watch support altogether" and is terminated on a switch
  ([WCSession](https://developer.apple.com/documentation/watchconnectivity/wcsession)). Only one watch talks to the app at
  a time (same page).
- **WatchConnectivity is the dependent app's channel.** An independent app "can't rely on the Watch Connectivity
  framework" as its main source; a dependent one can
  ([Creating independent watchOS apps](https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps)).
  A dependent app can't be launched "until the iOS app finishes installing on iPhone" (same page).

### Docs are silent / unconfirmed

- **DEVICE CHECK:** whether a `transferUserInfo` sent from the Watch **launches** the suspended or terminated iPhone app
  so its code can run `markDone`. Apple documents the wake-up only for `sendMessage`; for `transferUserInfo` it says only
  that delivery continues. Without a launch, the Done sits until the person opens the iPhone app.
- **DEVICE CHECK:** how long a queued Done takes to arrive when the iPhone is locked, in Low Power Mode or has been out of
  range for hours.
- **DEVICE CHECK:** which iPhone-side callback runs when the app is relaunched for it, and whether that is before the
  store opens after a restart (the app's store is `completeUntilFirstUserAuthentication`, `App/Store/DoneQueue.swift:15-18`).
  The app's existing Done queue (`QueuedDone`, `App/Store/DoneQueue.swift:5-12`) already covers the "store not readable
  yet" case: a wrist Done can be written to it.

### Alternatives rejected

| Alternative | Why rejected |
|---|---|
| **Shared CloudKit / SwiftData with CloudKit sync** | Apple calls it the way to sync "if you need to sync data between devices" for independent apps ([source](https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps)), but here it needs a network and an iCloud account on both devices, so a Done on the wrist works only with a connection. It moves the people's own reminders to iCloud, which the policy says never happens (`docs/privacy-policy.md`, "What stays on your iPhone"). The store would also have to change: SwiftData's CloudKit sync does not support "unique constraints and nonoptional relationships" ([Syncing model data](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices)), and the app's records use `@Attribute(.unique)` (12 uses in `App/Store`, e.g. `App/Store/StoreSchemaV4.swift:16`); the store is pinned to `cloudKitDatabase: .none` (`App/Store/ReminderStore.swift:89-99`). Schemas are "additive only" in production (same page). A two-owner store would also need a conflict policy for Done. |
| **App Group** | Does not span devices. Apple: group members "share files with other apps from the same developer on a given device" ([containerURL](https://developer.apple.com/documentation/foundation/filemanager/containerurl(forsecurityapplicationgroupidentifier:))). The app's group (`group.com.newrealityinteractive.nudgeinator`, `Packages/NudgeShared/Sources/NudgeShared/NudgeShared.swift`) stays an iPhone-side tool. The docs don't state in one sentence that an iPhone group and a Watch group are separate containers; "on a given device" is the closest, so (reasoning) they are. |
| **Watch-side standalone store** (own reminders, own scheduling) | That is an independent app: `WKRunsIndependentlyOfCompanionApp` ([source](https://developer.apple.com/documentation/bundleresources/information-property-list/wkrunsindependentlyofcompanionapp)). It would own a second copy of the data, and a second scheduler would double every nudge. The spec's own shape is a dependent app (`#343`: "no new store field and no new setting"). |
| **Watch schedules local notifications from the snapshot** | watchOS allows it ("Schedule local notifications directly in your watchOS app", [source](https://developer.apple.com/documentation/watchos-apps/enabling-and-receiving-notifications)), but it would make a second set of nudges. Apple: with more than one Apple Watch "local notifications only appear on the device that scheduled it" ([forwarding](https://developer.apple.com/documentation/watchos-apps/taking-advantage-of-notification-forwarding)), and the ladder, quiet hours and give-up limit live in the engine plan the iPhone applies. A Watch-only nudge could also ring after the iPhone had been marked Done. (reasoning) |
| **`sendMessage` only** | Fails with an error whenever the other side isn't reachable (docs above). Fine as a fast path, not as the only path. |
| **`updateApplicationContext` for Done** | It keeps only the latest dictionary, so two Dones sent close together can lose one ("replaces the previous dictionary"). Fine for the snapshot, wrong for events. |
| **Notification actions only** (free tier, today) | The system forwards a notification with its actions ([WWDC18 806](https://developer.apple.com/videos/play/wwdc2018/806): title, body, and "any relevant quick actions" come with it). It needs no code and stays as the free tier. It gives no Watch screen and no list. Where a tap on Done on the Watch runs is not documented (see item 4). |
| **AlarmKit on the Watch** | Not available (item 2). |

## 2. What existing code can the Watch use

### Docs confirm

- **AlarmKit is not a watchOS framework.** Its pages list "iOS 26.0+, iPadOS 26.0+, Mac Catalyst 26.0+" and no watchOS
  ([AlarmKit](https://developer.apple.com/documentation/alarmkit),
  [AlarmManager](https://developer.apple.com/documentation/alarmkit/alarmmanager)). So `AlarmManager`,
  `AlarmMetadata` and `import AlarmKit` can't be compiled into a watchOS target.
- **`LiveActivityIntent` is not listed for watchOS.** Platforms: "iOS 17.0+, iPadOS 17.0+, Mac Catalyst 17.0+, macOS 27.3+
  [Beta], visionOS" ([LiveActivityIntent](https://developer.apple.com/documentation/appintents/liveactivityintent)).
- **`AppIntent` is available on watchOS 9.0+** ([AppIntent](https://developer.apple.com/documentation/appintents/appintent)),
  as are WidgetKit complications and Smart Stack widgets that perform actions with App Intents
  ([widgets and complications](https://developer.apple.com/documentation/widgetkit/widgets-and-complications-collection),
  [Widgets, Live Activities, and Controls](https://developer.apple.com/documentation/appintents/widgets-live-activities-and-controls)).
  An `AppIntent` button is a possible Watch Done (not designed here).
- **`UserNotifications` works on watchOS**, including actions and scheduling
  ([Notifications](https://developer.apple.com/documentation/watchos-apps/notifications)).
- **SwiftData is available on watchOS 10.0+**
  ([ModelConfiguration](https://developer.apple.com/documentation/swiftdata/modelconfiguration)).
- **Controls**: if both an iPhone app and a watchOS app offer controls, "people can only place controls from your watchOS
  app" on the Watch ([Controls](https://developer.apple.com/documentation/widgetkit/controls-collection)). Not used today.

### Sorted by repo code (reasoning from the above and the files)

| Code | Where | Watch? |
|---|---|---|
| `NudgeEngine` (reminders, ladder, `Engine.markDone`, repeat rules, `Occurrence`, strings) | `Packages/NudgeEngine` | **Shared.** Pure Swift, Foundation only (`Package.swift` comment; `scripts/test.sh` enforces it). Its `platforms` lists `.iOS("26.1"), .macOS("26.0")` and no watchOS (`Packages/NudgeEngine/Package.swift:12`); a watchOS entry would be a new line there. Apple's SwiftPM docs on what an unlisted platform does were not checked: **DEVICE CHECK** (a build). The Watch needs only read-only types (`Reminder`, `Occurrence`, `Strength`) and the "Done" wording, not the whole `Engine`. |
| `NudgeDeviceSeed` | `Packages/NudgeEngine/Sources/NudgeDeviceSeed` | **iPhone only** (Debug, folder compiled into the app, `project.yml`). |
| `NudgeShared` | `Packages/NudgeShared` | **Not usable as it is.** Imports `AlarmKit` (`NudgeAlarmMetadata.swift:1`) and holds two `LiveActivityIntent`s (`OpenReminderIntent.swift`, `RefreshBadgeIntent.swift`). Its `platforms` is iOS only. Stays on the iPhone and the widget. |
| `AlarmAdapter`, `AlarmManaging`, `AlarmSound+*` | `App/Alarms` | **iPhone only** (AlarmKit). |
| `NotificationAdapter`, `UserNotificationCenter` | `App/Notifications` | **iPhone only.** It is the phone's scheduler and holds the Done action (`NotificationAdapter.swift:54,112,363`). A Watch copy would be a second scheduler (rejected, item 1). |
| `ReminderStore`, `DoneQueue`, `Sharing*` (CloudKit) | `App/Store`, `App/Sharing` | **iPhone only.** The store is in the iPhone's App Group; the Watch holds no store. |
| `ProModel`, `StoreKitProPurchasing` | `App/Pro` | **iPhone only for the purchase.** Whether StoreKit 2 can check the unlock on the Watch, or the iPhone should send "Pro: yes" in the snapshot: not checked. **DEVICE CHECK** / a later ticket. Apple does say in-app purchases are "universal" for a companion pair ([independent apps](https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps)), for the original IAP API. |
| **Watch-only (new)** | — | A snapshot type both sides compile (the engine package is the natural home: a small `Codable` value, e.g. id, title, due time, nudge number, strength), the Watch UI, the `WCSession` delegate, a Watch-side pending-Done list. |

## 3. Who owns the data, and conflicts

- **The iPhone is the source of truth.** The store, the engine and the alarms live there. The Watch holds a replaceable
  snapshot and a list of Dones it has asked for but not had confirmed. No Watch edit, create or pause is planned (spec #343:
  "No new Watch screen is planned"; "no new store field").
- **Snapshot replaces; events append.** Each `updateApplicationContext` carries the whole open list, so a missed one is
  fixed by the next. A Done is an event with the reminder ID, the occurrence's due time and the moment pressed. These
  are the three values `QueuedDone` already stores (`App/Store/DoneQueue.swift:5-12`).
- **Conflicts are settled by the engine, which already ignores what no longer applies.**
  `markDone(_:)` is documented as ignoring a Done with no open occurrence, because it "can race the give-up limit, or come
  from two places at once" (`Packages/NudgeEngine/Sources/NudgeEngine/Engine.swift:256-259`).
  `markDone(_:occurrenceDueAt:doneAt:)` closes only the reminder's latest occurrence with that due time and only if
  `doneAt` is not in the future; an occurrence the next one took over is dropped, one that gave up since is still Done
  (`Engine.swift:278-287`). So: a double Done is harmless; Done on wrist and phone is harmless; a Done after the give-up
  limit counts as Done because the person chose it in time; a Done for a repeat that has since moved on is dropped.
- **DEVICE CHECK:** `doneAt` comes from the Watch's clock and the engine drops a `doneAt` after the iPhone's `now`.
  Both clocks are set by the system, but the docs read here don't say how far apart they can be; test a Done pressed
  at the moment of a nudge.

## 4. A Done on the wrist while the iPhone is unreachable

**Recommended behaviour** (reasoning from item 1 and the engine):

1. The Watch writes the Done to its own pending list and calls `transferUserInfo`. It shows the reminder as "Done · waiting for
   iPhone", not as closed.
2. The system queues it and delivers in order when the devices reconnect, "even if the app is suspended" (transferUserInfo).
3. The iPhone app applies each in order through `markDone(_:occurrenceDueAt:doneAt:)`; the engine plans again and
   cancels the reminder's pending alarm and notifications, as a Done on the phone does (`Engine.swift:281-287`, `applyPlan()`).
4. The iPhone sends a new snapshot. When the Watch sees the reminder gone from it, it clears its pending Done.

**What the phone does meanwhile:** nothing different. Its alarm and notifications were scheduled with the system ahead
of time (ladder, `SchedulePlan`), so they keep firing at their times, and the alarm can ring until someone handles it on
the iPhone. A Stop pressed on the Watch for an alarm is the system's own control (see "Docs are silent" below); the app's
`RefreshBadgeIntent` and `OpenReminderIntent` run in the iPhone's process, and Stop only silences the ring under ADR 0001
(`docs/adr/0001-stop-silences-done-is-deliberate.md`), so nothing about Stop needs to cross to the iPhone for correctness.

**Duplicates and ordering.** The queue is ordered (docs above). Duplicates are harmless (item 3). A Done delivered after
the person has marked it Done on the iPhone is ignored by the engine.

### Docs are silent / unconfirmed

- **DEVICE CHECK:** where the action of a forwarded notification (the free tier's Done) runs when the iPhone is
  unreachable. Apple documents forwarding rules only ("iPhone unlocked and screen on → phone; otherwise Watch on the wrist
  and unlocked → Watch; otherwise iPhone", [forwarding](https://developer.apple.com/documentation/watchos-apps/taking-advantage-of-notification-forwarding))
  and that actions "come with" the notification (WWDC18 806). It doesn't say how the response reaches the iPhone app.
  This is the first row of the spec's check matrix anyway.
- **DEVICE CHECK:** what a Stop or Open on a Watch alarm does. The spec records it opened another app and didn't stop
  the alarm (`#343`, Problem Statement); no Apple page read here says why.
- **DEVICE CHECK:** whether a Done from the Watch app can also cancel an alarm already ringing on the iPhone, when the
  iPhone app runs in the background (the same call that cancels the alarm after a Done on the iPhone;
  `App/Alarms/AlarmAdapter.swift`), and how long that takes.

## 5. Does the privacy policy stay true?

- **The words "no network connections" are not in `docs/privacy-policy.md`.** The policy's actual claims are: "collects no
  data", "Your own reminders stay on your iPhone", "They do not sync to other devices, and they never go to iCloud", and
  sharing "go[es] through your iCloud ... Nothing goes through a server of ours". The only network traffic the project
  names is CloudKit sharing (`project.yml`, the `ITSAppUsesNonExemptEncryption` comment; `docs/agents/privacy-compliance.md`).
  If the spec or a ticket quotes "no network connections", it is the project's shorthand, not the policy's text.
- **Under the recommendation:**
  - *Still true:* no data collected, no server, no account, nothing leaves the person's own devices to us.
    WatchConnectivity is device to device, "via Bluetooth or on the same Wi-Fi network" (WWDC21 10003), and "Since Watch
    Connectivity is specifically communicating between a phone and a paired Watch" (same talk). It adds no CloudKit use,
    no iCloud copy and no entitlement.
  - *No longer true:* "Nudge-inator is an iPhone app" (opening line); "Your own reminders ... stay on your iPhone ... do
    not sync to other devices" (a copy of the open reminders is now on the Watch); "Permissions ... only to remind you on
    your iPhone".
- **What the policy needs:** one short paragraph (reasoning): with a paired Apple Watch and the Pro Watch app, the app
  sends the title and due time of your open reminders to your own Watch, directly between the two devices, and a Done
  pressed on the Watch comes back the same way. Nothing goes to New Reality Interactive or iCloud. It also says the
  Watch copy goes when the Watch app is removed (**DEVICE CHECK**: what happens to the Watch copy on uninstall and on
  Delete All Data; "Delete All Data" must also clear the Watch's snapshot and pending Dones, so a snapshot of
  nothing is sent).
- **Not settled by the docs read:** whether Apple counts a device-to-device WatchConnectivity transfer as "collected" for the
  App Store privacy label, and whether the iPhone-only phrasing in the App Store listing needs changing. The label rule
  already in the repo (`docs/agents/privacy-compliance.md`, "Collect" means off the device where the developer can reach
  it) points to **Data Not Collected** staying (reasoning). I did not find an Apple page that says so for Watch
  transfers.
- **Under the rejected CloudKit option** the policy's "never go to iCloud" and "do not sync" sentences would be
  false for the person's own reminders, and the label answer would need a second look.

## 6. What the Watch simulator can and can't test

### Docs confirm

- **`transferUserInfo` is not supported in Simulator:** "Always test Watch Connectivity data transfers on paired devices.
  The Simulator app doesn't support the `transferUserInfo(_:)` method"
  ([transferUserInfo](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferuserinfo(_:))).
- Apple's Watch Connectivity sample says: "Use a physical iPhone and Apple Watch to test this sample code project"
  ([sample](https://developer.apple.com/documentation/watchconnectivity/transferring-data-with-watch-connectivity)).
- A Watch app can be built and run alone to the Watch simulator when it is independent (WWDC19 208); a dependent app can't
  be launched until the iPhone app is installed ([independent apps](https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps)).
- Notification forwarding depends on iPhone lock state and the Watch being on a wrist and unlocked (forwarding page): states
  a simulator doesn't have (reasoning).

### Docs are silent

- Whether `updateApplicationContext` and `sendMessage` work between a paired iPhone simulator and Watch simulator, and
  how the simulators are paired in Xcode 27: no page found in apple-rag-mcp. **DEVICE CHECK** (try once; don't rely on it).

### Plan (reasoning)

| Check | Simulator | Paired devices |
|---|---|---|
| Snapshot type: encode, decode, replace (engine tests on the Mac, `scripts/test.sh`) | yes | |
| Done application on the iPhone side: engine `markDone` races, double Done, late Done (existing and new engine tests, fakes for the session) | yes | |
| Watch screens, text sizes, layout (Watch simulator) | yes | one look on the Watch |
| A fake `WCSession` wrapper (protocol seam) so the Watch pending list and the iPhone receiver are tested without the framework | yes | |
| `transferUserInfo` delivery, order, delay, relaunch of the iPhone app | **no** | yes |
| `updateApplicationContext` / `sendMessage` between devices | unconfirmed | yes |
| Done pressed with the iPhone out of range, Bluetooth off, locked, after restart | **no** | yes |
| Forwarded notification and its Done / Stop / Open, alarm ringing and stopped | **no** (AlarmKit isn't covered by simulators, `AGENTS.md` Testing) | yes |
| Two paired watches (activation / deactivation) | **no** | needs two watches; the project has one test iPhone (`AGENTS.md`) and no Watch yet |

## Acceptance-criteria check

| #671 criterion | Where |
|---|---|
| One recommended way for the data to move, with rejected alternatives and why | Short answer; item 1 (CloudKit/SwiftData, App Group, Watch standalone store, Watch local notifications, `sendMessage` only, context for Done, notification actions only, AlarmKit on Watch) |
| What is shared code, Watch-only and iPhone-only | Item 2 table |
| What happens to a Done on the wrist while the iPhone is unreachable | Item 4; open device checks listed there and in item 1 |
| Whether the privacy policy stays true | Item 5: the "no network connections" wording isn't in the policy; "stay on your iPhone / do not sync" becomes false and needs one Watch paragraph; "no server, nothing collected" stays true |

## Sources

Apple documentation (read through apple-rag-mcp, 2026-12-22):

- WCSession: https://developer.apple.com/documentation/watchconnectivity/wcsession
- updateApplicationContext: https://developer.apple.com/documentation/watchconnectivity/wcsession/updateapplicationcontext(_:)
- transferUserInfo: https://developer.apple.com/documentation/watchconnectivity/wcsession/transferuserinfo(_:)
- outstandingUserInfoTransfers: https://developer.apple.com/documentation/watchconnectivity/wcsession/outstandinguserinfotransfers
- sendMessage: https://developer.apple.com/documentation/watchconnectivity/wcsession/sendmessage(_:replyhandler:errorhandler:)
- isReachable: https://developer.apple.com/documentation/watchconnectivity/wcsession/isreachable
- Transferring data with Watch Connectivity (sample): https://developer.apple.com/documentation/watchconnectivity/transferring-data-with-watch-connectivity
- Creating independent watchOS apps: https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps
- WKRunsIndependentlyOfCompanionApp: https://developer.apple.com/documentation/bundleresources/information-property-list/wkrunsindependentlyofcompanionapp
- Taking advantage of notification forwarding: https://developer.apple.com/documentation/watchos-apps/taking-advantage-of-notification-forwarding
- Enabling and receiving notifications (watchOS): https://developer.apple.com/documentation/watchos-apps/enabling-and-receiving-notifications
- Notifications (watchOS): https://developer.apple.com/documentation/watchos-apps/notifications
- AlarmKit: https://developer.apple.com/documentation/alarmkit ; AlarmManager: https://developer.apple.com/documentation/alarmkit/alarmmanager
- LiveActivityIntent: https://developer.apple.com/documentation/appintents/liveactivityintent
- AppIntent: https://developer.apple.com/documentation/appintents/appintent
- Widgets and complications: https://developer.apple.com/documentation/widgetkit/widgets-and-complications-collection
- Controls: https://developer.apple.com/documentation/widgetkit/controls-collection
- Syncing model data across a person's devices: https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices
- ModelConfiguration: https://developer.apple.com/documentation/swiftdata/modelconfiguration
- containerURL(forSecurityApplicationGroupIdentifier:): https://developer.apple.com/documentation/foundation/filemanager/containerurl(forsecurityapplicationgroupidentifier:)
- Configuring app groups: https://developer.apple.com/documentation/xcode/configuring-app-groups

WWDC:

- WWDC21 10003, There and back again: Data transfer on Apple Watch: https://developer.apple.com/videos/play/wwdc2021/10003
- WWDC19 208, Creating Independent Watch Apps: https://developer.apple.com/videos/play/wwdc2019/208
- WWDC18 806, Designing Notifications: https://developer.apple.com/videos/play/wwdc2018/806

This repo: `docs/privacy-policy.md`, `docs/agents/privacy-compliance.md`, `docs/adr/0001-stop-silences-done-is-deliberate.md`,
`project.yml`, `AGENTS.md`, `Packages/NudgeEngine/Package.swift`, `Packages/NudgeShared/Package.swift`,
`Packages/NudgeShared/Sources/NudgeShared/*.swift`, `Packages/NudgeEngine/Sources/NudgeEngine/Engine.swift`,
`App/Store/ReminderStore.swift`, `App/Store/DoneQueue.swift`, `App/Store/StoreSchemaV4.swift`,
`App/Notifications/NotificationAdapter.swift`, `App/Alarms/AlarmAdapter.swift`, `App/Alarms/AlarmManaging.swift`.

apple-rag-mcp had no page on pairing Watch and iPhone simulators, on the App Store privacy label for device-to-device
transfers, or on SwiftPM's treatment of an unlisted platform; those are marked above.
