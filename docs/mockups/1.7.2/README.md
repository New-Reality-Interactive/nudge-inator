# Nudge-inator iOS mockup: 1.7.2

The app as built at 1.7.2 (`v1.7.2`): the [1.7.1 mockup](../1.7.1/README.md), then
`accessibility-fixes` (spec #590), taking in the change mockups of #598 and #602. Frozen.

Open [`index.html`](index.html) in a browser. It's a single file with no dependencies. The panel's
**The tag name wraps while it's typed (#602)** and **My Day's day in landscape at AX5 (#598)**
buttons show those two changes.

## What changed since 1.7.1

- **My Day's day in landscape at the accessibility sizes (AX1 to AX5)** (#598): the day leaves the
  bar's subtitle and is the first line of the list, at the text size, in the secondary grey,
  centered over the counts. It scrolls with the list. Previous Day, Next Day, Today and Filter stay
  in the bar. Portrait, and landscape at the standard sizes, are as in 1.7.1. The bar's leading
  button (Today, Back) is drawn centered with the trailing buttons at every text size.
- **The tag name wraps while it's typed** (#602): New Tag and Rename Tag's name field grows onto
  more lines as the name gets longer, as a reminder's title does. A tag is still one word (spaces
  and a pasted line break become hyphens), and Return saves and never adds a line.
- **Use for All Reminders** (#601): the question names the chosen sound, such as "Use Chime for All
  Reminders?". The mockup always drew it so; the app showed raw system text in 1.7.1.

## What the app does that the mockup doesn't draw

Decided by the developer on 2026-12-12: these stay as README lines, with no drawing.

- **Reduce Motion** (#605): with it on, a My Day day change (Previous Day, Next Day, Today) and a
  row that leaves the Reminders or Tags list cross-fade instead of sliding or closing up. The
  mockup only skips its slide and its row animations when the browser asks for less motion; it
  draws no cross-fade and has no control for it.
- **Press highlight** (#619, #622): in the dark appearance with Increase Contrast on, a form row
  that acts as a button (a suggested person and Send With on Invite Someone, and the rows in
  Settings, a reminder's details and a connection's page) shows a press highlight. The mockup
  draws no pressed state.
- **Contrast fixes** (#609, #610, #611): My Day's zero counts, the Quiet Hours hint, a suggested
  person's address and the tutorial step numbers are readable at 4.5:1 or better. Design tokens
  and colors only; `docs/design/DESIGN.md` holds the values.

Nothing else changed.

## Checked against the app

Before release (`docs/agents/release.md`, the drift check): the screenshots harness's full walk on
the iPhone 15 simulator, iOS 27.2, portrait, 332 shots, exit 0. `as-built/` holds four as small
reference images: My Day's zero counts and the tutorials' step numbers in the dark appearance, Tags'
Rename Tag, and the Use for All Reminders question.

- **No app divergence.** Each shot was compared with 1.7.1's walk under the same name, below the
  status bar: 129 are pixel-identical. Six shots are new for this version (zero counts, step
  numbers and an empty Quiet Hours, in light and dark). Four tutorial shots have a scroll page more
  or fewer (the walk stopped paging at another point; the content is the same). Of the 197 that
  differ, the rest follow the walk's clock (it runs at the simulator's time, not the mockup's 8:20 AM): times,
  dates and which reminders are nudging, chiefly My Day, Reminders and details. Side by side with
  the mockup, the screens 1.7.2 touches match: New Tag, Rename Tag, My Day, Now, Quiet Hours,
  How Quiet Hours Work and the tutorials. The Use for All Reminders question reads as the mockup's
  does; its sound and reminder count differ only because the walk's data does.
- **Closed since 1.7.1:** the Relentless form's second page repeated the first in 1.7.1's walk; in
  this walk pages 1 to 4 each differ and match the form.
- **The Now card in landscape at the accessibility sizes** (#599): the mockup's cards never clip a
  title, and the app's as-built shots from #599's check (`docs/screenshots/599-fixed`) show the
  whole title wrapped, as the mockup's wrap does. No divergence, and no mockup change.
- **Not compared:** landscape, the largest text size, Reduce Motion and the Increase Contrast press
  highlight; they stay the phone check's, and the README lines above say what the mockup doesn't
  draw. The walk draws no keyboard-wrapped tag name over several lines.
