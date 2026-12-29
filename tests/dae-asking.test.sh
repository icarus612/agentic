#!/usr/bin/env bash
# Contract test: dae shared ask step, round rule and progress page.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DAE="$REPO_ROOT/agent-agnostic/skills/dae"
SKILL="$DAE/SKILL.md"
SKILLS="$REPO_ROOT/agent-agnostic/skills"
RULE="$REPO_ROOT/agent-agnostic/rules/ask-via-wizard.md"
YAML="$DAE/workflows.yaml"
STEP='**Ask the user the planner'"'"'s questions**'

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
has() { grep -qF -- "$1" "$2"; }
check_has() { if has "$2" "$3"; then ok "$1"; else bad "$1" "missing: $2"; fi; }
check_gone() {
  local n
  n=$(grep -rF -- "$2" "$SKILLS" | wc -l)
  if [ "$n" -eq 0 ]; then ok "$1"; else bad "$1" "$n lines still say: $2"; fi
}

echo "dae asking contract"

check_has "control: grep hits a known phrase" "Open a proposal for human review" "$SKILL"
n=$(grep -rF -- "Open a proposal for human review" "$SKILLS" | wc -l)
[ "$n" -gt 0 ] && ok "control: recursive grep finds a known phrase" || bad "control: recursive grep finds a known phrase" "grep is broken"

echo "3.1 shared ask step"
[ "$(sha256sum "$RULE" | cut -d' ' -f1)" = 61d8be316e42c2d3e232ac0ca8e45cfbd8984f234f103d5a231195033b0b861a ] \
  && ok "ask-via-wizard.md unchanged" || bad "ask-via-wizard.md unchanged" "sha256 differs"
[ "$(sha256sum "$YAML" | cut -d' ' -f1)" = 0a2a630f5627468b422efcf70f70b4d4ee8167144b65cbab9e53687a362d6341 ] \
  && ok "workflows.yaml unchanged" || bad "workflows.yaml unchanged" "sha256 differs"
n=$(grep -cF -- "$STEP" "$SKILL")
[ "$n" -eq 1 ] && ok "step heading appears once in SKILL.md" || bad "step heading appears once in SKILL.md" "count=$n"
for f in build live diagnose sync; do
  check_has "$f.md names the step" "$STEP" "$DAE/$f.md"
done
check_has "read-back is asked first" "unconfirmed \`## Read-back\`" "$SKILL"
check_has "skipped is asked again" 'Never record an answer returned as "skipped" as skipped' "$SKILL"
check_has "both marks" '"(current guess)" and "(recommended)" as two separate marks' "$SKILL"
check_has "answers verbatim" "Copy each answer verbatim" "$SKILL"
check_has "rework correction copied" "Copy a correction the user gives at a plan gate (\`rework\`) or at the sync confirm gate verbatim" "$SKILL"
check_has "blocking question at once" "Ask a blocking question at once" "$SKILL"
check_has "live read-back on every ask" "Every new ask also gets a read-back" "$DAE/live.md"

echo "3.2 round rule"
check_has "round rule names the three reviews" "the plan, code and PR reviews each come to the user after 3 rounds" "$SKILL"
check_has "no-progress trigger" "did not go down from the round before" "$SKILL"
check_has "reset on any visit" "the round count starts again at 3" "$SKILL"
check_has "race rounds follow it" "\`review-race\` rounds follow the same rule" "$SKILL"
check_has "round count in the progress log" "Keep the round count in the progress log" "$SKILL"
check_has "dated user answer" "a divergence passes only with a dated user answer" "$SKILL"
check_gone "unrecorded divergence is gone" "unrecorded divergence"
check_gone "max 3 revision loops is gone" "max 3 revision loops"
check_gone "3 loops escalate is gone" "3 loops → escalate"
check_gone "The cap of 3 is gone" "The cap of 3"
check_gone "cap of 3 gate loops is gone" "cap of 3 gate loops"
check_has "build.md points to the round rule" "round rule" "$DAE/build.md"

echo "3.3 progress page"
check_has "artifact page" "Publish it as a Claude artifact page" "$SKILL"
check_has "slug section" "\`Progress page\` section of the progress log through \`progress-log.sh --set\`" "$SKILL"
check_has "fallback section" "\`Progress table\` section" "$SKILL"
check_has "only writer" "written only through \`progress-log.sh\`" "$SKILL"
check_has "every state change" "update it at every state change" "$SKILL"
check_has "pointer in each report" "Each report to the user points to the page" "$SKILL"
check_has "deleted after the merge" "After the PR merges the page is deleted" "$SKILL"

echo "---"
echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
