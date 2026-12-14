#!/usr/bin/env bash
# Contract test: validate-report.sh --kind exit, "- none" Files-touched handling. Run from anywhere.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VR="$REPO_ROOT/agent-agnostic/hooks/validate-report.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

OUT="" ERR="" CODE=0
run_exit() {
  local o e
  o=$(mktemp -p "$SCRATCH"); e=$(mktemp -p "$SCRATCH")
  "$VR" --kind exit "$1" </dev/null >"$o" 2>"$e"
  CODE=$?
  OUT=$(cat "$o"); ERR=$(cat "$e")
}

# mk <files-body|@missing> <evidence-body|@missing> [tests-body|@missing]; bodies are literal text, "" = empty section
mk() {
  local files="$1" evidence="$2" tests="${3-- skipped: rest of tests -> unaffected}" f
  f=$(mktemp -p "$SCRATCH" exit.XXXXXX.md)
  {
    printf '# l1 exit report\n\n```\nstatus: success\n```\n\n'
    if [ "$files" != "@missing" ]; then
      printf '## Files touched\n'
      [ -n "$files" ] && printf '%s\n' "$files"
      printf '\n'
    fi
    if [ "$evidence" != "@missing" ]; then
      printf '## Evidence\n'
      [ -n "$evidence" ] && printf '%s\n' "$evidence"
    fi
    if [ "$tests" != "@missing" ]; then
      printf '\n## Tests\n'
      [ -n "$tests" ] && printf '%s\n' "$tests"
    fi
  } >"$f"
  printf '%s' "$f"
}

EV='- AC1: verified by running the check, output matched'

expect_pass() {
  run_exit "$2"
  if [ "$CODE" -eq 0 ]; then pass "$1"; else fail "$1" "code=$CODE out=[$OUT] err=[$ERR]"; fi
}

expect_fail() {
  run_exit "$2"
  if [ "$CODE" -ne 0 ] && printf '%s\n%s\n' "$OUT" "$ERR" | grep -q '^FAIL:'; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=[$OUT] err=[$ERR]"
  fi
}

expect_pass "e01: normal path bullets pass (control)" "$(mk $'- src/a.sh\n- `src/b.sh` (new)' "$EV")"
expect_pass "e02: sole bullet '- none' passes" "$(mk '- none' "$EV")"
expect_pass "e03: '- none' with trailing blank lines passes" "$(mk $'- none\n\n' "$EV")"
expect_fail "e04: empty Files-touched section fails" "$(mk '' "$EV")"
expect_fail "e05: missing Files-touched section fails" "$(mk '@missing' "$EV")"
expect_fail "e06: '- none' plus a real path bullet fails (ambiguous)" "$(mk $'- none\n- src/a.sh' "$EV")"
expect_fail "e07: real path bullet then '- none' fails (ambiguous)" "$(mk $'- src/a.sh\n- none' "$EV")"
expect_fail "e08: '- none' with empty Evidence still fails" "$(mk '- none' '')"
expect_fail "e09: '- none' with missing Evidence still fails" "$(mk '- none' '@missing')"
expect_fail "e10: normal paths with empty Evidence still fails" "$(mk '- src/a.sh' '')"

RAN='- ran: tests/a.test.sh @ abc1234 -> pass'
SKIP='- skipped: tests/b.test.sh -> unaffected by change'

expect_pass "t01: valid ran line passes" "$(mk '- src/a.sh' "$EV" "$RAN")"
expect_pass "t02: valid skipped line passes" "$(mk '- src/a.sh' "$EV" "$SKIP")"
expect_pass "t03: mixed ran/skipped passes" "$(mk '- src/a.sh' "$EV" "$RAN"$'\n'"$SKIP"$'\n- ran: x y @ 0123456789abcdef0123456789abcdef01234567 -> fail')"
expect_fail "t04: missing Tests section fails" "$(mk '- src/a.sh' "$EV" '@missing')"
expect_fail "t05: empty Tests section fails" "$(mk '- src/a.sh' "$EV" '')"
expect_fail "t06: ran line without sha fails" "$(mk '- src/a.sh' "$EV" '- ran: tests/a.test.sh -> pass')"
expect_fail "t07: uppercase sha fails" "$(mk '- src/a.sh' "$EV" '- ran: tests/a.test.sh @ ABC1234 -> pass')"
expect_fail "t08: 6-char sha fails" "$(mk '- src/a.sh' "$EV" '- ran: tests/a.test.sh @ abc123 -> pass')"
expect_fail "t09: result other than pass|fail fails" "$(mk '- src/a.sh' "$EV" '- ran: tests/a.test.sh @ abc1234 -> ok')"
expect_fail "t10: prose line in Tests fails" "$(mk '- src/a.sh' "$EV" $'Ran everything, all good.')"
expect_fail "t11: valid line plus prose line fails" "$(mk '- src/a.sh' "$EV" "$RAN"$'\nsome prose')"

BAD=$(mk '- src/a.sh' "$EV" '- ran: t @ abc123 -> pass')
run_exit "$BAD"
if printf '%s\n%s\n' "$OUT" "$ERR" | grep '^FAIL:' | grep -q 'abc123'; then
  pass "t12: bad line is named in a FAIL line"
else
  fail "t12: bad line is named in a FAIL line" "out=[$OUT] err=[$ERR]"
fi

COUNTS=$(mk $'- src/a.sh\n- src/b.sh' "$EV" "$RAN"$'\n'"$SKIP"$'\n- skipped: c -> d')
run_exit "$COUNTS"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qF 'OK: exit report valid (status success, 2 files, 1 ran, 2 skipped)'; then
  pass "t13: OK line reports files/ran/skipped counts"
else
  fail "t13: OK line reports files/ran/skipped counts" "code=$CODE out=[$OUT] err=[$ERR]"
fi

NONE=$(mk '- none' "$EV" "$RAN")
run_exit "$NONE"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qF '0 files, 1 ran, 0 skipped'; then
  pass "t14: '- none' reports 0 files with Tests counts"
else
  fail "t14: '- none' reports 0 files with Tests counts" "code=$CODE out=[$OUT] err=[$ERR]"
fi

SEC="$SCRATCH/both.md"
printf '# l1 exit report\n\n```\nstatus: success\n```\n\n## Files touched\n- src/a.sh\n- `src/b.sh` (new)\n\n## Tests\n%s\n%s\n\n## Evidence\n%s\n' "$RAN" "$SKIP" "$EV" >"$SEC"
CLAIMED=$(awk '/^## Files touched/{f=1;next} /^## /{f=0} f' "$SEC" | grep -v '^$')
if [ "$CLAIMED" = $'- src/a.sh\n- `src/b.sh` (new)' ]; then
  pass "t15: Files-touched extraction excludes following Tests section"
else
  fail "t15: Files-touched extraction excludes following Tests section" "claimed=[$CLAIMED]"
fi
run_exit "$SEC"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qF 'OK: exit report valid (status success, 2 files, 1 ran, 1 skipped)'; then
  pass "t16: Tests before Evidence: counts right, files unaffected"
else
  fail "t16: Tests before Evidence: counts right, files unaffected" "code=$CODE out=[$OUT] err=[$ERR]"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
