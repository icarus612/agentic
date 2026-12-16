#!/usr/bin/env bash
# Contract test: review gates (plan/code/pr) carry the spec.md / spec-format wiring.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SK_PLAN="$REPO_ROOT/agent-agnostic/skills/review-plan/SKILL.md"
SK_CODE="$REPO_ROOT/agent-agnostic/skills/review-code/SKILL.md"
SK_PR="$REPO_ROOT/agent-agnostic/skills/review-pr/SKILL.md"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

FAILED=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILED=1; }
check() { local name="$1"; shift; if "$@"; then pass "$name"; else fail "$name"; fi; }
check_not() { local name="$1"; shift; if "$@"; then fail "$name"; else pass "$name"; fi; }

file_has() { [ -f "$1" ] && grep -qF -- "$2" "$1"; }
rules_has() {
  [ -f "$1" ] && [ "$(sed -n '1p' "$1")" = "---" ] \
    && sed -n '2,/^---$/p' "$1" | grep '^rules:' | grep -qF -- "$2"
}
step7_has() {
  [ -f "$1" ] && sed -n '/^[[:space:]]*7\./,/^[[:space:]]*8\./p' "$1" | grep -qF -- "$2"
}
mutant() { local src="$1" dst="$2"; shift 2; sed "$@" "$src" > "$dst"; }

# G0
for f in "$SK_PLAN" "$SK_CODE" "$SK_PR"; do
  check "G0 exists: ${f#$REPO_ROOT/}" test -f "$f"
done
check "G0 positive control: name: review-plan" file_has "$SK_PLAN" "name: review-plan"
check_not "G0 negative control: absent token not found" file_has "$SK_PLAN" "zz-no-such-token-zz"
check "G0 step 7 located in review-plan" step7_has "$SK_PLAN" "7."

# G1
check "G1 review-plan rules: spec-format" rules_has "$SK_PLAN" "spec-format"
check "G1 review-code rules: spec-format" rules_has "$SK_CODE" "spec-format"
check "G1 review-pr rules: spec-format" rules_has "$SK_PR" "spec-format"

# G2
for t in "spec.md" "spec-format" "Not planned:" "inverted"; do
  check "G2 review-plan step 7 contains: $t" step7_has "$SK_PLAN" "$t"
done
check_not "G2 review-plan lacks stale 'the section \`plan-format\` requires'" \
  file_has "$SK_PLAN" 'the section `plan-format` requires'

# G3
check "G3 review-code contains spec.md" file_has "$SK_CODE" "spec.md"
check "G3 review-code contains Specs" file_has "$SK_CODE" "Specs"

# G4
check "G4 review-pr contains spec.md" file_has "$SK_PR" "spec.md"
check "G4 review-pr contains met" file_has "$SK_PR" "met"
check "G4 review-pr contains \`dropped\`" file_has "$SK_PR" '`dropped`'
check_not "G4 review-pr lacks stale 'A row not \`met\` at the PR gate'" \
  file_has "$SK_PR" 'A row not `met` at the PR gate'

# G5: baseline must pass and the mutant must fail
control() {
  local name="$1" base_ok="$2" mut_ok="$3"
  if [ "$base_ok" = 1 ] && [ "$mut_ok" = 0 ]; then pass "G5 control: $name"
  else fail "G5 control: $name (baseline=$base_ok mutant=$mut_ok)"; fi
}
ok() { if "$@"; then echo 1; else echo 0; fi; }

for pair in "plan:$SK_PLAN" "code:$SK_CODE" "pr:$SK_PR"; do
  n="${pair%%:*}"; src="${pair#*:}"
  mutant "$src" "$TMP/g1-$n.md" '/^rules:/s/spec-format//g'
  control "G1 $n rules without spec-format" \
    "$(ok rules_has "$src" spec-format)" "$(ok rules_has "$TMP/g1-$n.md" spec-format)"
done

mutant "$SK_PLAN" "$TMP/g2.md" 's/Not planned://g'
control "G2 review-plan without 'Not planned:'" \
  "$(ok step7_has "$SK_PLAN" "Not planned:")" "$(ok step7_has "$TMP/g2.md" "Not planned:")"

mutant "$SK_PR" "$TMP/g4.md" 's/dropped//g'
control "G4 review-pr without dropped" \
  "$(ok file_has "$SK_PR" '`dropped`')" "$(ok file_has "$TMP/g4.md" '`dropped`')"

SKILLS_DIR="$REPO_ROOT/agent-agnostic/skills"
DAE_BUILD="$SKILLS_DIR/dae/build.md"
DAE_SKILL="$SKILLS_DIR/dae/SKILL.md"

first_line() { grep -n -i -- "$2" "$1" | head -n1 | cut -d: -f1; }
last_line() { grep -n -i -- "$2" "$1" | tail -n1 | cut -d: -f1; }
auth_before_approve() {
  local a p
  a="$(first_line "$1" 'authorize')"; p="$(last_line "$1" 'approve')"
  [ -n "$a" ] && [ -n "$p" ] && [ "$a" -lt "$p" ]
}

# G6 plan-gate / authorize wiring
for f in "$DAE_BUILD" "$DAE_SKILL" "$SK_PLAN"; do
  check "G6 plan-gate in ${f#$REPO_ROOT/}" file_has "$f" "plan-gate"
done
check "G6 review-plan mentions guard-hook-edits" file_has "$SK_PLAN" "guard-hook-edits"
for f in "$DAE_BUILD" "$DAE_SKILL"; do
  check "G6 authorize in ${f#$REPO_ROOT/}" file_has "$f" "authorize"
  check "G6 authorize question precedes approve in ${f#$REPO_ROOT/}" auth_before_approve "$f"
done

