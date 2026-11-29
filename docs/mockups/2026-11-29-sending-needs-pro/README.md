# Nudge-inator iOS mockup: sending needs Pro

A change mockup for #540 (spec #474, `pro-unlock`): a copy of the
[Pro screen mockup](../2026-11-28-pro-screen/README.md) where sending reminders and Invites needs
Pro and anyone can receive. It replaces that mockup's one free Connection and its Choose Who to
Send To sheet (#532, closed as not planned). The Pro screen's new words are #541's, drawn here and
built there.

Open [`index.html`](index.html) in a browser. It's a single file with no dependencies. The panel's
**Sending needs Pro (#540)** group jumps to each state; everything also works by tapping. The
mockup starts without Pro.

## What changed since the Pro screen mockup

- **Send To without Pro:** on the New Reminder form's Send To page, every Connection has the `Pro`
  capsule in place of a checkmark, and the footer is one line: "Sending reminders needs Pro. You
  can still receive them." VoiceOver reads each row as "<name>, Pro" with that line as its hint.
  Tapping a row opens the Pro screen as a page of the sheet.
- **Invite without Pro:** Invite Someone New, on the form's Send To row (no one connected) and on
  the Send To page, and every other Invite (Sharing's Invite Someone, Invite Again), opens the Pro
  screen in its own sheet with Cancel and sends no Invite. From the form, Cancel goes back to the
  form. Buying or restoring Pro there turns the sheet into Invite Someone.
- **Changing a sent reminder without Pro:** Save opens the Pro screen as a page of the form, with
  Back to Edit Reminder. Delete, Disconnect, accepting an Invite and receiving stay free.
- **Losing Pro** (an Apple refund, or leaving the family) is the same as never having had it: no
  sheet and no question. The Choose Who to Send To sheet and its controls are gone.
- **The Pro screen (#541's words):** the first row is Send Reminders, "Send reminders and Invites
  to your Connections.", the same with or without Pro. The footer, without Pro, says "Your own
  reminders and the ones you receive stay free." (the developer, 2026-11-29: "everything else"
  was too broad, since later Pro features will come).
- **With Pro:** Send To is as before: "Choose one or more people. Each gets their own copy, at this
  strength, and it won't nudge you."

Nothing else changed.
