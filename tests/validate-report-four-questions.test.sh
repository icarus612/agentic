#!/usr/bin/env bash
# Contract test: validate-report.sh --kind plan-review requires the four questions; default kind does not.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VR="$REPO_ROOT/agent-agnostic/hooks/validate-report.sh"
RV="$REPO_ROOT/agent-agnostic/hooks/report-verdict.sh"

PASS=0; FAIL=0
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

Q1="- Do we understand the ask: yes — read-back confirmed"
Q2="- Is this what was asked for: yes — specs match"
Q3="- Is there drift: no — none found"
Q4="- Is anything asked for missing: no — nothing"

# mk <name> <question lines...> ; builds a ready round, optional four-questions section
mk() {
  local f="$SCRATCH/$1.md"; shift
  "$RV" "$f" ready proceed 0 0 >/dev/null
  printf '\n### Findings\n\n### Open questions\n' >>"$f"
  if [ "$#" -gt 0 ]; then
    printf '\n### Four questions\n' >>"$f"
    printf '%s\n' "$@" >>"$f"
  fi
  printf '%s' "$f"
}

run() { OUT=$("$VR" "$@" 2>&1); CODE=$?; }

expect_ok() {
  run "${@:2}"
  [ "$CODE" -eq 0 ] && printf '%s' "$OUT" | grep -q '^OK:' && ok "$1" || bad "$1" "code=$CODE out=[$OUT]"
}
expect_fail() {
  local label="$1" want="$2"; shift 2
  run "$@"
  [ "$CODE" -eq 1 ] && printf '%s' "$OUT" | grep '^FAIL:' | grep -qF "$want" && ok "$label" || bad "$label" "code=$CODE out=[$OUT]"
}

echo "validate-report plan-review kind"

f=$(mk control)
[ -s "$f" ] && grep -q '^## Round 1' "$f" && ok "control: fixture builder wrote a round" || bad "control: fixture builder wrote a round" "$(cat "$f" 2>/dev/null)"

expect_ok "all four lines pass plan-review" --kind plan-review "$(mk full "$Q1" "$Q2" "$Q3" "$Q4")"
expect_fail "missing section fails plan-review" "'### Four questions' section missing" --kind plan-review "$(mk none)"
expect_fail "missing question 1 named" "Do we understand the ask" --kind plan-review "$(mk m1 "$Q2" "$Q3" "$Q4")"
expect_fail "missing question 2 named" "Is this what was asked for" --kind plan-review "$(mk m2 "$Q1" "$Q3" "$Q4")"
expect_fail "missing question 3 named" "Is there drift" --kind plan-review "$(mk m3 "$Q1" "$Q2" "$Q4")"
expect_fail "missing question 4 named" "Is anything asked for missing" --kind plan-review "$(mk m4 "$Q1" "$Q2" "$Q3")"
expect_fail "answer maybe fails" "Is there drift" --kind plan-review "$(mk maybe "$Q1" "$Q2" "- Is there drift: maybe — unsure" "$Q4")"

for kind in diagnosis sync; do
  f="$SCRATCH/report-$kind.md"
  "$RV" "$f" ready proceed 0 0 >/dev/null
  printf '\n### Findings\n- skipped: validate-plan.sh -> report input (%s)\n\n### Four questions\n%s\n%s\n%s\n%s\n' "$kind" "$Q1" "$Q2" "$Q3" "$Q4" >>"$f"
  expect_ok "report round ($kind) passes plan-review" --kind plan-review "$f"
done

expect_ok "same file without section passes default kind" "$(mk default)"
expect_ok "default kind also passes with the section" "$(mk default2 "$Q1" "$Q2" "$Q3" "$Q4")"

echo "pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
