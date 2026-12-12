#!/usr/bin/env bash
# Contract test: review anchors (report-verdict.sh flags, validate-report.sh check).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RV="$REPO_ROOT/agent-agnostic/hooks/report-verdict.sh"
VR="$REPO_ROOT/agent-agnostic/hooks/validate-report.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

SHA_A=$(printf 'a%.0s' $(seq 1 40))
SHA_B=$(printf '1b%.0s' $(seq 1 20))

OUT="" ERR="" CODE=0
run() {
  local o e
  o=$(mktemp -p "$SCRATCH"); e=$(mktemp -p "$SCRATCH")
  "$@" </dev/null >"$o" 2>"$e"
  CODE=$?
  OUT=$(cat "$o"); ERR=$(cat "$e")
}

fresh() { mktemp -u -p "$SCRATCH" report.XXXXXX.md; }

after_nb() { grep -A2 -E '^non-blocking: 0$' "$1" | sed -n "${2}p"; }

# ---------------------------------------------------------------- P1a
f=$(fresh)
run "$RV" "$f" ready proceed 0 0 --base-sha "$SHA_A" --head-sha "$SHA_B"
if [ "$CODE" -eq 0 ] && [ -f "$f" ] \
   && [ "$(after_nb "$f" 2)" = "base: $SHA_A" ] \
   && [ "$(after_nb "$f" 3)" = "head: $SHA_B" ]; then
  pass "a1: both flags -> base: then head: directly after non-blocking"
else
  fail "a1: both flags -> base: then head: directly after non-blocking" "code=$CODE err=[$ERR] file=[$(cat "$f" 2>/dev/null)]"
fi

f=$(fresh)
run "$RV" "$f" ready proceed 0 0 --head-sha "$SHA_B" --base-sha "$SHA_A"
if [ "$CODE" -eq 0 ] \
   && [ "$(after_nb "$f" 2)" = "base: $SHA_A" ] \
   && [ "$(after_nb "$f" 3)" = "head: $SHA_B" ]; then
  pass "a2: flags in reverse order -> same header (base then head)"
else
  fail "a2: flags in reverse order -> same header (base then head)" "code=$CODE err=[$ERR]"
fi

f=$(fresh)
run "$RV" "$f" ready proceed 0 0 --base-sha "$SHA_A" --head-sha "$SHA_B"
run "$VR" "$f"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -q '^OK:'; then
  pass "a3: writer output with anchors validates (OK:)"
else
  fail "a3: writer output with anchors validates (OK:)" "code=$CODE out=[$OUT] err=[$ERR]"
fi

f=$(fresh)
run "$RV" "$f" ready proceed 0 0
plain_out="$OUT"
if [ "$CODE" -eq 0 ] && [ -f "$f" ] \
   && ! grep -qE '^(base|head):' "$f" \
   && printf '%s\n' "$plain_out" | grep -qE 'Round 1'; then
  pass "a4: no flags -> no base:/head: lines, round heading still printed"
else
  fail "a4: no flags -> no base:/head: lines, round heading still printed" "code=$CODE out=[$plain_out] file=[$(cat "$f" 2>/dev/null)]"
fi

mkdir -p "$SCRATCH/d1" "$SCRATCH/d2"
f1="$SCRATCH/d1/report.md"; f2="$SCRATCH/d2/report.md"
"$RV" "$f1" ready proceed 0 0 >/dev/null 2>&1
"$RV" "$f2" ready proceed 0 0 --base-sha "$SHA_A" --head-sha "$SHA_B" >/dev/null 2>&1
if diff <(grep -vE '^(base|head): ' "$f2") "$f1" >/dev/null; then
  pass "a5: anchored file equals no-flag file plus exactly the two anchor lines"
else
  fail "a5: anchored file equals no-flag file plus exactly the two anchor lines" "diff mismatch"
fi

f=$(fresh)
run "$RV" "$f" ready proceed 0 0 --base-sha "$SHA_A" --head-sha "$SHA_B"
run "$RV" "$f" rejected impl-wrong 1 0 --base-sha "$SHA_B" --head-sha "$SHA_A"
if [ "$CODE" -eq 0 ] && [ "$(grep -cE '^base: ' "$f")" = 2 ] && printf '%s\n' "$OUT" | grep -q 'Round 2'; then
  pass "a6: second round appends with its own anchors (round 2)"
else
  fail "a6: second round appends with its own anchors (round 2)" "code=$CODE out=[$OUT]"
fi

check_rejected() {
  local label="$1"; shift
  local f; f=$(fresh)
  run "$RV" "$f" ready proceed 0 0 "$@"
  if [ "$CODE" -eq 1 ] && [ -n "$ERR" ] && [ ! -e "$f" ]; then
    pass "$label"
  else
    fail "$label" "code=$CODE err=[$ERR] exists=$([ -e "$f" ] && echo yes || echo no)"
  fi
}

