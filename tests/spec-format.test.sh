#!/usr/bin/env bash
# Contract test for rules/spec-format.md, plan-format.md and AGENTS.md wiring.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SPEC="$REPO_ROOT/agent-agnostic/rules/spec-format.md"
PLAN="$REPO_ROOT/agent-agnostic/rules/plan-format.md"
AGENTS="$REPO_ROOT/agent-agnostic/AGENTS.md"
LINE_CAP=45
ASK_PLACEHOLDER='<verbatim original ask text, exactly as given>'

PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

has() { grep -qF -- "$2" "$1"; }

check() {
  local label="$1"
  shift
  if "$@"; then ok "$label"; else bad "$label"; fi
}

expect_fail() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then bad "$label (check passed on mutated copy)"; else ok "$label"; fi
}

sf1() {
  local f="$1" l1 l2 l3 l4 l5
  { IFS= read -r l1; IFS= read -r l2; IFS= read -r l3; IFS= read -r l4; IFS= read -r l5; } <"$f"
  [ "$l1" = "---" ] || { echo "SF1 line1: $l1"; return 1; }
  [ "$l2" = "name: spec-format" ] || { echo "SF1 line2: $l2"; return 1; }
  case "$l3" in "description: "*) ;; *) echo "SF1 line3: $l3"; return 1 ;; esac
  [ "$l4" = "domain: universal" ] || { echo "SF1 line4: $l4"; return 1; }
  [ "$l5" = "---" ] || { echo "SF1 line5: $l5"; return 1; }
}

SF2_LITERALS=(
  '# Spec format'
  'level 3 through 6'
  'ask of record'
  'VERBATIM'
  'never paraphrased'
  'append'
  '## Specs'
  '| ID | Spec | Status |'
  '`open`'
  '`met`'
  '`OPEN, user to pick`'
  '## Rounds'
  '| Date | Change | Result |'
  '# Spec: <job>'
  'plan-format'
)

sf2() {
  local f="$1" lit rc=0
  for lit in "${SF2_LITERALS[@]}"; do
    has "$f" "$lit" || { echo "SF2 missing: $lit"; rc=1; }
  done
  return $rc
}

sf3() { has "$1" "$ASK_PLACEHOLDER"; }

sf4() {
  local n
  n="$(wc -l <"$1")"
  [ "$n" -le "$LINE_CAP" ] || { echo "SF4 lines=$n cap=$LINE_CAP"; return 1; }
}

pf1() {
  local f="$1" lit rc=0
  for lit in 'spec-format' 'PREAMBLE' 'before `## Phase syllabus`' 'review-plan'; do
    has "$f" "$lit" || { echo "PF1 missing: $lit"; rc=1; }
  done
  return $rc
}

pf2() {
  local f="$1" rc=0
  has "$f" "$ASK_PLACEHOLDER" && { echo "PF2 has placeholder"; rc=1; }
  has "$f" 'level 3 through 6' && { echo "PF2 has level 3 through 6"; rc=1; }
  return $rc
}

pf3() {
  local f="$1" count spec_line plan_line
  count="$(grep -c -- '^| `spec-format` |' "$f")"
  [ "$count" -eq 1 ] || { echo "PF3 spec-format rows=$count"; return 1; }
  spec_line="$(grep -n -- '^| `spec-format` |' "$f" | head -n1 | cut -d: -f1)"
  plan_line="$(grep -n -- '^| `plan-format` |' "$f" | head -n1 | cut -d: -f1)"
  [ -n "$plan_line" ] || { echo "PF3 no plan-format row"; return 1; }
  [ "$spec_line" -gt "$plan_line" ] || { echo "PF3 order: spec=$spec_line plan=$plan_line"; return 1; }
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

printf 'alpha\nbeta\n' >"$TMP/control.txt"
if has "$TMP/control.txt" 'beta' && ! has "$TMP/control.txt" 'gamma'; then
  ok "SF0 positive control"
else
  bad "SF0 positive control"
fi

check "SF1 frontmatter" sf1 "$SPEC"
check "SF2 required literals" sf2 "$SPEC"
check "SF3 ask placeholder" sf3 "$SPEC"
check "SF4 line cap ($LINE_CAP)" sf4 "$SPEC"
check "PF1 plan-format references" pf1 "$PLAN"
check "PF2 plan-format drops moved content" pf2 "$PLAN"
check "PF3 AGENTS row order" pf3 "$AGENTS"

if [ -f "$REPO_ROOT/tests/validate-plan.test.sh" ]; then
  if out="$(bash "$REPO_ROOT/tests/validate-plan.test.sh" 2>&1)"; then
    ok "PF4 validate-plan.test.sh"
  else
    bad "PF4 validate-plan.test.sh"
    printf '%s\n' "$out" | tail -n 5
  fi
else
  bad "PF4 validate-plan.test.sh missing"
fi

if [ -f "$SPEC" ]; then
  grep -vF -e 'domain: universal' -e '| ID | Spec | Status |' "$SPEC" >"$TMP/spec.md"
  expect_fail "PF5a spec mutation fails SF1" sf1 "$TMP/spec.md"
  expect_fail "PF5a spec mutation fails SF2" sf2 "$TMP/spec.md"
else
  bad "PF5a spec-format.md missing"
fi

if [ -f "$PLAN" ]; then
  grep -vF -e 'spec-format' "$PLAN" >"$TMP/plan1.md"
  expect_fail "PF5b plan mutation fails PF1" pf1 "$TMP/plan1.md"
  { cat "$PLAN"; printf '%s\n' "$ASK_PLACEHOLDER"; } >"$TMP/plan2.md"
  expect_fail "PF5c plan mutation fails PF2" pf2 "$TMP/plan2.md"
else
  bad "PF5b/c plan-format.md missing"
fi

if [ -f "$AGENTS" ]; then
  grep -vF -- '| `spec-format` |' "$AGENTS" >"$TMP/agents.md"
  expect_fail "PF5d AGENTS mutation fails PF3" pf3 "$TMP/agents.md"
else
  bad "PF5d AGENTS.md missing"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
