#!/usr/bin/env bash
# push-pr-confirmation.test.sh: contract tests for push-pr confirm-check blocks (packet C) and dae wording (packet D).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS_DIR="$REPO_ROOT/agent-agnostic/hooks"
PUSH_MD="$REPO_ROOT/agent-agnostic/skills/push-pr/SKILL.md"
DAE_MD="$REPO_ROOT/agent-agnostic/skills/dae/SKILL.md"
BD_MD="$REPO_ROOT/agent-agnostic/skills/dae/build-dispatch.md"
RECORD="$HOOKS_DIR/confirm-record.sh"
CHECK="$HOOKS_DIR/confirm-check.sh"

PASS=0
FAIL=0
SCRATCH=()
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

# 1: frontmatter context: fork
FM=$(awk 'NR==1 && /^---$/ {f=1; next} f && /^---$/ {exit} f {print}' "$PUSH_MD")
if printf '%s\n' "$FM" | grep -qx 'context: fork'; then
  pass "1: frontmatter has context: fork"
else
  fail "1: frontmatter has context: fork" "fm=[$FM]"
fi

# 2 and 6: refspec matcher over git push lines
push_line_ok() { printf '%s' "$1" | grep -qF '<branch>:<branch>'; }

PUSH_LINES=$(grep -F 'git push' "$PUSH_MD" | sed 's/[Bb]are `git push`//g' \
  | grep -E 'git push( -u)? origin|git push *($|[^`[:alnum:]])' || true)
bad=""
count=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  count=$((count + 1))
  push_line_ok "$line" || bad="$bad|$line"
done <<< "$PUSH_LINES"
if [ "$count" -ge 3 ] && [ -z "$bad" ]; then
  pass "2: every non-force git push line uses <branch>:<branch> ($count lines)"
else
  fail "2: every non-force git push line uses <branch>:<branch>" "count=$count bad=[$bad]"
fi

if push_line_ok 'git push origin <branch>:<branch>' && ! push_line_ok 'git push origin feature/x'; then
  pass "6: refspec matcher control (accepts refspec, rejects bare branch)"
else
  fail "6: refspec matcher control" "matcher wrong"
fi

# 3: marked blocks exist with the right action and --consume
check3() {
  local name="$1" block="$2" action="$3"
  if [ -n "$block" ] && printf '%s' "$block" | grep -qF 'confirm-check.sh' \
     && printf '%s' "$block" | grep -qF -e "--action $action" \
     && printf '%s' "$block" | grep -qF -e '--consume'; then
    pass "3: $name block runs confirm-check.sh --action $action --consume"
  else
    fail "3: $name block runs confirm-check.sh --action $action --consume" "block=[$block]"
  fi
}
check3 open-draft "$BLOCK_OPEN" push-pr-open-draft
check3 finalize "$BLOCK_FIN" push-pr-finalize
if printf '%s' "$BLOCK_OPEN" | grep -qF -e '--pr none'; then
  pass "3: open-draft block passes --pr none"
else
  fail "3: open-draft block passes --pr none" "block=[$BLOCK_OPEN]"
fi
if printf '%s' "$BLOCK_FIN" | grep -qF -e '--pr "$PR_NUMBER"'; then
  pass "3: finalize block passes --pr \"\$PR_NUMBER\""
else
  fail "3: finalize block passes --pr \"\$PR_NUMBER\"" "block=[$BLOCK_FIN]"
fi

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
  local name="$1" block="$2" action="$3" pr="$4" prnum="$5"
  if [ -z "$block" ]; then
    fail "4: $name block executes (match -> 0, empty run dir -> non-0)" "block missing"
    return
  fi
  build_fixture "$action" "$pr"
  run_block "$block" "$FIX_RUN" "$FIX_HOME" "$prnum"
  if [ "$RB_CODE" -eq 0 ]; then
    pass "4: $name block exits 0 with matching approved record"
  else
    fail "4: $name block exits 0 with matching approved record" "rc=$RB_CODE err=[$RB_ERR]"
  fi
  run_block "$block" "$FIX_RUN" "$FIX_HOME" "$prnum"
  if [ "$RB_CODE" -ne 0 ]; then
    pass "4: $name block refuses on replay (record consumed)"
  else
    fail "4: $name block refuses on replay (record consumed)" "rc=0"
  fi
  local empty
  empty=$(scratch)
  mkdir -p "$empty/.artifacts"
  : > "$empty/.artifacts/progress-log.md"
  run_block "$block" "$empty/.artifacts" "$FIX_HOME" "$prnum"
  if [ "$RB_CODE" -ne 0 ]; then
    pass "4: $name block refuses with no record"
  else
    fail "4: $name block refuses with no record" "rc=0"
  fi
}

exec_case open-draft "$BLOCK_OPEN" push-pr-open-draft none none
exec_case finalize "$BLOCK_FIN" push-pr-finalize 12 12

# 5: line order within sections
order_case() {
  local name="$1" sec="$2" marker="$3" cmd_re="$4" m c
  m=$(printf '%s\n' "$sec" | grep -nxF "$marker" | head -1 | cut -d: -f1)
  c=$(printf '%s\n' "$sec" | grep -nE "$cmd_re" | head -1 | cut -d: -f1)
  if [ -n "$m" ] && [ -n "$c" ] && [ "$m" -lt "$c" ]; then
    pass "5: $name check precedes its action (marker line $m < line $c)"
  else
    fail "5: $name check precedes its action" "marker=[$m] action=[$c]"
  fi
}
order_case open-draft "$OPEN_SEC" "$M_OPEN" 'git push -u origin'
order_case finalize "$FIN_SEC" "$M_FIN" 'Flip draft to ready.*`gh pr ready`'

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
