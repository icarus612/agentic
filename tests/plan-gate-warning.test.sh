#!/usr/bin/env bash
# Contract tests for plan-gate-warning.sh (PreToolUse on AskUserQuestion).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="$REPO_ROOT/agent-agnostic/hooks/plan-gate-warning.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -d "$d" ] && rm -rf "$d"
  done
}
trap cleanup EXIT

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

SCRATCH=$(mktemp -d)
SCRATCH_DIRS+=("$SCRATCH")
ESC=$(printf '\033')

WARN_PLAN="$SCRATCH/warn-plan.md"
cat >"$WARN_PLAN" <<'EOF'
# Plan: demo

> [!WARNING]
> Guard-hook edits in subphases 3.2, 4.1 and 12.7 need authorization.

## Phase syllabus
- [ ] Phase 3: x
  - [ ] 3.2: y
EOF

CLEAN_PLAN="$SCRATCH/clean-plan.md"
cat >"$CLEAN_PLAN" <<'EOF'
# Plan: demo

## Phase syllabus
- [ ] Phase 1: x
  - [ ] 1.1: y
EOF

payload() {
  printf '{"tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"%s","header":"Plan gate","multiSelect":false,"options":[{"label":"Approve","description":"go"},{"label":"Revise","description":"no"}]}]}}' "$1"
}

OUT=""
CODE=0
run_hook() {
  local out_f
  out_f=$(mktemp)
  printf '%s' "$1" | bash "$HOOK" >"$out_f" 2>/dev/null
  CODE=$?
  OUT=$(cat "$out_f")
  rm -f "$out_f"
}

has_color() {
  case "$OUT" in
    *'\u001b[1;33m'* | *"${ESC}[1;33m"*) return 0 ;;
  esac
  return 1
}

has_any_esc() {
  case "$OUT" in
    *'\u001b'* | *"$ESC"*) return 0 ;;
  esac
  return 1
}

[ -f "$HOOK" ] && pass "hook file exists" || fail "hook file exists" "missing $HOOK"

run_hook "$(payload "Approve? [plan-gate plan=$WARN_PLAN]")"
[ "$CODE" -eq 0 ] && pass "warning plan: exit 0" || fail "warning plan: exit 0" "code=$CODE"
case "$OUT" in
  *'"systemMessage"'*) pass "warning plan: systemMessage emitted" ;;
  *) fail "warning plan: systemMessage emitted" "out=$OUT" ;;
esac
has_color && pass "warning plan: bold yellow ANSI present" || fail "warning plan: bold yellow ANSI present" "out=$OUT"
case "$OUT" in
  *"GUARD-HOOK EDITS NEED AUTHORIZATION"*) pass "warning plan: banner text" ;;
  *) fail "warning plan: banner text" "out=$OUT" ;;
esac
for id in 3.2 4.1 12.7; do
  case "$OUT" in
    *"$id"*) pass "warning plan: lists $id" ;;
    *) fail "warning plan: lists $id" "out=$OUT" ;;
  esac
done
case "$OUT" in
  *permissionDecision*) fail "warning plan: no deny" "out=$OUT" ;;
  *) pass "warning plan: no deny" ;;
esac

OUT=$(printf '%s' "$OUT" | python3 -c 'import json,sys; json.load(sys.stdin); print("ok")' 2>/dev/null)
[ "$OUT" = "ok" ] && pass "warning plan: stdout is valid JSON" || fail "warning plan: stdout is valid JSON" "not parseable"

NO_COLOR=1 run_hook "$(payload "Approve? [plan-gate plan=$WARN_PLAN]")"
[ "$CODE" -eq 0 ] && pass "NO_COLOR: exit 0" || fail "NO_COLOR: exit 0" "code=$CODE"
has_any_esc && fail "NO_COLOR: no ESC" "out=$OUT" || pass "NO_COLOR: no ESC"
for id in 3.2 4.1 12.7; do
  case "$OUT" in
    *"$id"*) pass "NO_COLOR: lists $id" ;;
    *) fail "NO_COLOR: lists $id" "out=$OUT" ;;
  esac
done
case "$OUT" in
  *"GUARD-HOOK EDITS NEED AUTHORIZATION"*) pass "NO_COLOR: banner text" ;;
  *) fail "NO_COLOR: banner text" "out=$OUT" ;;
esac

expect_silent() {
  local label="$1"
  [ "$CODE" -eq 0 ] && pass "$label: exit 0" || fail "$label: exit 0" "code=$CODE"
  [ -z "$OUT" ] && pass "$label: empty stdout" || fail "$label: empty stdout" "out=$OUT"
}

run_hook "$(payload "Approve this plan?")"
expect_silent "untagged question"

run_hook "$(payload "Approve? [plan-gate plan=$SCRATCH/does-not-exist.md]")"
expect_silent "nonexistent plan path"

run_hook "$(payload "Approve? [plan-gate plan=$CLEAN_PLAN]")"
expect_silent "plan without warning block"

echo "passed=$TOTAL_PASS failed=$TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
