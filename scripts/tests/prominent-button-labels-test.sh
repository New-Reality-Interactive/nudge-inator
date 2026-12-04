#!/usr/bin/env bash
# Tests scripts/check-prominent-button-labels.sh (#549) over temporary Swift files. Needs no
# simulator or build, so CI runs it too (scripts/test.sh).
set -uo pipefail
cd "$(dirname "$0")/../.."
script="$PWD/scripts/check-prominent-button-labels.sh"

failures=0
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# expect_fail <description> <expected text in output> <swift line>...
expect_fail() {
  local description="$1" expected="$2"; shift 2
  printf '%s\n' "struct V {" "$@" "}" > "$work/V.swift"
  out="$("$script" "$work" 2>&1)"; status=$?
  if [ "$status" -ne 0 ] && grep -qF "$expected" <<<"$out"; then echo "ok: $description"
  else echo "FAIL: $description (status $status): $out" >&2; failures=$((failures + 1)); fi
}
# expect_pass <description> <swift line>...
expect_pass() {
  local description="$1"; shift
  printf '%s\n' "struct V {" "$@" "}" > "$work/V.swift"
  out="$("$script" "$work" 2>&1)"; status=$?
  if [ "$status" -eq 0 ]; then echo "ok: $description"
  else echo "FAIL: $description (status $status): $out" >&2; failures=$((failures + 1)); fi
}

expect_pass "a label using the shared rule passes" \
  '    Button(action: done) {' \
  '        Text("Done")' \
  '            .prominentButtonLabel()' \
  '            .frame(maxWidth: .infinity)' \
  '    }' \
  '    .buttonStyle(.borderedProminent)'
expect_fail "a label without the rule fails, naming file and line" "V.swift:7" \
  '    Button(action: done) {' \
  '        Text("Done")' \
  '            .frame(maxWidth: .infinity)' \
  '    }' \
  '    .controlSize(.large)' \
  '    .buttonStyle(.borderedProminent)'
expect_fail "a colour set by hand instead of the rule fails" "V.swift:6" \
  '    Button(action: done) {' \
  '        Text("Done").foregroundStyle(Color.onAccent)' \
  '    }' \
  '    .tint(.accentColor)' \
  '    .buttonStyle(.borderedProminent)'
expect_fail "the rule on an earlier button doesn't count for the next" "V.swift:9" \
  '    Button(action: one) {' \
  '        Text("One").prominentButtonLabel()' \
  '    }' \
  '    .buttonStyle(.borderedProminent)' \
  '    Button(action: two) {' \
  '        Text("Two")' \
  '    }' \
  '    .buttonStyle(.borderedProminent)'
expect_pass "a destructive one with its role passes" \
  '    Button(role: .destructive, action: action) {' \
  '        title' \
  '            .prominentButtonLabel()' \
  '    }' \
  '    .buttonStyle(.borderedProminent)' \
  '    .tint(Color.negative)'
expect_pass "a trailing-closure label passes" \
  '    Button {' \
  '        Task { await invite() }' \
  '    } label: {' \
  '        HStack { if busy { ProgressView() }; Text("Invite") }' \
  '            .prominentButtonLabel()' \
  '    }' \
  '    .buttonStyle(.borderedProminent)'
expect_fail "the glass prominent style is held to it too" "V.swift:5" \
  '    Button("Go", action: go)' \
  '        .frame(maxWidth: .infinity)' \
  '        // .prominentButtonLabel() in a comment does not count' \
  '    .buttonStyle(.glassProminent)'
expect_fail "the style spelled as a type is held to it too" "V.swift:4" \
  '    Button("Go", action: go)' \
  '    // a comment' \
  '    .buttonStyle(BorderedProminentButtonStyle())'
expect_fail "a prominent style on something that isn't a button fails" "V.swift:4" \
  '    VStack { Text("Hi") }' \
  '    .prominentButtonLabel()' \
  '    .buttonStyle(.borderedProminent)'
expect_pass "a type whose name ends in Button isn't taken for one" \
  '    Button(action: done) {' \
  '        Text("Done").prominentButtonLabel()' \
  '    }' \
  '    DestructiveSheetButton(action: go, title: Text("Go"))' \
  '    SmallButtonBody(configuration: c)' \
  '    .buttonStyle(.borderedProminent)'
expect_pass "a bordered button isn't held to it" \
  '    Button("Later", action: later)' \
  '    .buttonStyle(.bordered)'
expect_pass "a comment naming the style passes" \
  '    /// The label of a system prominent button (`.buttonStyle(.borderedProminent)`).'

[ "$failures" -eq 0 ]
