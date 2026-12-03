# Nudge-inator iOS mockup: Pro progress

A change mockup for #544 (spec #474, `pro-unlock`), built by #545: a copy of the
[sending needs Pro mockup](../2026-11-29-sending-needs-pro/README.md) where the Pro screen shows
that a Buy or Restore is under way. Found on the phone during #482: after Apple's sign-in prompt
closed, nothing on the screen said anything was happening.

Open [`index.html`](index.html) in a browser. It's a single file with no dependencies. The panel's
**Progress while Buy or Restore works (#544)** group holds each state; everything also works by
tapping Buy or Restore on the Pro screen.

## What changed since the sending needs Pro mockup

- **Restore under way:** from the tap on Restore Purchases until the App Store answers, both
  buttons are dimmed and Restore Purchases has the system's spinner (`ProgressView`) before its
  label. It stays through Apple's sign-in prompt and the wait after the prompt closes.
- **Buy shares it:** Buy Pro for $4.99 does the same while Apple's purchase sheet is up and while
  the purchase is checked after it closes. The spinner sits on whichever button was tapped. This
  follows Invite's button, which already shows a spinner beside its label while it works.
- **How it ends:** a Buy or Restore that brings Pro turns the screen into Thank You, which has
  neither button, so the spinner goes with them. One that doesn't bring Pro takes the spinner away,
  brings both buttons back and shows #475's message as an alert with OK (canceled, waiting for
  approval, failed, nothing to restore, restore failed). From an Invite's Pro sheet, Pro turns the
  sheet into Invite Someone as before.
- **Size and VoiceOver:** the spinner keeps the system's fixed size at every text size; at the
  largest size it sits beside the wrapped label. VoiceOver reads the tapped button's name followed
  by "in progress".

Apple's own sheets are still skipped. The panel's menu sets when the answer comes: after 2 or 5
seconds, or when **Finish** is tapped. Nothing else changed.