# G7 every plan-lifecycle promote carries --commit
promote_all="$(grep -rnoE 'plan-lifecycle\.sh promote( <[a-z-]+>)?' "$SKILLS_DIR" | wc -l)"
promote_commit="$(grep -rnoE 'plan-lifecycle\.sh promote( <[a-z-]+>)? --commit' "$SKILLS_DIR" | wc -l)"
check "G7 promote mentions exist" test "$promote_all" -gt 0
check "G7 every promote has --commit ($promote_all vs $promote_commit)" test "$promote_all" -eq "$promote_commit"

# G8 unfinished-items wiring
SK_DOCLOCAL="$SKILLS_DIR/document-local/SKILL.md"
PLANNER="$REPO_ROOT/agent-agnostic/agents/planner.md"
R_PLANFMT="$REPO_ROOT/agent-agnostic/rules/plan-format.md"

strip_key() { local src="$1" dst="$2" key="$3" content; content="$(cat "$src")"; printf '%s\n' "${content//"$key"/}" > "$dst"; }
line_of() { grep -nF -- "$2" "$1" | head -n1 | cut -d: -f1; }
line_has_both() { [ -f "$1" ] && grep -F -- "$2" "$1" | grep -qF -- "$3"; }
save_before_gate() {
  local s g
  s="$(line_of "$1" '- **Save unfinished items**')"; g="$(line_of "$1" '- **PR gate')"
  [ -n "$s" ] && [ -n "$g" ] && [ "$s" -lt "$g" ]
}
amend_mentions_save() { line_has_both "$1" 'amendable at ANY stage' 'Save unfinished items'; }

g8_i=0
g8_has() {
  local file="$1" key="$2" mut
  g8_i=$((g8_i + 1)); mut="$TMP/g8-$g8_i.md"
  check "G8 ${file#$REPO_ROOT/} contains: $key" file_has "$file" "$key"
  strip_key "$file" "$mut" "$key"
  control "G8 ${file#$REPO_ROOT/} without: $key" "$(ok file_has "$file" "$key")" "$(ok file_has "$mut" "$key")"
}
g8_fn() {
  local label="$1" file="$2" key="$3" fn="$4"; shift 4
  g8_i=$((g8_i + 1)); local mut="$TMP/g8-$g8_i.md"
  check "G8 $label" "$fn" "$file" "$@"
  strip_key "$file" "$mut" "$key"
  control "G8 $label (key removed: $key)" "$(ok "$fn" "$file" "$@")" "$(ok "$fn" "$mut" "$@")"
}

for k in 'check-unfinished.sh' '### Unfinished items' 'standalone'; do g8_has "$SK_PR" "$k"; done
g8_fn "review-pr list check names unfinished-items.md and HEAD" "$SK_PR" "HEAD" line_has_both "unfinished-items.md" "HEAD"

for k in 'check-unfinished.sh' 'proposals/.gitattributes'; do g8_has "$DAE_SKILL" "$k"; done
g8_fn "dae Save unfinished items precedes PR gate bullet" "$DAE_SKILL" '**Save unfinished items**' save_before_gate
g8_fn "dae amendable bullet mentions Save unfinished items" "$DAE_SKILL" 'Save unfinished items' amend_mentions_save

for k in 'unfinished-items.md' 'Saved from:' 'merge=union'; do g8_has "$PLANNER" "$k"; done
for k in 'declined:' 'check-unfinished.sh'; do g8_has "$SK_DOCLOCAL" "$k"; done
for k in 'unfinished-items.md' 'never promoted'; do g8_has "$R_PLANFMT" "$k"; done

attr_line() { grep -oE 'unfinished-items\.md merge=union' "$PLANNER" | head -n1; }
ENTRY_A='- **12-15-26, a.** Asked: "x" Missing: y. Stopped: z. Saved from: p S1'
ENTRY_B='- **12-15-26, b.** Asked: "x" Missing: y. Stopped: z. Saved from: p S1'

merge_case() {
  local dir="$1" attrs="$2" g="git -C $1 -c user.name=t -c user.email=t@t"
  git init -q "$dir" || return 9
  mkdir -p "$dir/proposals"
  [ -n "$attrs" ] && printf '%s\n' "$attrs" > "$dir/proposals/.gitattributes"
  printf '# Unfinished items\n\n' > "$dir/proposals/unfinished-items.md"
  $g add proposals >/dev/null && $g commit -q -m base || return 9
  local base; base="$($g rev-parse --abbrev-ref HEAD)"
  $g checkout -q -b ba && printf '%s\n' "$ENTRY_A" >> "$dir/proposals/unfinished-items.md" \
    && $g commit -q -am a || return 9
  $g checkout -q "$base" && $g checkout -q -b bb && printf '%s\n' "$ENTRY_B" >> "$dir/proposals/unfinished-items.md" \
    && $g commit -q -am b || return 9
  $g merge -q --no-edit ba >/dev/null 2>&1
}
merge_clean_with_both() {
  merge_case "$1" "$2" || return 1
  grep -qxF -- "$ENTRY_A" "$1/proposals/unfinished-items.md" && grep -qxF -- "$ENTRY_B" "$1/proposals/unfinished-items.md"
}

merge_conflicts() {
  local rc
  merge_case "$1" "$2"; rc=$?
  [ "$rc" -eq 1 ] && grep -q '^<<<<<<<' "$1/proposals/unfinished-items.md"
}

ATTR="$(attr_line)"
check "G8 planner attribute line extracted" test -n "$ATTR"
check "G8 union merge keeps both entries" merge_clean_with_both "$TMP/g8-merge-union" "$ATTR"
check "G8 control: merge without .gitattributes stops on a conflict" merge_conflicts "$TMP/g8-merge-plain" ""

[ "$FAILED" = 0 ] && exit 0
exit 1
