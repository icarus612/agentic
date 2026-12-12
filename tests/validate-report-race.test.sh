#!/usr/bin/env bash
# Contract test: validate-report.sh --kind race (P1c). Run from anywhere.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VR="$REPO_ROOT/agent-agnostic/hooks/validate-report.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

H1=$(printf 'a%.0s' $(seq 1 40))
H2=$(printf '1b%.0s' $(seq 1 20))
H3=$(printf 'c%.0s' $(seq 1 40))

OUT="" ERR="" CODE=0
run_race() {
  local o e
  o=$(mktemp -p "$SCRATCH"); e=$(mktemp -p "$SCRATCH")
  "$VR" --kind race "$1" </dev/null >"$o" 2>"$e"
  CODE=$?
  OUT=$(cat "$o"); ERR=$(cat "$e")
}

# round <n> <result> <anchor-base> <anchor-head> <overlap> <hit-lines:0|1|2> <checked:yes|no>
round() {
  local n="$1" result="$2" ab="$3" ah="$4" overlap="$5" hits="$6" checked="$7" i
  printf '## Round %s — 12-12-26\n\n```\n' "$n"
  printf 'result: %s\n' "$result"
  printf 'anchor-base: %s\n' "$ab"
  printf 'anchor-head: %s\n' "$ah"
  printf 'incoming-base: %s\n' "$H3"
  [ -n "$overlap" ] && printf 'changelog-overlap: %s\n'  "$overlap"
  printf '```\n\n### Hit\n'
  for ((i = 1; i <= hits; i++)); do
    printf -- '- rule-%s: src/file%s.sh — evidence %s\n' "$i" "$i" "$i"
  done
  printf '\n### Checked\n'
  if [ "$checked" = yes ]; then
    printf -- '- mechanical: no conflicts\n- symbols: none moved\n'
  fi
}

mk() {
  local f; f=$(mktemp -p "$SCRATCH" race.XXXXXX.md)
  printf '# race\n\n' >"$f"
  round "$@" >>"$f"
  printf '%s' "$f"
}

expect_ok() {
  local label="$1" f="$2" want="$3"
  run_race "$f"
  if [ "$CODE" -eq 0 ] && [ "$OUT" = "$want" ]; then
    pass "$label"
  else
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
  fi
}

expect_fail() {
  local label="$1" f="$2" field="$3"
  run_race "$f"
  if [ "$CODE" -eq 1 ] && printf '%s\n%s\n' "$OUT" "$ERR" | grep '^FAIL:' | grep -qiE "round 1" \
     && printf '%s\n%s\n' "$OUT" "$ERR" | grep '^FAIL:' | grep -qiF "$field"; then
    pass "$label"
  else
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
  fi
}

# --- valid controls
expect_ok "r01: clean, 0 hits -> exact OK line" "$(mk 1 clean "$H1" "$H2" none 0 yes)" \
  "OK: race report valid (round 1: result clean)"
expect_ok "r02: hit, exactly 1 hit line -> OK" "$(mk 1 hit "$H1" "$H2" "a.md,b.md" 1 yes)" \
  "OK: race report valid (round 1: result hit)"
expect_ok "r03: ineligible, 1 hit line -> OK" "$(mk 1 ineligible "$H1" "$H2" none 1 yes)" \
  "OK: race report valid (round 1: result ineligible)"
expect_ok "r04: ineligible allows anchor-base/anchor-head none" "$(mk 1 ineligible none none none 1 yes)" \
  "OK: race report valid (round 1: result ineligible)"

# --- result enum
expect_fail "r05: result outside enum -> FAIL on result" "$(mk 1 maybe "$H1" "$H2" none 0 yes)" "result"
expect_fail "r06: result missing -> FAIL on result" "$(mk 1 "" "$H1" "$H2" none 0 yes)" "result"

# --- hex fields
expect_fail "r07: anchor-base not hex -> FAIL" "$(mk 1 clean "${H1^^}" "$H2" none 0 yes)" "anchor-base"
expect_fail "r08: anchor-head 39 chars -> FAIL" "$(mk 1 clean "$H1" "${H2:1}" none 0 yes)" "anchor-head"
expect_fail "r09: anchor-base none with clean -> FAIL" "$(mk 1 clean none "$H2" none 0 yes)" "anchor-base"
expect_fail "r10: anchor-head none with hit -> FAIL" "$(mk 1 hit "$H1" none none 1 yes)" "anchor-head"

f=$(mk 1 ineligible "$H1" "$H2" none 1 yes)
sed -i -E 's/^incoming-base: .*/incoming-base: none/' "$f"
expect_fail "r11: incoming-base none even when ineligible -> FAIL" "$f" "incoming-base"

