# Nudge-inator iOS mockup: Pro screen

A change mockup for #476 (spec #474, `pro-unlock`): a copy of the [1.6.0 mockup](../1.6.0/README.md)
with the Pro screen, its Settings row, and the two Pro prompts later tickets build: the Pro badge on
Send To (#477) and the sheet after losing Pro (#532).

Open [`index.html`](index.html) in a browser. It's a single file with no dependencies. The panel's
**Pro screen (#476)** and **Pro badge and losing Pro** groups jump to each state; everything also
works by tapping.

## What changed since 1.6.0

- **Settings › General** gains **Purchase Pro** after About, on a gray `star` tile, with a
  chevron (the developer, 2026-11-28). Once Pro is owned it reads Pro, with Unlocked. Every other row keeps its place.
- **The Pro screen** (GLOSSARY.md), pushed from that row. The bar has only Back; the screen opens
  with a gray `star` tile, the heading Nudge-inator Pro and "One purchase, yours to keep.", then one
  list with Send to Everyone ("Without Pro, you send to one Connection.") and Future Pro Features (a gray `plus` tile)
  ("Included as they're added."), the footer "Receiving reminders, and everything else, stays
  free.", then Buy Pro for $4.99 (`button-prominent`, the price from the App Store) and Restore
  Purchases (plain). The second row names no feature: it says only that later Pro features come
  with it (the developer, 2026-11-28, on this mockup).
- **No price:** while the App Store hasn't answered, Buy reads Buy Pro, dimmed. With no product
  (before #482 sets it up, or with the App Store out of reach) it stays dimmed and a line under it
  says "The price couldn't be loaded. Try again later."
- **A Buy or Restore that doesn't bring Pro** shows #475's message as an alert with OK: canceled,
  waiting for approval, failed, nothing to restore, restore failed. One that brings Pro shows the
  result, not a message (DESIGN.md: success is shown by its result).
- **Thank You:** a Pro owner sees the star tile, the heading Thank You and "Pro is yours." over the same two rows
  (Send to Everyone reads "Send reminders to all your Connections."), with no footer, Buy or Restore.
- **The Pro badge on Send To** (drawn for #477): on the New Reminder form's Send To, a Connection
  the person can't send to has a `Pro` capsule (caption, secondary text, gray border, as the
  strength badge) in place of a checkmark. Tapping it opens the Pro screen as a page of the sheet.
  The footer names the free connection: "Without Pro, you send to Maya Torres."
- **Choose Who to Send To** (drawn for #532): after losing Pro, a sheet says "Pro is no longer on
  this iPhone, so you can send reminders to one Connection. You still receive reminders from all of
  them.", lists the Connections to pick one, and offers Keep Sending to <name> (dimmed until one is
  picked), Get Pro (the Pro screen as a page of the sheet) and Not Now. Until a pick, every
  Connection on Send To has the Pro badge, and tapping one asks "Send to <name>?" with Keep Sending
  to <name>, Get Pro and Cancel.

Apple's own purchase sheet and sign-in prompt come between Buy or Restore and the result; the
mockup skips them, and the panel's two menus pick how they end. Nothing else changed.
