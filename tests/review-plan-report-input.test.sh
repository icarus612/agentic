#!/usr/bin/env bash
# Contract test: review-plan report input.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$REPO_ROOT/agent-agnostic/skills/review-plan/SKILL.md"

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
has() { grep -qF -- "$2" "$SKILL" && ok "$1" || bad "$1" "missing: $2"; }

echo "review-plan report input"

printf 'x\n' | grep -qF "x" && ok "control: grep -F hits a known string" || bad "control: grep -F"

has "report input" "report: diagnosis|sync"
has "skip line" "skipped: validate-plan.sh -> report input (<kind>)"
has "unverified item" "\`unverified\` with an open question"
has "diagnosis module part" "Rank and report"
has "dropped or diverged need dated answer" "each \`dropped\` or \`diverged\` item also needs a dated user answer"
has "7(b) wording for reports" "each spec has a part of the report that answers it"
has "sync ask file" "the user's words in the sync request's ask file"
has "focus: answers the point" "answers the point that was asked"
has "focus: laid out as asked" "is laid out the way the user asked"
has "focus: leaves out nothing" "leaves out nothing the user asked for"
has "focus: accuracy does not make up" "Accuracy and detail do not make up for missing the point"

has "4.1 line 1" "- Do we understand the ask: yes|no — <evidence>"
has "4.1 line 2" "- Is this what was asked for: yes|no — <evidence>"
has "4.1 line 3" "- Is there drift: yes|no — <evidence>"
has "4.1 line 4" "- Is anything asked for missing: yes|no — <evidence>"

echo "pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
