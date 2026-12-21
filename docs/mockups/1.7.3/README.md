# Nudge-inator iOS mockup: 1.7.3

The app as built at 1.7.3 (`v1.7.3`): the [1.7.2 mockup](../1.7.2/README.md), then
`accessibility-labels` (spec #257), taking in the change mockup of #662. Frozen.

Open [`index.html`](index.html) in a browser. It's a single file with no dependencies. Settings ›
Purchase Pro shows the one change.

## What changed since 1.7.2

- **The Pro button says Purchase Pro** (#662): "Buy Pro for $4.99" becomes "Purchase Pro for
  $4.99", and the dimmed button with no price reads "Purchase Pro". Voice Control never answered to
  "Buy" (it hears "by"). Layout, color, the spinner and Restore Purchases are unchanged.

## What the app does that the mockup doesn't draw

Everything else in 1.7.3 changes how existing screens are described to VoiceOver and Voice Control,
not how they look, so the mockup draws none of it:

- **VoiceOver** (#627, #628, #640): Now's Nudging title is a heading; resuming through Choose a New
  Time announces "resumed"; each day in Quiet Hours' schedule and in Custom repeat is a standard
  switch, so turning one off speaks "Off".
- **Voice Control** (#645 to #649, #662): rows and counts answer to the words they show (a
  reminder's title, My Day's counts and tag token, Repeat and End Repeat, Quiet Now, Status
  Sharing, Tags).
- **System limits, recorded and not fixed** (#650, #651): Quiet Hours' time pills are both named
  "Time" by iOS, and a Reminders row lists each action twice.

Nothing else changed.

## Checked against the app

Before release (`docs/agents/release.md`, the drift check): the screenshots harness's walk on the
iPhone 15 simulator, iOS 27.2, portrait, 332 shots, run in two passes: the first stopped at
`testRemindersAfterTheLastDelete` ("No Add button", a timing flake: it passed alone, and the form's
Add button is unchanged), and the 24 tests after it ran in a second pass with no failure.
`as-built/` holds three small reference images: the Pro screen, Custom repeat's days and Quiet
Hours with Quiet Now on.

- **No app divergence.** Each shot was compared with 1.7.2's walk under the same name, below the
  status bar: 150 are pixel-identical, and the 181 that differ follow the walk's clock (it runs at
  the simulator's time, not the mockup's 8:20 AM): times, dates, weekdays and which reminders are
  nudging. Two names differ: `myday-3` is new and `tutorial-how-it-nudges-p4-2` is gone (the walk
  stopped paging at another point; the content is the same). Not every differing shot was looked
  at; side by side with 1.7.2's, the screens this version touches match the mockup: the Pro
  screen (only the button's text differs), Custom repeat's days, Quiet Hours and the form.
- **Not compared:** landscape, the largest text size, VoiceOver and Voice Control; they were
  checked on the phone and the iPad (`docs/accessibility.md`).