f=$(mk 1 clean "$H1" "$H2" none 0 yes)
sed -i -E 's/^incoming-base: .*/incoming-base: abc/' "$f"
expect_fail "r12: incoming-base short -> FAIL" "$f" "incoming-base"

f=$(mk 1 clean "$H1" "$H2" none 0 yes)
sed -i '/^incoming-base: /d' "$f"
expect_fail "r13: incoming-base missing -> FAIL" "$f" "incoming-base"

# --- changelog-overlap
expect_fail "r14: changelog-overlap key absent -> FAIL" "$(mk 1 clean "$H1" "$H2" "" 0 yes)" "changelog-overlap"
f=$(mk 1 clean "$H1" "$H2" none 0 yes)
sed -i -E 's/^changelog-overlap: .*/changelog-overlap:/' "$f"
expect_fail "r15: changelog-overlap empty value -> FAIL" "$f" "changelog-overlap"

# --- Hit section counts
expect_fail "r16: clean with 1 hit line -> FAIL" "$(mk 1 clean "$H1" "$H2" none 1 yes)" "hit"
expect_fail "r17: hit with 0 hit lines -> FAIL" "$(mk 1 hit "$H1" "$H2" none 0 yes)" "hit"
expect_fail "r18: hit with 2 hit lines -> FAIL" "$(mk 1 hit "$H1" "$H2" none 2 yes)" "hit"
expect_fail "r19: ineligible with 0 hit lines -> FAIL" "$(mk 1 ineligible "$H1" "$H2" none 0 yes)" "hit"

# --- Checked section
expect_fail "r20: empty Checked section -> FAIL" "$(mk 1 clean "$H1" "$H2" none 0 no)" "checked"

f=$(mk 1 clean "$H1" "$H2" none 0 yes)
printf '\n' >>"$f"
expect_ok "r21: trailing blank lines after Checked do not matter" "$f" \
  "OK: race report valid (round 1: result clean)"

# --- multiple violations: one FAIL line each
f=$(mk 1 maybe "${H1^^}" "$H2" none 0 no)
run_race "$f"
n=$(printf '%s\n%s\n' "$OUT" "$ERR" | grep -c '^FAIL:')
if [ "$CODE" -eq 1 ] && [ "$n" -ge 3 ]; then
  pass "r22: three violations -> at least three FAIL lines, exit 1"
else
  fail "r22: three violations -> at least three FAIL lines, exit 1" "code=$CODE n=$n out=[$OUT] err=[$ERR]"
fi

# --- last round only
f=$(mktemp -p "$SCRATCH" race.XXXXXX.md)
{ printf '# race\n\n'; round 1 maybe "$H1" "$H2" none 0 no; printf '\n'; round 2 clean "$H1" "$H2" none 0 yes; } >"$f"
expect_ok "r23: invalid round 1 ignored when last round (2) valid" "$f" \
  "OK: race report valid (round 2: result clean)"

f=$(mktemp -p "$SCRATCH" race.XXXXXX.md)
{ printf '# race\n\n'; round 1 clean "$H1" "$H2" none 0 yes; printf '\n'; round 2 maybe "$H1" "$H2" none 0 yes; } >"$f"
run_race "$f"
if [ "$CODE" -eq 1 ] && printf '%s\n%s\n' "$OUT" "$ERR" | grep '^FAIL:' | grep -qi 'round 2'; then
  pass "r24: valid round 1 does not rescue invalid last round (FAIL names round 2)"
else
  fail "r24: valid round 1 does not rescue invalid last round (FAIL names round 2)" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# --- no round
f=$(mktemp -p "$SCRATCH" race.XXXXXX.md)
printf '# race\n\nnothing\n' >"$f"
run_race "$f"
if [ "$CODE" -eq 1 ] && printf '%s\n%s\n' "$OUT" "$ERR" | grep -qF "FAIL: no '## Round <n>' section found"; then
  pass "r25: no round section -> FAIL: no '## Round <n>' section found"
else
  fail "r25: no round section -> FAIL: no '## Round <n>' section found" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# --- kind plumbing
o=$("$VR" --kind bogus "$(mk 1 clean "$H1" "$H2" none 0 yes)" </dev/null 2>&1); c=$?
if [ "$c" -ne 0 ] && printf '%s\n' "$o" | grep -qF 'race'; then
  pass "r26: unknown-kind message lists race"
else
  fail "r26: unknown-kind message lists race" "code=$c out=[$o]"
fi

o=$("$VR" </dev/null 2>&1); c=$?
if [ "$c" -ne 0 ] && printf '%s\n' "$o" | grep -qF 'review|exit|race'; then
  pass "r27: usage line shows review|exit|race"
else
  fail "r27: usage line shows review|exit|race" "code=$c out=[$o]"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
