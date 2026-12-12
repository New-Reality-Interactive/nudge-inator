#!/usr/bin/env bash
# Tests SHOTS_CONTRAST=1 in scripts/screenshots.sh (#596): Increase Contrast, Bold Text and Reduce
# Transparency are switched on for the walk on every simulator, and each simulator's accessibility
# preferences are put back afterwards, Increase Contrast off after a restart, whether the run
# passed, failed or was stopped. Runs the real script over stand-ins for xcrun, xcodebuild and
# xcodegen, so it needs no simulator and CI runs it too (scripts/test.sh).
set -uo pipefail
cd "$(dirname "$0")/../.."

failures=0
work="$(mktemp -d)"
trap 'rm -rf "$work"; rm -f .build/test-logs/screenshots-Stub*' EXIT

# expect <description> <expected output> <actual output>
expect() {
  if [ "$2" = "$3" ]; then
    echo "ok: $1"
  else
    echo "FAIL: $1" >&2
    printf '  expected:\n%s\n  got:\n%s\n' "$2" "$3" >&2
    failures=$((failures + 1))
  fi
}

a=AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA
b=BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB
stub="$work/stub"
mkdir -p "$stub/bin"

cat > "$stub/bin/xcodegen" <<'EOF'
#!/bin/bash
EOF

# simctl records its arguments and keeps each simulator's com.apple.Accessibility preferences in
# "$STUB_DIR/prefs-<udid>", one "<key> = <value>;" line each, as `defaults read` prints them.
# `defaults import` merges, as the real one does (checked on the iOS 27.2 simulator): keys the
# import lacks stay. Increase Contrast reads from DarkenSystemColors, unless STUB_STUCK_CONTRAST
# names the simulator, which then always reads enabled. Both simulators start shut down.
cat > "$stub/bin/xcrun" <<EOF
#!/bin/bash
echo "\$*" >> "\$STUB_DIR/simctl.log"
prefs="\$STUB_DIR/prefs-\$3"
set_key() { grep -v "^ *\$1 = " "\$prefs" > "\$prefs.new"; echo "    \$1 = \$2;" >> "\$prefs.new"; sort -o "\$prefs" "\$prefs.new"; rm "\$prefs.new"; }
case "\$*" in
  "simctl list devices"*)
    echo "    Stub A ($a) (Shutdown)"
    echo "    Stub B ($b) (Shutdown)" ;;
  "simctl ui "*" content_size") echo large ;;
  "simctl ui "*" appearance") echo light ;;
  "simctl ui "*" increase_contrast")
    if [ "\${STUB_STUCK_CONTRAST:-}" = "\$3" ] || grep -q "^ *DarkenSystemColors = 1;" "\$prefs"; then echo enabled; else echo disabled; fi ;;
  "simctl ui "*" increase_contrast enabled") set_key DarkenSystemColors 1; set_key PointerIncreasedContrastEnabled 1 ;;
  "simctl ui "*" increase_contrast disabled") set_key DarkenSystemColors 0; set_key PointerIncreasedContrastEnabled 0 ;;
  "simctl spawn "*" defaults read com.apple.Accessibility") echo "{"; cat "\$prefs"; echo "}" ;;
  "simctl spawn "*" defaults read com.apple.Accessibility "*) grep "^ *\$7 = " "\$prefs" | sed 's/.* = \(.*\);/\1/' | grep . || exit 1 ;;
  "simctl spawn "*" defaults write com.apple.Accessibility "*" -bool true") set_key "\$7" 1 ;;
  "simctl spawn "*" defaults delete com.apple.Accessibility "*) grep -v "^ *\$7 = " "\$prefs" > "\$prefs.new"; mv "\$prefs.new" "\$prefs" ;;
  "simctl spawn "*" defaults export com.apple.Accessibility -") cat "\$prefs" ;;
  "simctl spawn "*" defaults import com.apple.Accessibility -")
    while IFS= read -r line; do key="\${line%% = *}"; key="\${key## }"; value="\${line#* = }"; set_key "\${key// /}" "\${value%;}"; done ;;
esac
exit 0
EOF

# xcodebuild notes each simulator's preferences while its walk runs, then runs the file
# "<a or b>-<variant>" in $STUB_DIR, if there is one.
cat > "$stub/bin/xcodebuild" <<EOF
#!/bin/bash
case "\$*" in *build-for-testing*) exit 0 ;; esac
case "\$*" in *id=$a*) lane=a udid=$a ;; *) lane=b udid=$b ;; esac
variant="\$(basename "\$TEST_RUNNER_SHOTS_DIR")"
cp "\$STUB_DIR/prefs-\$udid" "\$STUB_DIR/during-\$lane-\$variant"
[ ! -f "\$STUB_DIR/\$lane-\$variant" ] || source "\$STUB_DIR/\$lane-\$variant"
EOF
chmod +x "$stub/bin/"*

# Each simulator starts with preferences that hold one of the keys the run sets, at another value,
# and lack the rest, so a restore has to write one back and delete the others.
starting_prefs='    AXSDidResetD22Preferences = 1;
    EnhancedTextLegibilityEnabled = 0;
    ReduceMotionEnabled = 1;'
reset_stub() {
  rm -rf "$stub"/simctl.log "$stub"/during-* "$stub"/[ab]-* "$work/metrics"
  printf '%s\n' "$starting_prefs" > "$stub/prefs-$a"
  printf '%s\n' "$starting_prefs" > "$stub/prefs-$b"
}

