#!/usr/bin/env bash
# Contract test: plan-format and run-artifacts name the questions file in both states.

set -uo pipefail

ROOT="${QUESTIONS_RECORD_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
PF="$ROOT/agent-agnostic/rules/plan-format.md"
RA="$ROOT/agent-agnostic/rules/run-artifacts.md"

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n' "$1"; }
has() { grep -qF -- "$2" "$1"; }

has "$PF" '.plan-review.md' && ok "control: plan-format names the plan-review sibling" || bad "control: plan-format names the plan-review sibling"
has "$RA" '`plan-review.md`' && ok "control: run-artifacts names plan-review.md" || bad "control: run-artifacts names plan-review.md"

has "$PF" '<slug>-MM-DD-YY.questions.md' && ok "plan-format names the proposal sibling" || bad "plan-format names the proposal sibling"
has "$PF" '`questions.md` in the plan dir' && ok "plan-format names questions.md in the plan dir" || bad "plan-format names questions.md in the plan dir"
has "$RA" '`questions.md`' && ok "run-artifacts names questions.md" || bad "run-artifacts names questions.md"
has "$RA" '`<plan-id>.questions.md`' && ok "run-artifacts names the proposal sibling" || bad "run-artifacts names the proposal sibling"

has "$RA" 'ONLY `plan.md` and `spec.md` are archived' && ok "run-artifacts archive sentence names only plan.md and spec.md" || bad "run-artifacts archive sentence names only plan.md and spec.md"
has "$PF" 'ONLY `plan.md` and `spec.md` move' && ok "plan-format archive sentence names only plan.md and spec.md" || bad "plan-format archive sentence names only plan.md and spec.md"

printf 'passed: %d  failed: %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
