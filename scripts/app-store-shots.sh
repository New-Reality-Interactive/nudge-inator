#!/usr/bin/env bash
# The App Store screenshots for a release (#534): the product page's iPhone set, taken by the
# screenshots harness's `testAppStoreShots` (scripts/screenshots/) from the same day as the website
# screenshots (scripts/site-shots.sh), on the iPhone 15 simulator with iOS 27.2 in portrait, at
# 8:20 AM with the status bar overridden. The iPhone 15's screen is 1179 x 2556, one of the sizes
# App Store Connect requires (iPhone with Dynamic Island, medium display), but XCTest saves it one
# pixel narrower, so each image is scaled to that size; the script then checks each one's size and
# that it has no alpha channel, which App Store Connect refuses. Written to
# docs/screenshots/app-store-<version>/ (git-ignored) as <n>-<name>.png, in the order they go on the
# product page. The developer uploads them.
# Usage: scripts/app-store-shots.sh <version>
set -uo pipefail
cd "$(dirname "$0")/.."
version="${1:?usage: scripts/app-store-shots.sh <version>, such as 1.7.0}"
simulator="iPhone 15 - iOS 27.2"
width=1179
height=2556
raw="docs/screenshots/app-store-$version-raw"
dest="docs/screenshots/app-store-$version"
source scripts/screenshots-simulator.sh

rm -rf "$raw" "$dest"
SIMULATORS="$simulator" SHOTS_VARIANTS=portrait SHOTS_TESTS="testAppStoreShots" SHOTS_NOW=08:20 SHOTS_OUT="$raw" scripts/screenshots.sh || exit 1
shots=("$raw/$simulator/portrait"/app-store-*.png)
[ -e "${shots[0]}" ] || { echo "FAIL: the run saved no app-store-*.png in $raw/$simulator/portrait"; exit 1; }

mkdir -p "$dest"
failed=0
for shot in "${shots[@]}"; do
  name="$(basename "$shot")"
  out="$dest/${name#app-store-}"
  sips -z "$height" "$width" "$shot" --out "$out" > /dev/null || exit 1
  size="$(sips -g pixelWidth -g pixelHeight "$out" | awk '/pixelWidth/ { w=$2 } /pixelHeight/ { h=$2 } END { print w "x" h }')"
  alpha="$(sips -g hasAlpha "$out" | awk '/hasAlpha/ { print $2 }')"
  if [ "$alpha" = yes ]; then
    # Flattened through JPEG, which has no alpha channel, then back to PNG. JPEG is lossy, so it
    # says so: look at that image's text before uploading it.
    echo "note: $out had an alpha channel; flattened through JPEG (lossy)"
    sips -s format jpeg -s formatOptions best "$out" --out "$out.jpg" > /dev/null &&
      sips -s format png "$out.jpg" --out "$out" > /dev/null && rm "$out.jpg"
    alpha="$(sips -g hasAlpha "$out" | awk '/hasAlpha/ { print $2 }')"
  fi
  if [ "$size" != "${width}x$height" ] || [ "$alpha" = yes ]; then
    echo "FAIL: $out is $size, alpha $alpha (needs ${width}x$height, no alpha)"
    failed=1
  fi
done
[ "$failed" = 0 ] || exit 1
rm -rf "$raw"
echo "App Store screenshots (${width} x $height): $dest"
ls "$dest"
