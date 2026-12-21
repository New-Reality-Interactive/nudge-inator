#!/usr/bin/env bash
# Tests SHOTS_AUDIT=1 in scripts/screenshots.sh (#269): the accessibility audit runs as its own pass
# over the walk's UI tests, and only when asked, so the walk itself is unchanged. Runs the real
# script over stand-ins for xcrun, xcodebuild and xcodegen, so it needs no simulator and CI runs it
# too (scripts/test.sh).
set -uo pipefail
cd "$(dirname "$0")/../.."

failures=0
work="$(mktemp -d)"
today="$(date +%F)" # the pass's default folder is in the repository: removed on exit, even after a failure
trap 'rm -rf "$work"; rm -f .build/test-logs/screenshots-Stub*
  rmdir "docs/screenshots/$today-audit/Stub A/portrait" "docs/screenshots/$today-audit/Stub A" \
    "docs/screenshots/$today-audit" 2> /dev/null' EXIT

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
stub="$work/stub"
mkdir -p "$stub/bin"

cat > "$stub/bin/xcodegen" <<'EOF'
#!/bin/bash
EOF

cat > "$stub/bin/xcrun" <<EOF
#!/bin/bash
case "\$*" in
  "simctl list devices"*) echo "    Stub A ($a) (Shutdown)" ;;
  "simctl ui "*" content_size") echo large ;;
  "simctl ui "*" appearance") echo light ;;
esac
exit 0
EOF

# xcodebuild notes where the walk was told to write and whether it was told to audit, then runs
# the file "a-<variant>" in \$STUB_DIR, if there is one.
cat > "$stub/bin/xcodebuild" <<'EOF'
#!/bin/bash
case "$*" in *build-for-testing*) exit 0 ;; esac
variant="$(basename "$TEST_RUNNER_SHOTS_DIR")"
echo "audit=${TEST_RUNNER_SHOTS_AUDIT:-} dir=$TEST_RUNNER_SHOTS_DIR" >> "$STUB_DIR/runs"
[ ! -f "$STUB_DIR/a-$variant" ] || source "$STUB_DIR/a-$variant"
EOF
chmod +x "$stub/bin/"*

reset_stub() { rm -rf "$stub"/runs "$stub"/a-* "$work/metrics"; }

# Runs the real script over the stand-ins, with any VAR=value arguments. Sets $status.
run_shots() {
  env PATH="$stub/bin:$PATH" STUB_DIR="$stub" NUDGE_METRICS_DIR="$work/metrics" SIMULATORS="Stub A" \
    SHOTS_LEDGER="$work/ledger" SHOTS_VARIANTS="portrait" "$@" scripts/screenshots.sh > "$work/output" 2>&1
  status=$?
}

reset_stub
run_shots SHOTS_OUT="$work/out"
expect "a default run passes" "0" "$status"
expect "a default run doesn't audit" "audit= dir=$work/out/Stub A/portrait" "$(cat "$stub/runs")"

reset_stub
run_shots SHOTS_OUT="$work/out" SHOTS_AUDIT=1
expect "an audit pass passes when no test fails" "0" "$status"
expect "an audit pass tells the walk's tests to audit" "audit=1 dir=$work/out/Stub A/portrait" "$(cat "$stub/runs")"

reset_stub
run_shots SHOTS_AUDIT=1
expect "an audit pass writes to its own folder by default, not the walk's" \
  "audit=1 dir=$PWD/docs/screenshots/$today-audit/Stub A/portrait" "$(cat "$stub/runs")"

# A test that passed in the walk hasn't been audited: a resumed pass runs it.
reset_stub
run_shots SHOTS_OUT="$work/out" SHOTS_TESTS="testOne"
echo 'echo "Test Case '\''-[NudgeShotsUITests.ShotsUITests testOne]'\'' passed (1.000 seconds)."' > "$stub/a-portrait"
run_shots SHOTS_OUT="$work/out" SHOTS_TESTS="testOne"
rm -f "$stub/runs"
run_shots SHOTS_OUT="$work/out" SHOTS_TESTS="testOne" SHOTS_AUDIT=1 SHOTS_RESUME=1
expect "a pass doesn't resume from the walk's ledger" "audit=1 dir=$work/out/Stub A/portrait" "$(cat "$stub/runs" 2> /dev/null)"

# Nor does a walk resume from a pass's ledger: the pass's test ran with audits the walk doesn't.
rm -f "$stub/runs"
run_shots SHOTS_OUT="$work/out" SHOTS_TESTS="testOne" SHOTS_RESUME=1
expect "a walk doesn't resume from a pass's ledger" "audit= dir=$work/out/Stub A/portrait" "$(cat "$stub/runs" 2> /dev/null)"

# An issue fails the pass, and the run's end lists it with its screen, type and element.
reset_stub
echo "echo '/Users/x/ShotsUITests.swift:1: error: -[NudgeShotsUITests.ShotsUITests testTags] : failed - Audit: tags-2: Contrast failed (contrast), element: \"#home\"'" > "$stub/a-portrait"
run_shots SHOTS_OUT="$work/out" SHOTS_AUDIT=1
expect "an audit issue fails the pass" "1" "$status"
expect "the run lists the issue" "1" \
  "$(grep -c '^\[Stub A\] Audit: tags-2: Contrast failed (contrast), element: "#home" in portrait$' "$work/output")"

# A pass runs every test, so its end lists every issue: a failed test doesn't stop the next variant.
reset_stub
echo "echo '/Users/x/ShotsUITests.swift:1: error: -[NudgeShotsUITests.ShotsUITests testTags] : failed - Audit: tags-2: Contrast failed (contrast), element: \"#home\"'" > "$stub/a-portrait"
run_shots SHOTS_OUT="$work/out" SHOTS_AUDIT=1 SHOTS_VARIANTS="portrait landscape"
expect "a pass keeps going past a failed test" "audit=1 dir=$work/out/Stub A/portrait
audit=1 dir=$work/out/Stub A/landscape" "$(cat "$stub/runs")"

# The pass's one list of shots with something open (#270) names shots the walk takes: a renamed
# shot would leave its old name here, and the pass would run dynamicType and textClipped over the
# open menu, closing it.
walk=scripts/screenshots/UITests/ShotsUITests.swift
listed="$(sed -n '/shotsWithSomethingOpen: \[String: OpenOnScreen\] = \[/,/^    \]/p' "$walk" | grep -o '"[^"]*": \.' | cut -d'"' -f2)"
expect "the list of shots with something open isn't empty" "1" "$([ -n "$listed" ] && echo 1)"
unshot=""
for name in $listed; do
  grep -qF "shot(\"$name\"" "$walk" || unshot+="$name "
done
expect "every shot listed with something open is a shot the walk takes" "" "$unshot"

[ "$failures" -eq 0 ] || { echo "FAIL: $failures check(s)" >&2; exit 1; }
echo "PASS: the audit pass runs only when asked"
