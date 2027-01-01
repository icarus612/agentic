#!/usr/bin/env bash
# push-pr-confirmation.test.sh: contract tests for push-pr confirm-check blocks (packet C) and dae wording (packet D).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
HOOKS_DIR=$(flat_hooks claude)
PUSH_MD="$REPO_ROOT/agent-agnostic/skills/push-pr/SKILL.md"
DAE_MD="$REPO_ROOT/agent-agnostic/skills/dae/SKILL.md"
BD_MD="$REPO_ROOT/agent-agnostic/skills/dae/build-dispatch.md"
RECORD="$HOOKS_DIR/confirm-record.sh"
CHECK="$HOOKS_DIR/confirm-check.sh"

PASS=0
FAIL=0
SCRATCH=("$HOOKS_DIR")
trap 'for d in "${SCRATCH[@]:-}"; do [ -n "$d" ] && rm -rf "$d"; done' EXIT

pass() { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; FAIL=$((FAIL + 1)); }
scratch() { local d; d=$(mktemp -d); SCRATCH+=("$d"); printf '%s' "$d"; }

# 00: syntax of the hooks this test executes
for h in "$RECORD" "$CHECK"; do
  if [ -f "$h" ] && bash -n "$h" 2>/dev/null; then
    pass "00: bash -n $(basename "$h")"
  else
    fail "00: bash -n $(basename "$h")" "missing or syntax error"
  fi
done

