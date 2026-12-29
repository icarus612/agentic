#!/usr/bin/env bash
# Contract test: planner.md asks instead of guessing (l1, subphases 1.1 to 1.4).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLANNER="$REPO_ROOT/agent-agnostic/agents/planner.md"

PASS=0; FAIL=0

ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

has() {
  grep -qF -- "$2" "$PLANNER" && ok "$1" || bad "$1" "missing: $2"
}
gone() {
  if grep -qF -- 'name: planner' "$PLANNER" && ! grep -qF -- "$2" "$PLANNER"; then
    ok "$1"
  else
    bad "$1" "still present (or control failed): $2"
  fi
}

echo "planner asks-instead-of-guessing contract"

if [ ! -f "$PLANNER" ]; then
  bad "planner.md exists" "missing: $PLANNER"
  printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
  exit 1
fi
ok "planner.md exists"

grep -qF -- 'name: planner' "$PLANNER" \
  && ok "control: grep hits known line (name: planner)" \
  || bad "control: grep hits known line (name: planner)" "grep is broken or file wrong"

echo "1.1"
gone "old 'mark every assumption' wording removed" "mark every assumption you couldn't verify"
has "pick definition" "A pick is a choice the user's words do not fix that changes what the user gets"
has "build choices stay with planner" "how the work is built"
has "pick needs dated user answer" "dated user answer"
has "current guess shown for each pick" "Show your current guess as your option for each pick"
has "Not planned goes to user as question" "unless a dated user answer already settles it"
has "gate correction appended to Ask of record" "A correction the user gives at the plan gate amends the plan and is appended verbatim to the Ask of record"
gone "old 'gets no Ask of record entry' removed" "gets no Ask of record entry"
has "needs-input covers any question" "any question above"
gone "old 'out of planning's reach' removed" "out of planning's reach"
has "question shape: blocking or not" "blocking or not"
has "question shape: 2 to 3 options" "2 to 3 options"
has "question shape: each option says what happens" "each saying what happens"
gone "gate correction no longer excluded from Ask of record" "(not a gate correction)"
has "question shape: (current guess) mark" "(current guess)"
has "question shape: (recommended) distinct mark" "(recommended)"
has "questions file path" "<plans-dir>/proposals/<plan-id>.questions.md"
has "questions file after promotion" "after promotion the file is \`questions.md\`"
has "answers appended to spec Ask of record" "appended verbatim to the spec's Ask of record"
has "answers marked answered" "marked answered"
has "Return section names questions file" "questions file path when one exists"

echo "1.2"
has "ask at any step" "ask at any step"
has "blocking question returned at once" "A blocking question is returned at once"
has "blocker count did not go down" "did not go down"
has "questions written before redrafting" "before redrafting"
has "first possible round is round 2" "round 2"
has "revision loop rewrite-fresh sentence kept" "rewrite the plan fresh from the accumulated decisions"

echo "1.3"
has "Read-back section" "## Read-back"
has "read-back before the first draft" "before the first draft"
has "read-back on new or changed ask" "new or changed ask"
has "confirmation line" "Confirmed by the user <MM-DD-YY>: \"<the user's words>\""

echo "1.4"
has "smallest pieces possible" "smallest pieces possible"
has "Detail every piece" "Detail every piece"
has "phases only when too big" "phases only when too big"
has "old lane-merge sentence kept" "when two lanes might overlap and the overlap can't be hoisted, MERGE them"

echo "old invariants"
has "invariant: Explore before you assert" "Explore before you assert"
has "invariant: Pin the stack from manifests" "Pin the stack from manifests"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