check_rejected "a7: only --base-sha -> exit 1, stderr, no file" --base-sha "$SHA_A"
check_rejected "a8: only --head-sha -> exit 1, stderr, no file" --head-sha "$SHA_B"
check_rejected "a9: uppercase hex -> exit 1, no file" --base-sha "${SHA_A^^}" --head-sha "$SHA_B"
check_rejected "a10: 39-char value -> exit 1, no file" --base-sha "${SHA_A:1}" --head-sha "$SHA_B"
check_rejected "a11: 41-char value -> exit 1, no file" --base-sha "${SHA_A}a" --head-sha "$SHA_B"
check_rejected "a12: non-hex value -> exit 1, no file" --base-sha "g${SHA_A:1}" --head-sha "$SHA_B"
check_rejected "a13: missing value after last flag -> exit 1, no file" --base-sha "$SHA_A" --head-sha
check_rejected "a14: unknown flag -> exit 1, no file" --base-sha "$SHA_A" --head-sha "$SHA_B" --bogus x
check_rejected "a15: extra positional -> exit 1, no file" --base-sha "$SHA_A" --head-sha "$SHA_B" extra
check_rejected "a16: bad head value -> exit 1, no file" --base-sha "$SHA_A" --head-sha "not-a-sha"

f=$(fresh)
"$RV" "$f" ready proceed 0 0 >/dev/null 2>&1
before=$(cksum <"$f")
run "$RV" "$f" ready proceed 0 0 --base-sha "$SHA_A"
after=$(cksum <"$f")
if [ "$CODE" -eq 1 ] && [ "$before" = "$after" ]; then
  pass "a17: invalid flags on an existing report leave it unmodified"
else
  fail "a17: invalid flags on an existing report leave it unmodified" "code=$CODE"
fi

f=$(fresh)
run "$RV" "$f" bogus proceed 0 0 --base-sha "$SHA_A" --head-sha "$SHA_B"
if [ "$CODE" -ne 0 ] && [ ! -e "$f" ]; then
  pass "a18: existing verdict validation unchanged (bad verdict still rejected)"
else
  fail "a18: existing verdict validation unchanged (bad verdict still rejected)" "code=$CODE"
fi

# ---------------------------------------------------------------- P1b
anchored() {
  local f; f=$(fresh)
  "$RV" "$f" ready proceed 0 0 --base-sha "$SHA_A" --head-sha "$SHA_B" >/dev/null 2>&1
  printf '%s' "$f"
}

expect_fail() {
  local label="$1" f="$2" pat="$3"
  run "$VR" "$f"
  if [ "$CODE" -eq 1 ] && printf '%s\n' "$OUT$ERR" | grep -E '^FAIL:' | grep -qiE "round 1.*$pat|$pat.*round 1"; then
    pass "$label"
  else
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
  fi
}

f=$(fresh)
"$RV" "$f" ready proceed 0 0 >/dev/null 2>&1
run "$VR" "$f"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -q '^OK:'; then
  pass "b1: round with neither anchor key validates (OK:) as before"
else
  fail "b1: round with neither anchor key validates (OK:) as before" "code=$CODE out=[$OUT] err=[$ERR]"
fi

f=$(anchored)
run "$VR" "$f"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -q '^OK:'; then
  pass "b2: valid anchored round validates (OK:) - control for b3-b8"
else
  fail "b2: valid anchored round validates (OK:) - control for b3-b8" "code=$CODE out=[$OUT] err=[$ERR]"
fi

f=$(anchored); sed -i '/^head: /d' "$f"
expect_fail "b3: base present, head missing -> FAIL naming round and head" "$f" "head"

f=$(anchored); sed -i '/^base: /d' "$f"
expect_fail "b4: head present, base missing -> FAIL naming round and base" "$f" "base"

f=$(anchored); sed -i -E "s/^base: .*/base: ${SHA_A^^}/" "$f"
expect_fail "b5: uppercase base -> FAIL" "$f" "base"

f=$(anchored); sed -i -E "s/^head: .*/head: ${SHA_B:1}/" "$f"
expect_fail "b6: 39-char head -> FAIL" "$f" "head"

f=$(anchored); sed -i -E "s/^base: .*/base: zzzz/" "$f"
expect_fail "b7: non-hex base -> FAIL" "$f" "base"

f=$(anchored); sed -i -E "s/^base: .*/base: zzzz/; s/^head: .*/head: yyyy/" "$f"
run "$VR" "$f"
n=$(printf '%s\n%s\n' "$OUT" "$ERR" | grep -c '^FAIL:')
if [ "$CODE" -eq 1 ] && [ "$n" -ge 2 ]; then
  pass "b8: both anchors invalid -> one FAIL line per violation"
else
  fail "b8: both anchors invalid -> one FAIL line per violation" "code=$CODE fails=$n out=[$OUT] err=[$ERR]"
fi

f=$(anchored); sed -i '/^head: /d' "$f"
"$RV" "$f" ready proceed 0 0 >/dev/null 2>&1
run "$VR" "$f"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -q '^OK:'; then
  pass "b9: only the LAST round is checked (bad round 1, clean round 2 -> OK)"
else
  fail "b9: only the LAST round is checked (bad round 1, clean round 2 -> OK)" "code=$CODE out=[$OUT] err=[$ERR]"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
