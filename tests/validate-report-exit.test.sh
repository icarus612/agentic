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

# mk <files-body|@missing> <evidence-body|@missing>; bodies are literal text, "" = empty section
mk() {
  local files="$1" evidence="$2" f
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

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
