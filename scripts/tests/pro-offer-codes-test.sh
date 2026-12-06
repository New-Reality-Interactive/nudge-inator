#!/usr/bin/env bash
# Tests scripts/pro-offer-codes.py's ledger (#543): giving testers their Pro codes and marking
# them used. Needs no App Store Connect key and never touches the real ledger, so CI runs it too
# (scripts/test.sh).
set -uo pipefail
cd "$(dirname "$0")/../.."

failures=0
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export NUDGE_CODES_LEDGER="$work/codes.csv"
codes() { python3 -I scripts/pro-offer-codes.py "$@" 2>&1; }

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

expect "give without a ledger says to create the codes first" \
  "ERROR: no codes yet: run 'python3 -I scripts/pro-offer-codes.py create' first" \
  "$(codes give "Maya Torres")"

cat > "$NUDGE_CODES_LEDGER" <<'EOF'
code,expires,tester,given,used,link
AAAAAAAAAAAAAAAAA1,2027-03-31,,,,https://apps.apple.com/redeem?ctx=offercodes&id=1&code=AAAAAAAAAAAAAAAAA1
AAAAAAAAAAAAAAAAA2,2027-03-31,,,,
EOF

out="$(codes give "Maya Torres")"
expect "give hands out the first free code, with its expiry date" \
  "Maya Torres: AAAAAAAAAAAAAAAAA1 (redeem by 2027-03-31)" "$(echo "$out" | head -1)"
expect "give prints the code's redeem link beneath it" \
  "  https://apps.apple.com/redeem?ctx=offercodes&id=1&code=AAAAAAAAAAAAAAAAA1" "$(echo "$out" | sed -n 2p)"
expect "give records the tester and today's date" \
  "AAAAAAAAAAAAAAAAA1,2027-03-31,Maya Torres,$(date +%F),,https://apps.apple.com/redeem?ctx=offercodes&id=1&code=AAAAAAAAAAAAAAAAA1" "$(sed -n 2p "$NUDGE_CODES_LEDGER")"

expect "give to the same tester again repeats their code instead of using another" \
  "Maya Torres already has AAAAAAAAAAAAAAAAA1 (redeem by 2027-03-31)" "$(codes give "maya torres" | head -1)"
expect "a code without a link prints no link line" "Sam Lee: AAAAAAAAAAAAAAAAA2 (redeem by 2027-03-31)" "$(codes give "Sam Lee")"

expect "give with an empty name is refused" "ERROR: give needs the tester's name" "$(codes give "  ")"

expect "give when every code is taken says so" \
  "ERROR: every code has been given out; make more with 'create'" "$(codes give "Ana Ruiz")"

expect "used by tester name marks their code used" \
  "Maya Torres: AAAAAAAAAAAAAAAAA1 marked used" "$(codes used "Maya Torres")"
expect "used records today's date" \
  "AAAAAAAAAAAAAAAAA1,2027-03-31,Maya Torres,$(date +%F),$(date +%F),https://apps.apple.com/redeem?ctx=offercodes&id=1&code=AAAAAAAAAAAAAAAAA1" "$(sed -n 2p "$NUDGE_CODES_LEDGER")"
expect "used by code works too" \
  "Sam Lee: AAAAAAAAAAAAAAAAA2 marked used" "$(codes used aaaaaaaaaaaaaaaaa2)"
expect "used for someone with no code is refused" \
  "ERROR: no code given to or matching 'Ana Ruiz'" "$(codes used "Ana Ruiz")"

expect "list shows the totals, then each given code" \
  "2 codes: 2 given, 2 used, 0 free
Maya Torres         AAAAAAAAAAAAAAAAA1  given $(date +%F)  used $(date +%F)
Sam Lee             AAAAAAAAAAAAAAAAA2  given $(date +%F)  used $(date +%F)" "$(codes list)"

expect "create refuses while the ledger already holds codes" \
  "ERROR: $NUDGE_CODES_LEDGER already holds 2 codes; give those out first" "$(codes create)"

expect "an unknown command shows the usage" \
  "ERROR: usage: python3 -I scripts/pro-offer-codes.py create [--count N] [--expires YYYY-MM-DD] [--yes] | give <tester> | used <tester or code> | list" \
  "$(codes nonsense)"

# The codes Apple downloads: production rows carry a redeem link after the code, sandbox rows don't.
parse() {
  python3 -I -c 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("codes", "scripts/pro-offer-codes.py")
module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
for code, link in module.parse_values(sys.stdin.read()): print(code, link or "-")'
}
expect "a production download keeps each code with its redeem link" \
  "BBBBBBBBBBBBBBBBB1 https://apps.apple.com/redeem?ctx=offercodes&id=1&code=BBBBBBBBBBBBBBBBB1
BBBBBBBBBBBBBBBBB2 https://apps.apple.com/redeem?ctx=offercodes&id=1&code=BBBBBBBBBBBBBBBBB2" \
  "$(printf 'BBBBBBBBBBBBBBBBB1,https://apps.apple.com/redeem?ctx=offercodes&id=1&code=BBBBBBBBBBBBBBBBB1\r\nBBBBBBBBBBBBBBBBB2,https://apps.apple.com/redeem?ctx=offercodes&id=1&code=BBBBBBBBBBBBBBBBB2\r\n' | parse)"
expect "a sandbox download, codes alone, keeps each code" \
  "CCCCCCCCCCCCCCCCC1 -
CCCCCCCCCCCCCCCCC2 -" "$(printf 'CCCCCCCCCCCCCCCCC1\nCCCCCCCCCCCCCCCCC2\n\n' | parse)"

[ "$failures" -eq 0 ] || { echo "$failures pro-offer-codes test(s) failed" >&2; exit 1; }
echo "pro-offer-codes tests passed"
