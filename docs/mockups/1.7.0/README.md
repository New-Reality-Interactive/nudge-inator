# Nudge-inator iOS mockup: 1.7.0

The app as built at 1.7.0 (`v1.7.0`): the [1.6.0 mockup](../1.6.0/README.md), then `pro-unlock`
(spec #474). Made in the release PR from the feature's three change mockups, which form one chain:
Pro screen (#476), sending needs Pro (#540, #541) and Pro progress (#544, #545). This is a copy of its
last, and it takes in and replaces all three. Frozen.

Open [`index.html`](index.html) in a browser. It's a single file with no dependencies. The panel's
**Pro screen (#476)**, **Progress while Buy or Restore works (#544)** and **Sending needs Pro
(#540)** groups jump to each state; everything also works by tapping. The mockup starts without Pro.

## What changed since 1.6.0

- **Settings › General** gains **Purchase Pro** after About, on a gray `star` tile, with a chevron.
  Once Pro is owned it reads Pro, with Unlocked.
- **The Pro screen** (GLOSSARY.md), pushed from that row: a gray `star` tile, the heading
  Nudge-inator Pro and "One purchase, yours to keep.", then Send Reminders ("Send reminders and
  Invites to your Connections.") and Future Pro Features ("Included as they're added."), the footer
  "Your own reminders and the ones you receive stay free.", then Buy Pro for $4.99
  (`button-prominent`, the price from the App Store) and Restore Purchases. With no price yet, Buy
  reads Buy Pro, dimmed; with no product, a line says the price couldn't be loaded.
- **Buy and Restore:** from the tap until the App Store answers, both buttons are dimmed and the
  tapped one has the system's spinner before its label. One that brings Pro turns the screen into
  **Thank You** ("Pro is yours."), with neither button. One that doesn't brings the buttons back
  and shows an alert with OK: canceled, waiting for approval, failed, nothing to restore, restore
  failed.
- **Sending needs Pro:** without Pro, every Connection on the New Reminder form's Send To has the
  `Pro` capsule in place of a checkmark, under the footer "Sending reminders needs Pro. You can
  still receive them."; tapping one opens the Pro screen as a page of the sheet. Every Invite
  (Invite Someone New on Send To, Sharing's Invite Someone, Invite Again) opens the Pro screen in
  its own sheet with Cancel; buying Pro there turns it into Invite Someone. Saving a change to a
  sent reminder opens the Pro screen. Delete, Disconnect, accepting an Invite and receiving stay
  free. Losing Pro is the same as never having had it.
- **Filled buttons' text** is the design's `on-accent` color, white in light and black in dark,
  on Buy Pro, the sharing sheets' filled buttons and onboarding's Continue (#546, #547), as the
  mockup already drew it.

Onboarding's Welcome no longer hangs when turned at the largest text size (#555); the mockup
doesn't draw rotation hangs, so nothing here shows it. Nothing else changed.

## Checked against the app

Before release, the screens this feature adds were compared with the app (`docs/agents/release.md`,
the drift check): the screenshots harness's walk on the iPhone 15 simulator, iOS 27.2, portrait,
beside this mockup's, screen by screen (`scripts/mockup-shots.py`'s Pro screens). `as-built/` holds
the app's, as small reference images.

- **Compared, and the same:** the Pro screen with its price, Buy Pro for $4.99 and Restore
  Purchases; the Pro screen in Invite's own sheet, with no price loaded, its dimmed Buy Pro and the
  line under it; Settings › General with About and Purchase Pro; and Send To with Pro.
- **Corrected here:** the Pro screen's Premium Features header over its list, which #476 added to
  the app and DESIGN.md but no change mockup drew; and a disabled filled button, which this mockup
  drew as a hairline outline where iOS draws a gray capsule. The app's is kept, and
  `docs/design/components/buttons.md` now says so.
- **Differences that are data or system look, not design:** the harness runs at the simulator's
  clock and with its own Connections (Riley Park), not the mockup's 8:20 AM and people; the
  walk's simulator has no App Store product, so its Invite sheet shows no price.
- **Not compared:** landscape and the largest text size (the phone check's), Send To's Pro badges
  without Pro, the spinners while Buy or Restore works, Thank You, the error alerts, saving a change
  to a sent reminder without Pro, and filled buttons' text in dark mode. The walk draws none of
  them; each was checked on the iPhone against its change mockup when its ticket was built.
