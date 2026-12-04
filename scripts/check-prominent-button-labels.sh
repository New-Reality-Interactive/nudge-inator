#!/usr/bin/env bash
# Fails on a system prominent button (.borderedProminent or .glassProminent) whose label doesn't
# use the shared label rule, .prominentButtonLabel() (#549): DESIGN.md's on-accent text on the
# filled button, or the secondary label while it's disabled (components/buttons.md). Without it the
# style drew the label white in dark mode, on the light dark-mode accent, on six buttons (#546, #547).
# Usage: scripts/check-prominent-button-labels.sh <dir>...
# Limits: it reads lines, not Swift. The style must come after its Button, and the rule anywhere
# between the nearest Button before the style and the style itself; a style set on a stack of
# buttons counts only the last. A `//` inside a string literal is taken for a comment, which can
# only cause a false failure, never hide one. A custom ButtonStyle (SmallProminentButtonStyle) sets
# its own colour and is the review's to catch.
set -uo pipefail

files=()
while IFS= read -r file; do files+=("$file"); done < <(find "$@" -name '*.swift' -type f | sort)
[ ${#files[@]} -eq 0 ] && exit 0

awk '
  FNR == 1 { inButton = 0; labelled = 0 }
  {
    code = $0
    sub(/\/\/.*/, "", code)
    # A Button opening, not a longer name that ends in Button (DestructiveSheetButton, SmallButtonBody).
    if (code ~ /(^|[^A-Za-z0-9_])Button[[:space:]]*[({]/) { inButton = 1; labelled = 0 }
    if (code ~ /\.prominentButtonLabel\(\)/) labelled = 1
    if (code ~ /\.buttonStyle\((\.(bordered|glass)Prominent|(Bordered|Glass)ProminentButtonStyle\()/) {
      if (!inButton || !labelled) {
        printf "FAIL: %s:%d styles a filled accent button whose label does not call .prominentButtonLabel() (DESIGN.md, on-accent text; #549)\n", FILENAME, FNR > "/dev/stderr"
        failed = 1
      }
      inButton = 0; labelled = 0
    }
  }
  END { exit failed }
' "${files[@]}"
