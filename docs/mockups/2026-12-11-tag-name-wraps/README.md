# Nudge-inator iOS change mockup: the tag name wraps while it's typed

A change mockup for #602 (spec #590, Accessibility fixes), copied from the
[1.7.1 mockup](../1.7.1/README.md). It closes the Larger Text gap LT20 that #261 recorded: at the
largest text size in portrait, the New Tag and Rename Tag name field stays one line, so a long
name such as "Garden-and-balcony-chores" scrolls sideways and its start can't be seen.

Open [`index.html`](index.html) in a browser. The panel's **The tag name wraps while it's typed
(#602)** buttons show New Tag and Rename Tag at AX5 in portrait, and New Tag at AX5 in landscape,
each with a long name typed.

## What changes from 1.7.1

- **The name field wraps:** it grows onto more lines as the name gets longer, as a reminder's
  title does in the reminder form, still centered and semibold. A long name reads whole at every
  text size.
- **Still one word:** spaces, and a pasted line break, become hyphens as they're typed. Return
  saves, as Done does (and does nothing while Done is off); it never adds a line.
- **Unchanged:** the tile, the hint under the field, the error, and the sheet at the standard
  sizes and in landscape, where a name of ordinary length is one line, as before.

Nothing else changed. The release's version mockup takes this in and this folder is deleted.