section() {
  awk -v heading="$1" '
    { norm = $0; gsub(/`/, "", norm) }
    /^```/ { fence = !fence; if (infile) print; next }
    !fence && norm == heading { infile = 1; next }
    infile && !fence && /^###? / { exit }
    infile { print }
  ' "$PUSH_MD"
}

OPEN_SEC=$(section "### --stage open-draft")
UPD_SEC=$(section "### --stage update")
FIN_SEC=$(section "### --stage finalize")

extract_block() {
  local marker="$1" n
  n=$(grep -nxF "$marker" "$PUSH_MD" | head -1 | cut -d: -f1)
  [ -n "$n" ] || return 1
  awk -v start="$n" '
    NR <= start { next }
    NR == start + 1 { if ($0 !~ /^```sh/) exit 1; next }
    /^```/ { exit }
    { print }
  ' "$PUSH_MD"
}

M_OPEN='<!-- confirm-check-open-draft -->'
M_FIN='<!-- confirm-check-finalize -->'
BLOCK_OPEN=$(extract_block "$M_OPEN")
BLOCK_FIN=$(extract_block "$M_FIN")
C_OPEN='<!-- confirm-consume-open-draft -->'
C_FIN='<!-- confirm-consume-finalize -->'
CONSUME_OPEN=$(extract_block "$C_OPEN")
CONSUME_FIN=$(extract_block "$C_FIN")

# 1: frontmatter context: fork
FM=$(awk 'NR==1 && /^---$/ {f=1; next} f && /^---$/ {exit} f {print}' "$PUSH_MD")
if printf '%s\n' "$FM" | grep -qx 'context: fork'; then
  pass "1: frontmatter has context: fork"
else
  fail "1: frontmatter has context: fork" "fm=[$FM]"
fi

# 2 and 6: worktree and refspec matcher over push command lines
push_line_ok() {
  printf '%s' "$1" | grep -qF 'git -C <worktree> push' \
    && printf '%s' "$1" | grep -qF '<branch>:<branch>' \
    && ! printf '%s' "$1" | grep -qE 'git push( -u)? origin'
}

GIT_PUSH='git( -C (<[^>]*>|[^ ]+))? push'
PUSH_LINES=$(sed 's/[Bb]are `git push`//g' "$PUSH_MD" \
  | grep -E "$GIT_PUSH( -u)? origin|$GIT_PUSH *(\$|[^\`[:alnum:]])" || true)
bad=""
count=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  count=$((count + 1))
  push_line_ok "$line" || bad="$bad|$line"
done <<< "$PUSH_LINES"
if [ "$count" -ge 3 ] && [ -z "$bad" ]; then
  pass "2: every non-force push line uses git -C <worktree> push and <branch>:<branch> ($count lines)"
else
  fail "2: every non-force push line uses git -C <worktree> push and <branch>:<branch>" "count=$count bad=[$bad]"
fi

for spec in "open-draft:push -u origin:$OPEN_SEC" "update:push origin:$UPD_SEC" "finalize:push origin:$FIN_SEC"; do
  nm="${spec%%:*}"
  rest="${spec#*:}"
  cmd="git -C <worktree> ${rest%%:*} <branch>:<branch>"
  if printf '%s' "${rest#*:}" | grep -qF "$cmd"; then
    pass "2: $nm section pushes with $cmd"
  else
    fail "2: $nm section pushes with $cmd" "missing"
  fi
done

if push_line_ok 'git -C <worktree> push origin <branch>:<branch>' \
   && push_line_ok 'git -C <worktree> push -u origin <branch>:<branch>' \
   && ! push_line_ok 'git -C <worktree> push origin feature/x' \
   && ! push_line_ok 'git push origin <branch>:<branch>' \
   && ! push_line_ok 'git push -u origin <branch>:<branch>'; then
  pass "6: push matcher control (accepts -C refspec, rejects bare branch and missing -C)"
else
  fail "6: push matcher control" "matcher wrong"
fi

DENIAL_SENTENCE='Write the path and the branch out in full, never as a variable; a push that is refused with the right form in the message may be run once in that form.'
if tr '\n' ' ' < "$PUSH_MD" | tr -s ' ' | grep -qF "$DENIAL_SENTENCE"; then
  pass "2: file holds the write-out-in-full sentence"
else
  fail "2: file holds the write-out-in-full sentence" "missing"
fi

# 3: marked blocks exist with the right action and --consume
check3() {
  local name="$1" block="$2" action="$3" want="$4" label="check"
  [ "$want" = yes ] && label="consume"
  local ok=1
  [ -n "$block" ] && printf '%s' "$block" | grep -qF 'confirm-check.sh' \
    && printf '%s' "$block" | grep -qF -e "--action $action" || ok=0
  if [ "$want" = yes ]; then
    printf '%s' "$block" | grep -qF -e '--consume' || ok=0
  else
    ! printf '%s' "$block" | grep -qF -e '--consume' || ok=0
  fi
  if [ "$ok" -eq 1 ]; then
    pass "3: $name $label block runs confirm-check.sh --action $action (--consume=$want)"
  else
    fail "3: $name $label block runs confirm-check.sh --action $action (--consume=$want)" "block=[$block]"
  fi
}
check3 open-draft "$BLOCK_OPEN" push-pr-open-draft no
check3 open-draft "$CONSUME_OPEN" push-pr-open-draft yes
check3 finalize "$BLOCK_FIN" push-pr-finalize no
check3 finalize "$CONSUME_FIN" push-pr-finalize yes
for pair in "open-draft check:$BLOCK_OPEN" "open-draft consume:$CONSUME_OPEN"; do
  if printf '%s' "${pair#*:}" | grep -qF -e '--pr none'; then
    pass "3: ${pair%%:*} block passes --pr none"
  else
    fail "3: ${pair%%:*} block passes --pr none" "block=[${pair#*:}]"
  fi
done
for pair in "finalize check:$BLOCK_FIN" "finalize consume:$CONSUME_FIN"; do
  if printf '%s' "${pair#*:}" | grep -qF -e '--pr "$PR_NUMBER"'; then
    pass "3: ${pair%%:*} block passes --pr \"\$PR_NUMBER\""
  else
    fail "3: ${pair%%:*} block passes --pr \"\$PR_NUMBER\"" "block=[${pair#*:}]"
  fi
done

# 4: execute blocks against fixtures built with the real recorder
REPO_SLUG="acme/widgets"
BRANCH_NAME="feature/x"

build_fixture() {
  local action="$1" pr="$2" root run_dir home sid tuid q payload
  root=$(scratch)
  run_dir="$root/run/.artifacts"
  home="$root/home"
  mkdir -p "$run_dir" "$home/.claude/projects/p"
  : > "$run_dir/progress-log.md"
  sid="sess-$action"
  tuid="toolu_$action"
  q="Proceed with $action? [confirm action=$action repo=$REPO_SLUG branch=$BRANCH_NAME pr=$pr run-dir=$run_dir]"
  Q="$q" SID="$sid" TUID="$tuid" python3 -c '
import json, os
q = os.environ["Q"]
print(json.dumps({"session_id": os.environ["SID"], "tool_name": "AskUserQuestion",
  "tool_use_id": os.environ["TUID"],
  "tool_input": {"questions": [{"question": q, "options": [{"label": "Approve"}]}]},
  "tool_response": {"questions": [{"question": q}], "answers": {q: "Approve"}}}))
' > "$root/payload.json"
  Q="$q" TUID="$tuid" python3 -c '
import json, os
q = os.environ["Q"]
print(json.dumps({"type": "assistant", "message": {"role": "assistant", "content": [
  {"type": "tool_use", "id": os.environ["TUID"], "name": "AskUserQuestion",
   "input": {"questions": [{"question": q, "header": "Confirm", "options": [{"label": "Approve", "description": "go"}], "multiSelect": False}]}}]}}))
print(json.dumps({"type": "user", "message": {"role": "user", "content": [
  {"type": "tool_result", "tool_use_id": os.environ["TUID"], "content": "ok"}]},
  "toolUseResult": {"questions": [{"question": q}], "answers": {q: "Approve"}}}))
' > "$home/.claude/projects/p/$sid.jsonl"
  HOME="$home" "$RECORD" < "$root/payload.json" >/dev/null 2>&1
  FIX_ROOT="$root"
  FIX_RUN="$run_dir"
  FIX_HOME="$home"
}

run_block() {
  local block="$1" run_dir="$2" home="$3" pr="$4" f
  f=$(mktemp)
  printf '%s\n' "$block" > "$f"
  RUN_DIR="$run_dir" REPO="$REPO_SLUG" BRANCH="$BRANCH_NAME" PR_NUMBER="$pr" \
    HOME="$home" PATH="$HOOKS_DIR:$PATH" env -u CLAUDE_CONFIG_DIR bash "$f" </dev/null >/dev/null 2>"$f.err"
  RB_CODE=$?
  RB_ERR=$(cat "$f.err")
  rm -f "$f" "$f.err"
}

exec_case() {
  local name="$1" check="$2" consume="$3" action="$4" pr="$5" prnum="$6" empty
  if [ -z "$check" ] || [ -z "$consume" ]; then
    fail "4: $name blocks execute" "check or consume block missing"
    return
  fi
  build_fixture "$action" "$pr"
  run_block "$check" "$FIX_RUN" "$FIX_HOME" "$prnum"
  [ "$RB_CODE" -eq 0 ] && pass "4: $name check block exits 0 with matching record" \
    || fail "4: $name check block exits 0 with matching record" "rc=$RB_CODE err=[$RB_ERR]"
  run_block "$check" "$FIX_RUN" "$FIX_HOME" "$prnum"
  [ "$RB_CODE" -eq 0 ] && pass "4: $name check block does not consume (second run still 0)" \
    || fail "4: $name check block does not consume (second run still 0)" "rc=$RB_CODE err=[$RB_ERR]"
  run_block "$consume" "$FIX_RUN" "$FIX_HOME" "$prnum"
  [ "$RB_CODE" -eq 0 ] && pass "4: $name consume block exits 0 after checks" \
    || fail "4: $name consume block exits 0 after checks" "rc=$RB_CODE err=[$RB_ERR]"
  run_block "$consume" "$FIX_RUN" "$FIX_HOME" "$prnum"
  [ "$RB_CODE" -ne 0 ] && pass "4: $name consume block refuses on replay" \
    || fail "4: $name consume block refuses on replay" "rc=0"
  run_block "$check" "$FIX_RUN" "$FIX_HOME" "$prnum"
  [ "$RB_CODE" -ne 0 ] && pass "4: $name check block refuses after consume" \
    || fail "4: $name check block refuses after consume" "rc=0"
  empty=$(scratch)
  mkdir -p "$empty/.artifacts"
  : > "$empty/.artifacts/progress-log.md"
  run_block "$check" "$empty/.artifacts" "$FIX_HOME" "$prnum"
  [ "$RB_CODE" -ne 0 ] && pass "4: $name check block refuses with no record" \
    || fail "4: $name check block refuses with no record" "rc=0"
  run_block "$consume" "$empty/.artifacts" "$FIX_HOME" "$prnum"
  [ "$RB_CODE" -ne 0 ] && pass "4: $name consume block refuses with no record" \
    || fail "4: $name consume block refuses with no record" "rc=0"
}

exec_case open-draft "$BLOCK_OPEN" "$CONSUME_OPEN" push-pr-open-draft none none
exec_case finalize "$BLOCK_FIN" "$CONSUME_FIN" push-pr-finalize 12 12

# 5: line order within sections
order_case() {
  local name="$1" sec="$2" check_m="$3" consume_m="$4" cmd_re="$5" last_re="$6" m c l k ok
  m=$(printf '%s\n' "$sec" | grep -nxF "$check_m" | head -1 | cut -d: -f1)
  c=$(printf '%s\n' "$sec" | grep -nE "$cmd_re" | awk -F: -v m="${m:-0}" '$1>m{print $1; exit}')
  l=$(printf '%s\n' "$sec" | grep -nE "$last_re" | awk -F: -v m="${m:-0}" '$1>m{print $1; exit}')
  k=$(printf '%s\n' "$sec" | grep -nxF "$consume_m" | head -1 | cut -d: -f1)
  ok=0
  if [ -n "$m" ] && [ -n "$c" ] && [ -n "$l" ] && [ -n "$k" ] \
     && [ "$m" -lt "$c" ] && [ "$c" -le "$l" ] && [ "$l" -lt "$k" ]; then ok=1; fi
  if [ "$ok" -eq 1 ]; then
    pass "5: $name order check ($m) < action ($c..$l) < consume ($k)"
  else
    fail "5: $name order check < action < consume" "check=[$m] first=[$c] last=[$l] consume=[$k]"
  fi
}
order_case open-draft "$OPEN_SEC" "$M_OPEN" "$C_OPEN" 'git -C <worktree> push -u origin' 'gh pr create --draft'
order_case finalize "$FIN_SEC" "$M_FIN" "$C_FIN" 'Flip draft to ready.*`gh pr ready`' '`gh pr ready`'

file_order() {
  local name="$1" a="$2" b="$3" la lb
  la=$(grep -nxF "$a" "$PUSH_MD" | head -1 | cut -d: -f1)
  lb=$(grep -nxF "$b" "$PUSH_MD" | head -1 | cut -d: -f1)
  if [ -n "$la" ] && [ -n "$lb" ] && [ "$la" -lt "$lb" ]; then
    pass "5: $name check marker precedes consume marker in file"
  else
    fail "5: $name check marker precedes consume marker in file" "check=[$la] consume=[$lb]"
  fi
}
file_order open-draft "$M_OPEN" "$C_OPEN"
file_order finalize "$M_FIN" "$C_FIN"

# 7: only open-draft creates a PR
for pair in "update:$UPD_SEC" "finalize:$FIN_SEC"; do
  nm="${pair%%:*}"
  body="${pair#*:}"
  if [ -z "$body" ]; then
    fail "7: $nm section free of PR creation" "section empty"
    continue
  fi
  if printf '%s' "$body" | grep -qiE 'gh pr create|create_pull_request|Retry a missing PR'; then
    fail "7: $nm section free of PR creation" "found a creation or retry mention"
  else
    pass "7: $nm section free of PR creation"
  fi
done
if printf '%s' "$FIN_SEC" | grep -qi 'no open PR' && printf '%s' "$FIN_SEC" | grep -qF 'open-draft'; then
  pass "7: finalize section refuses with 'no open PR' and names open-draft"
else
  fail "7: finalize section refuses with 'no open PR' and names open-draft" "section lacks wording"
fi
if printf '%s' "$OPEN_SEC" | grep -qF 'gh pr create --draft'; then
  pass "7: open-draft section keeps gh pr create --draft"
else
  fail "7: open-draft section keeps gh pr create --draft" "missing"
fi

# 8: retry wording in dae and build-dispatch
dae_bullet=$(awk '
  /^- \*\*Open the draft PR\*\*/ { f = 1; print; next }
  f && /^- / { exit }
  f { print }
' "$DAE_MD")
bd_step=$(awk '
  /^4\. / { f = 1; print; next }
  f && /^[0-9]+\. / { exit }
  f { print }
' "$BD_MD")
for pair in "dae Open-the-draft-PR bullet:$dae_bullet" "build-dispatch step 4:$bd_step"; do
  nm="${pair%%:*}"
  body="${pair#*:}"
  if [ -z "$body" ]; then
    fail "8: $nm retry wording" "text not found"
    continue
  fi
  if printf '%s' "$body" | grep -qF 'retried only by re-running' \
     && printf '%s' "$body" | grep -qF 'open-draft' \
     && printf '%s' "$body" | grep -qF 'new confirmation' \
     && ! printf '%s' "$body" | grep -qF 'next `update` event' \
     && ! printf '%s' "$body" | grep -qF 'retry point'; then
    pass "8: $nm retry wording"
  else
    fail "8: $nm retry wording" "body=[$body]"
  fi
done

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
