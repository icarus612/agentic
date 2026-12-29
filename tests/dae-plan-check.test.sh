#!/usr/bin/env bash
# Contract test: live, diagnose and sync run the plan check.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DAE="$REPO_ROOT/agent-agnostic/skills/dae"
LIVE="$DAE/live.md"
DIAG="$DAE/diagnose.md"
SYNC="$DAE/sync.md"

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${3:-}"; }
has() { grep -qF -- "$3" "$2" && ok "$1" || bad "$1" "$2" "missing: $3"; }
lacks() { grep -qF -- "$3" "$2" && bad "$1" "$2" "still present: $3" || ok "$1"; }

echo "dae plan check"

printf 'x\n' | grep -qF "x" && ok "control: grep -F hits a known string" || bad "control: grep -F"
has "control: validate-plan.sh still run" "$LIVE" "\`validate-plan.sh\` ALWAYS"
has "control: pick-the-causes sentence kept" "$DIAG" "the user picks which candidate(s) to pursue"

lacks "live: no ONLY when" "$LIVE" "ONLY when"
lacks "live: no rigor-conditional re-gate" "$LIVE" "only at plan rigor med+"
has "live: review-plan at every rigor" "$LIVE" "on every plan at"
has "live: low is solo" "$LIVE" "solo at \`low\`"
has "live: blocking verdict stops and asks" "$LIVE" "A blocking verdict stops the run and asks the user"
has "live: only a pass keeps going" "$LIVE" "only a pass keeps going"
has "live: no approve step" "$LIVE" "with no approve step"

has "diagnose: review-plan before gate" "$DIAG" "First invoke \`review-plan\` with \`report: diagnosis\`"
has "diagnose: record path" "$DIAG" "proposals/<plan-id>.plan-review.md"
has "diagnose: ask-the-user step" "$DIAG" "Ask the user the planner's questions"
has "sync: review-plan before gate" "$SYNC" "First invoke \`review-plan\` with \`report: sync\`"
has "sync: sync-report.md" "$SYNC" "sync-report.md"
has "sync: existing plan-review.md" "$SYNC" "existing \`plan-review.md\`"
has "sync: reconciliation plan case" "$SYNC" "reconciliation plan"
has "sync: no report input for the plan" "$SYNC" "with no \`report:\` input"

for f in "$DIAG" "$SYNC"; do
  g=$(grep -n "First invoke" "$f" | head -1 | cut -d: -f1)
  h=$(grep -n "gate (human)" "$f" | head -1 | cut -d: -f1)
  [ -n "$g" ] && [ "$g" = "$h" ] && ok "$(basename "$f"): check sits in the gate stage" || bad "$(basename "$f"): check sits in the gate stage" "$f" "g=$g h=$h"
done

echo "pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
