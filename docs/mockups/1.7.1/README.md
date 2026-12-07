# Nudge-inator iOS mockup: 1.7.1

The app as built at 1.7.1 (`v1.7.1`): the [1.7.0 mockup](../1.7.0/README.md), then
`notification-taps` (spec #589). The feature had no change mockup: it adds no screens, only where a
tap on a notification leads. Frozen.

Open [`index.html`](index.html) in a browser. It's a single file with no dependencies. The panel's
**Next early nudge: notification** and the sharing group's **Notification** buttons show each kind
on the simulated Lock Screen, or as a banner when the iPhone is in use.

## What changed since 1.7.0

- **A tap on a notification opens the reminder it's about** (#578), from the Lock Screen or a
  banner, whatever was showing before:
  - a nudge: that reminder's details, over Now, so Back leads to Now;
  - a reminder that arrived, or that its sender changed: that received reminder's details, over Now;
  - a Sender notice (Done, removed or Missed): that sent reminder's details, over Reminders with
    Sent chosen, so Back leads to Sent.
- A notification for a reminder no longer held, and the test nudge, which names none, open the app
  as it was.
- **Done** still comes from a long press, and marks the reminder Done without opening the app. In
  1.7.0 the mockup showed Done on a tap; here a tap opens the reminder, and the **Long Press**
  button under a nudge's notification stands in for the long press. It's the mockup's, not the
  app's.

Nothing else changed.

## Checked against the app

Before release (`docs/agents/release.md`, the drift check): the screenshots harness's full walk on
the iPhone 15 simulator, iOS 27.2, portrait, 330 shots, exit 0. `as-built/` holds three as small
reference images: the details pages a tap now opens (a nudging reminder's and a received
reminder's, over Now, and a sent reminder's, over Reminders).

- **No app divergence.** 1.7.1 changes no screen, so each shot was compared with 1.7.0's walk under
  the same name, below the status bar: 176 are pixel-identical. The other 152 are screens whose
  content follows the walk's clock (it runs at the simulator's time, not the mockup's 8:20 AM):
  times, dates and which reminders are nudging, chiefly My Day, Reminders and details. The four
  that differ most were viewed side by side; three differ only by the clock, and in the fourth the
  walk missed a scroll (the Relentless form's page 2 repeats page 1; pages 3 and 4 match 1.7.0's).
  Four screens have a scroll page more or fewer than in 1.7.0 (Default Alarm Sound and three
  tutorial pages); their content is the same, and the walk only stopped paging at another point. With
  no screen changed, 1.7.0's comparison of the app with its mockup stands for these screens.
- **Corrected here:** a tap on a notification, which the 1.7.0 mockup drew as showing Done (above).
- **Not compared:** what a tap opens. The walk draws no notification, and the tap was checked on
  the iPhone in #578's phone check. Landscape and the largest text size stay the phone check's.
