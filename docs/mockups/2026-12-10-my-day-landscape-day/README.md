# Nudge-inator iOS change mockup: My Day's day in landscape at the accessibility sizes

A change mockup for #598 (spec #590, Accessibility fixes), copied from the
[1.7.1 mockup](../1.7.1/README.md). It closes the Larger Text gap LT2 that #260 recorded: in
landscape My Day's day is the bar's subtitle, which stays small at every text size and shows no
Large Content Viewer.

Open [`index.html`](index.html) in a browser. The panel's **My Day's day in landscape at AX5
(#598)** buttons show today, tomorrow and an empty day in landscape at AX5.

## What changes from 1.7.1

- **Landscape at the accessibility sizes (AX1 to AX5):** the day (today's date, Yesterday,
  Tomorrow or a date) leaves the bar and is the first line of the list, at the text size, in the
  secondary grey, centered over the counts. It scrolls with the list, so the rows keep the room.
  Previous Day, Next Day, Today and Filter stay in the bar.
- **Portrait at every size, and landscape at the standard sizes:** as in 1.7.1, the day in the
  bar's subtitle in landscape.

- **Corrected here, the mockup's own drawing:** the bar's leading button (Today, Back) is centered
  with the trailing buttons at every text size. 1.7.1 drew it lower at the accessibility sizes,
  because its slot's line height grew with the text; iOS centers it.

Nothing else changed. The release's version mockup takes this in and this folder is deleted.