# Starts the real script over the stand-ins in the background, with any VAR=value arguments. Sets
# $shots_pid.
start_shots() {
  env PATH="$stub/bin:$PATH" STUB_DIR="$stub" NUDGE_METRICS_DIR="$work/metrics" SIMULATORS="Stub A;Stub B" SHOTS_OUT="$work/out" SHOTS_LEDGER="$work/ledger" \
    SHOTS_VARIANTS="portrait" "$@" scripts/screenshots.sh > "$work/output" 2>&1 &
  shots_pid=$!
}

# Runs the real script over the stand-ins, with any VAR=value arguments. Sets $status.
run_shots() {
  start_shots "$@"
  wait "$shots_pid"
  status=$?
}

# The value of the key $2 in the preferences file $1, or "missing".
value() { sed -n "s/^ *$2 = \(.*\);/\1/p" "$1" | grep . || echo missing; }

# expect_on <description> <lane>: the three settings were on while that lane's walk ran.
expect_on() {
  local during="$stub/during-$2-portrait"
  expect "$1: Increase Contrast on" "1" "$(value "$during" DarkenSystemColors)"
  expect "$1: Bold Text on" "1" "$(value "$during" EnhancedTextLegibilityEnabled)"
  expect "$1: Reduce Transparency on" "1" "$(value "$during" EnhancedBackgroundContrastEnabled)"
}

# The simctl commands for the simulator $1 after its last preferences change, with the UDID taken
# out: what restarted it and read Increase Contrast back.
after_restore() {
  awk -v udid="$1" 'index($0, udid) { sub(" " udid, ""); lines[++n] = $0; if ($0 ~ /defaults (import|delete|read com.apple.Accessibility$)|increase_contrast disabled/) last = n }
    END { for (i = last + 1; i <= n; i++) print lines[i] }' "$stub/simctl.log"
}

# expect_restored <description>: on both simulators, the preferences are as they started, and the
# simulator was restarted, Increase Contrast read back, and shut down as it was found.
expect_restored() {
  local udid
  for udid in "$a" "$b"; do
    expect "$1: preferences put back on $udid" "$starting_prefs" "$(cat "$stub/prefs-$udid")"
    expect "$1: restarted, Increase Contrast read, shut down on $udid" "simctl shutdown
simctl boot
simctl bootstatus -b
simctl ui increase_contrast
simctl shutdown" "$(after_restore "$udid")"
  done
}

reset_stub
run_shots SHOTS_CONTRAST=1
expect "a settings-on run passes" "0" "$status"
expect_on "simulator A" a
expect_on "simulator B" b
expect_restored "after a pass"

reset_stub
{ echo 'sleep 1'; echo "echo '/Users/x/ShotsUITests.swift:1: error: -[NudgeShotsUITests.ShotsUITests testBad] : failed - No button'"; echo 'sleep 20'; } > "$stub/a-portrait"
echo 'sleep 20' > "$stub/b-portrait"
run_shots SHOTS_CONTRAST=1
expect "a failed test still fails a settings-on run" "1" "$status"
expect_restored "after a failure"

reset_stub
echo 'sleep 20' > "$stub/a-portrait"
echo 'sleep 20' > "$stub/b-portrait"
start_shots SHOTS_CONTRAST=1
for _ in $(seq 50); do [ -f "$stub/during-a-portrait" ] && [ -f "$stub/during-b-portrait" ] && break; /bin/sleep 0.2; done
kill -TERM "$shots_pid" # a background job here ignores SIGINT; the script traps TERM the same way
wait "$shots_pid"
expect "a stopped settings-on run says so" "143" "$?"
expect_restored "after a stop"

reset_stub
echo 'echo "    SomethingElse = 1;" >> "$STUB_DIR/prefs-$udid"' > "$stub/a-portrait"
run_shots SHOTS_CONTRAST=1
expect "preferences that don't match afterwards fail the run" "1" "$status"
expect "and the run says where, with the difference" "1" \
  "$(grep -c "^FAIL: the accessibility preferences of $a don't match" "$work/output")"
expect "the difference names the key" "1" "$(grep -c '^> *SomethingElse = 1;' "$work/output")"
expect "the simulator is still restarted, Increase Contrast read, and shut down as it was found" "simctl shutdown
simctl boot
simctl bootstatus -b
simctl ui increase_contrast
simctl shutdown" "$(after_restore "$a")"

reset_stub
run_shots SHOTS_CONTRAST=1 STUB_STUCK_CONTRAST="$b"
expect "Increase Contrast still on after the restart fails the run" "1" "$status"
expect "and the run says where" "1" "$(grep -c "^FAIL: Increase Contrast reads \"enabled\" on $b after the restart" "$work/output")"

reset_stub
run_shots
expect "a default run passes" "0" "$status"
expect "a default run touches no accessibility setting" "0" "$(grep -c 'defaults\|increase_contrast' "$stub/simctl.log")"
expect "and its preferences stay as they were" "$starting_prefs" "$(cat "$stub/prefs-$a")"

[ "$failures" -eq 0 ] || { echo "FAIL: $failures check(s)" >&2; exit 1; }
echo "PASS: the screenshot walk with Increase Contrast, Bold Text and Reduce Transparency on"
