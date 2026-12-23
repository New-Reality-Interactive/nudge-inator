# #672 Research: what a Watch app can do to get a person's attention

Researched 2026-12-22 for Apple Watch spec #343 (1.8.0). Sources are Apple's developer documentation and WWDC
transcripts, read through apple-rag-mcp, plus this repo. Nothing here changes code, `project.yml` or a target.
Statements marked (reasoning) are my inference from the cited sources, not something Apple states. Anything the docs
don't settle is marked **DEVICE CHECK** (needs a paired iPhone and Apple Watch).

## Question

If 1.8.0 ships a Pro watchOS app (forwarded nudges stay free): what does Apple let a watchOS app do about a nudge?
Notification actions and long-look screens, scheduling its own local notifications, repeating alerts, haptics, and the
extended runtime session types (including smart alarm). Can any of it make the Watch ring like an alarm at a set time?
What does the app's own notification Done button do when the system forwards it?

## Short answer

- **Can a Watch ring like an alarm without the person starting something first? Almost, and only one way.** The
  smart alarm extended runtime session can be scheduled up to 36 hours ahead; at its time the system relaunches the app
  and the app calls `notifyUser(hapticType:repeatHandler:)`, which "plays repeating haptic feedback" and, if the app
  isn't active, "displays a system alarm alert on the watch" with Stop and Open. But the person (or the app on their
  behalf) must have the Watch app **in the foreground** to schedule it, once per alarm and one at a time, so the Watch
  never rings by itself from the iPhone's schedule. Nothing else on watchOS rings at a set time: a local notification
  is a banner and a tap, not a repeating ring.
- **AlarmKit is iOS only.** The framework lists iOS 26+, iPadOS 26+ and Mac Catalyst 26+, no watchOS. Apple says only
  that alarms show "right on Apple Watch, if it's paired to iPhone when the alarm fires" (WWDC25 230). That is today's
  free behaviour, and the developer saw Stop and Open there.
- **A forwarded notification already carries the app's actions** (Done) to the Watch, with no Watch code.
- **A Watch app adds:** a custom long look, scheduling its own local notifications, its own screens, and the smart alarm
  route. It does not add anything that rings at a set time without the app having been opened first.
- **Do not build the smart alarm route on the docs alone.** It is meant for waking someone from sleep using heart rate and
  motion, and Apple says to "select a session type based on the app's intended use". Whether a reminder app may use it
  is an App Review question the docs don't answer. (reasoning, **DEVICE CHECK** and review risk)

## 1. Notification forwarding (free tier, today)

### Docs confirm

