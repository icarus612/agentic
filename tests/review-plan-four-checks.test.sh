#!/usr/bin/env bash
# Contract test: review-plan four questions, dated-answer rule, layout check, round-rule pointer.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$REPO_ROOT/agent-agnostic/skills/review-plan/SKILL.md"

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
has() { grep -qF -- "$2" "$SKILL" && ok "$1" || bad "$1" "missing: $2"; }
lacks() { grep -qF -- "$2" "$SKILL" && bad "$1" "still present: $2" || ok "$1"; }

echo "review-plan four checks"

grep -qF "three buckets" "$SKILL" \
  && ok "control: 7(a) three buckets text is present" \
  || bad "control: 7(a) three buckets text is present"
printf 'x\n' | grep -qF "x" && ok "control: grep -F hits a known string" || bad "control: grep -F"

has "four-questions heading" "### Four questions"
has "question 1 line" "- Do we understand the ask: yes|no — <evidence>"
has "question 2 line" "- Is this what was asked for: yes|no — <evidence>"
has "question 3 line" "- Is there drift: yes|no — <evidence>"
has "question 4 line" "- Is anything asked for missing: yes|no — <evidence>"
has "wrong answer is blocking plan-wrong" "Any one line with the wrong value (no to the first two lines, yes to the last two) is blocking \`plan-wrong\`"
has "step 10 uses plan-review kind" "validate-report.sh --kind plan-review <report>"
lacks "file-path layout check gone" "plan-lifecycle.sh check <plan-path>"
has "layout check on a directory" "plan-lifecycle.sh check <plan dir>"
has "layout check with no path" "plan-lifecycle.sh check\` with no path"
lacks "deliberate-with-reasoning pass gone" "unless the plan records it as deliberate with reasoning"
has "dated user answer accepts a divergence" "unless a dated user answer in the Ask of record accepts it"
has "bare approve is not an answer" "a bare approve is not"
has "Not planned needs a dated answer" "Each \`Not planned:\` line needs a dated user answer"
has "picks bounded to what the user gets" "a choice the user's words do not fix that changes what the user gets; how-to-build choices are not picks"
has "pick with no answer is blocking" "A pick with no such answer makes the line \`yes\`"
lacks "max_iterations gone" "max_iterations"
has "round rule pointer" "the Gates section of the \`dae\` skill"
has "proposal questions file path" "proposals/<plan-id>.questions.md"
has "questions file wording" "questions file"
lacks "spec read-back gone" "the spec's read-back"

echo "pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