- **The system forwards for you.** "Apple Watch and iPhone also work together to automatically forward notifications sent to
  your iOS app to a paired Apple Watch, even if you don't have a watchOS app"
  ([Notifications](https://developer.apple.com/documentation/watchos-apps/notifications)).
- **Which device gets it.** "Instead of appearing on both devices, notifications appear only on the device that's most
  likely to have the user's current focus." Rules in order: iPhone unlocked with the screen on → iPhone; otherwise Watch on
  the wrist and unlocked → Watch; otherwise iPhone
  ([forwarding](https://developer.apple.com/documentation/watchos-apps/taking-advantage-of-notification-forwarding)).
  This is the likely reason the developer's first checks showed nothing on the Watch (spec #343, Problem Statement).
- **More than one Watch.** "local notifications only appear on the device that scheduled it"; remote ones only at the
  specified watch (same page). A local notification scheduled by the iPhone app is forwarded under the three rules above.
- **Actions come along.** For a watchOS app with an iPhone companion that supports notifications, "the system shares the
  actionable notification types already registered by your iPhone app and uses them to configure your custom action
  buttons" ([HIG, Notifications](https://developer.apple.com/design/human-interface-guidelines/notifications)). The long look
  has the actions plus a Dismiss button the system always adds below them.
- **Double tap** on supported watches selects "the first nondestructive action as the response" (HIG, same page). So the
  order of the category's actions decides what a double tap does. (reasoning: which of the app's actions is first and
  whether Done counts as nondestructive are **DEVICE CHECK**)

### Limits

- Time Sensitive reaches the Watch under the same rules; it can break through Focus and Notification Summary, and the
  person can turn that off ([timeSensitive](https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel/timesensitive),
  WWDC21 10091). Whether a Focus on the iPhone also silences the Watch is not stated: **DEVICE CHECK**.
- The short look is "a template" you "can't customize", and it disappears when the wrist is lowered; HIG says "If your
  notification information is critical, make sure you deliver it in other ways, too."

## 2. What the notification's Done button does when forwarded

### Docs confirm

[WKUserNotificationInterfaceController](https://developer.apple.com/documentation/watchkit/wkusernotificationinterfacecontroller)
gives the rule:

- "The system always handles foreground actions on the device where the user selected the action ... tapping the action
  runs it on the watch."
- "The system always handles background actions on the device that was the notification's target ... tapping the action
  runs it in the background on their iPhone."

So a **background** action (no `.foreground` option) tapped on the Watch runs on the iPhone, in the background; a
**foreground** action runs on the Watch, where only a watchOS app could handle it, and with no watchOS app the
documentation does not say.

### What the app does (this repo)

- Done is the app's own notification action, declared with `options: []` (`App/Notifications/NotificationAdapter.swift:112`),
  which is a **background** action (no `.foreground`). By the rule above, a tap on the Watch runs it on the iPhone.
  (reasoning from the docs; the real Watch behaviour is a **DEVICE CHECK**)
- So a tap on the Watch reaches the existing iPhone handler, and the engine's
  `markDone(_:occurrenceDueAt:doneAt:)` already ignores a late or repeated Done (#671).

### Not confirmed: **DEVICE CHECK**

- Whether a background action tapped on the Watch runs while the iPhone is locked, in Low Power Mode, or out of range.
  The docs say it runs on the iPhone and don't say what happens when the iPhone can't be reached.
- Whether the Watch shows the notification as handled and removes the delivered one on the iPhone.
- Whether the repeat nudges (the ladder) stop on both devices after a Watch Done.

## 3. Options a watchOS app adds

| Option | What Apple confirms | Limits | Rings at a set time with no start? |
|---|---|---|---|
| **Custom long look** (static or dynamic) | Short look → long look; custom content area; actions below; a dynamic interface shows the full notification; "The system defaults to the static interface when the dynamic interface is unavailable, such as when there is no network or the iPhone companion app is unreachable" (HIG) | Can't change the structure (sash, Dismiss button); default tap launches the app; a notification is only shown by the forwarding rules | No |
| **Actionable notifications on the Watch** | Actions registered in the app show as buttons; a foreground action runs on the Watch, a background action on the iPhone (section 2) | Buttons are system-added, so don't add your own | No |
| **Watch schedules its own local notifications** | "Schedule local notifications directly in your watchOS app, specifying a time or location" ([Enabling and receiving notifications](https://developer.apple.com/documentation/watchos-apps/enabling-and-receiving-notifications)); the `UNUserNotificationCenter` and trigger classes list watchOS 3.0+ | Only that Watch shows them when there is more than one; a second set of nudges beside the iPhone's (#671, rejected); delivery "isn't guaranteed" ([User Notifications](https://developer.apple.com/documentation/usernotifications)) | No: banner, not a ring |
| **Repeating notifications** | A trigger with `repeats: true` needs a `timeInterval` of 60 s or more; a calendar trigger can repeat ([init](https://developer.apple.com/documentation/usernotifications/untimeintervalnotificationtrigger/init(timeinterval:repeats:)), [scheduling](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)) | A repeat is a new notification each time, not a continuous ring; the app must remove it to stop | No |
| **Haptic** `WKInterfaceDevice.play(_:)` | Gives haptic feedback; type `.notification` exists | "no effect" in the background or inactive state, except an active workout session; keep calls apart; "do not call ... in quick succession" ([play](https://developer.apple.com/documentation/watchkit/wkinterfacedevice/play(_:))) | No: needs the app on screen |
| **Extended runtime: self care, mindfulness, physical therapy** | App keeps running after the wrist drops; can "play sounds or haptics" | One type per app; start with `start()` while the app is active; "cancel" on high CPU; "Select a session type based on the app's intended use" ([article](https://developer.apple.com/documentation/watchkit/using-extended-runtime-sessions)) | No: started by the person, not scheduled |
| **Extended runtime: smart alarm** | `start(at:)` schedules up to 36 hours ahead, only while the app is active, one at a time ([start(at:)](https://developer.apple.com/documentation/watchkit/wkextendedruntimesession/start(at:)), [scheduledTooFarInAdvance](https://developer.apple.com/documentation/watchkit/wkextendedruntimesessionerrorcode/scheduledtoofarinadvance)); at the time the session starts "regardless of your app's current state", launching the app if needed; `notifyUser` plays repeating haptics (default every 3 s, 0 to 60 s with a handler) and a system alarm alert with Stop and Open if the app isn't active ([notifyUser](https://developer.apple.com/documentation/watchkit/wkextendedruntimesession/notifyuser(haptictype:repeathandler:))) | Needs Background Modes `alarm` (only one mode of the four; `WKBackgroundModes`); the person can turn off Background App Refresh, which makes `start(at:)` fail with `barDisabled`; the app must call `notifyUser` before the session expires or "the system displays a warning and offers to disable future sessions"; **haptic only, no sound is documented** | **Yes, if the person opened the Watch app and it scheduled the session first**, within 36 hours |
| **Workout session** (`HKWorkoutSession`) | Background haptics allowed "with an active workout session" | Wrong purpose: a workout; not scheduled; Health data permissions | No (not suited) |

## 4. Can a Watch ring like an alarm?

**Plain answer: not from the iPhone's schedule, and not without the Watch app having been opened first.**

- With no watchOS app (today): the Watch shows what the system forwards, under the three rules in section 1. An AlarmKit
  alarm shows with Stop and Open "right on Apple Watch, if it's paired to iPhone when the alarm fires". The developer saw
  Open open another app and not stop the alarm (spec #343), which is the system's doing, not the app's.
- With a Pro watchOS app, nothing documented rings at a set time unless the app is in the foreground first. The smart
  alarm session is the closest: after one foreground launch, it fires at a time within 36 hours, even if the app was
  suspended or terminated, and alerts with repeating haptics and a system alarm alert. (reasoning) To cover every nudge
  the Watch app would have to be opened at least every 36 hours and schedule the next one only (one session at a time),
  which fits one nudge, not a ladder of several.
- Sound is not documented for any Watch-side ring. A Watch ring is a haptic. **DEVICE CHECK**: whether the alert also plays
  a sound, and whether it is audible with the Watch in silent mode.

## 5. What must be checked on a real Watch

Record the iPhone model and iOS, and the Watch model and watchOS, in each result (spec #343, story 23).

1. **Forwarding rules.** A free-tier notification (ordinary and Time Sensitive) with the iPhone locked, unlocked and screen-on,
   the Watch on the wrist and unlocked, locked, and off the wrist. Compare with the three rules.
2. **Done on the Watch.** Tap the notification's Done on the Watch; does the reminder become Done, and do its nudges stop
   on both devices? Repeat with the iPhone locked, in Low Power Mode and out of range. 
3. **Double tap.** Which action runs; whether it is Done.
4. **Focus.** A Focus on the iPhone, then on the Watch only: does an ordinary and a Time Sensitive nudge reach the wrist?
5. **AlarmKit on the Watch.** Stop and Open: which silences the ring on both devices, and what Open opens (spec #343).
6. **Smart alarm session** (only if the spec goes ahead with it): schedule from the foreground, then suspend or kill the app
   and wait. Does it ring at the time; does it ring with the Watch locked, off the wrist, in silent mode, in Sleep Focus;
   does the alert play a sound; does Stop silence it; does Open open the app; what happens with Background App Refresh off;
   what happens when the app doesn't call `notifyUser`.
7. **Own scheduled notification on the Watch** (only if the spec goes ahead with it): does it show on the Watch when the
   iPhone is unlocked, and does it double the iPhone's own nudge.
8. **Battery and App Review.** Whether a reminder app is accepted with the `alarm` background mode: the docs describe it
   for waking someone from sleep, so ask App Review before relying on it.

## Where the docs were silent

- Behaviour of a background notification action tapped on the Watch when the iPhone can't be reached (section 2).
- Whether Focus on one device filters the other.
- Sound for a smart alarm alert.
- Whether a reminder app may use the smart alarm session.

## Sources

Apple documentation read through apple-rag-mcp on 2026-12-22: [Notifications](https://developer.apple.com/documentation/watchos-apps/notifications),
[Taking advantage of notification forwarding](https://developer.apple.com/documentation/watchos-apps/taking-advantage-of-notification-forwarding),
[Presenting notifications on Apple Watch](https://developer.apple.com/documentation/watchos-apps/presenting-notifications-on-apple-watch),
[Enabling and receiving notifications](https://developer.apple.com/documentation/watchos-apps/enabling-and-receiving-notifications),
[WKUserNotificationInterfaceController](https://developer.apple.com/documentation/watchkit/wkusernotificationinterfacecontroller),
[Using extended runtime sessions](https://developer.apple.com/documentation/watchkit/using-extended-runtime-sessions),
[WKBackgroundModes](https://developer.apple.com/documentation/bundleresources/information-property-list/wkbackgroundmodes),
[AlarmKit](https://developer.apple.com/documentation/alarmkit), [WWDC25 230](https://developer.apple.com/videos/play/wwdc2025/230),
[WWDC21 10091](https://developer.apple.com/videos/play/wwdc2021/10091), [HIG, Notifications](https://developer.apple.com/design/human-interface-guidelines/notifications).
