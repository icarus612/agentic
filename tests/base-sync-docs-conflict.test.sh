#!/usr/bin/env bash
# Run via tests/run-isolated.sh. [RED] cases fail before the fix; [GREEN] hold before and after.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SW="$REPO_ROOT/agent-agnostic/hooks/scope-writes.sh"
PTG="$REPO_ROOT/agent-agnostic/hooks/parent-tree-guard.sh"
ADAPTER="$REPO_ROOT/agent-specific/antigravity/hooks/agy-hook-adapter.sh"
REGISTER="$REPO_ROOT/agent-specific/antigravity/hooks/agy-agent-register.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

export HOME="$SCRATCH/home"
export XDG_CACHE_HOME="$SCRATCH/xdg"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
unset CLAUDE_WORKFLOWS_DIR CLAUDE_DOCS_DIR CLAUDE_PROJECT_PLANS_DIR CLAUDE_BASE_BRANCH

ERRF="$SCRATCH/err.txt"
OUTF="$SCRATCH/out.txt"
CODE=0
M="" P="" L="" INIT=""

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

finish() {
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  [ "$TOTAL_FAIL" -eq 0 ]
  exit $?
}

g() { git -c user.name=t -c user.email=t@example.com "$@"; }

# mk_fx knobs (env): BASE_NAME, HDR, DOCS_CONFLICT, PLANS_CONFLICT, NO_ORIGIN_REF,
# INCOMING_DEL (main deletes docs/gone.md and a plans file, renames proposals/x.md).
mk_fx() {
  local base="${BASE_NAME:-main}" hdr="${HDR:-${BASE_NAME:-main}}" dc="${DOCS_CONFLICT:-1}" pc="${PLANS_CONFLICT:-0}"
  M=$(mktemp -d -p "$SCRATCH")
  g -C "$M" init -q -b main
  printf '.workflows/\n.artifacts/\n' >"$M/.gitignore"
  mkdir -p "$M/docs" "$M/project-plans" "$M/src"
  printf 'line1 base\nline2\nline3\n' >"$M/docs/changelog"
  printf 'd1\nd2\nd3\n' >"$M/docs/deleted.md"
  printf 'b1\nb2\nb3\nb4\nb5\nb6\nb7\n' >"$M/docs/both.md"
  printf 'm1\n' >"$M/docs/main-only.md"
  printf 'u1\n' >"$M/docs/untouched.md"
  printf 's1\ns2\ns3\n' >"$M/docs/second.md"
  printf 'p1\np2\n' >"$M/project-plans/plans-conflict.md"
  printf 'x\n' >"$M/src/app.js"
  if [ -n "${INCOMING_DEL:-}" ]; then
    mkdir -p "$M/project-plans/proposals"
    printf 'g1\ng2\n' >"$M/docs/gone.md"
    printf 'gp1\ngp2\n' >"$M/project-plans/gone-plan.md"
    printf 'x1\nx2\nx3\nx4\n' >"$M/project-plans/proposals/x.md"
  fi
  g -C "$M" add .gitignore docs project-plans src
  g -C "$M" commit -q -m init
  INIT=$(g -C "$M" rev-parse HEAD)
  mkdir -p "$M/.workflows"
  P="$M/.workflows/run"
  L="$M/.workflows/run-l1"
  g -C "$M" worktree add -q -b feature/run "$P" >/dev/null 2>&1
  g -C "$M" worktree add -q -b feature/run-l1 "$L" feature/run >/dev/null 2>&1
  mkdir -p "$P/.artifacts/lanes"
  {
    printf -- '# Progress log\n\n- Stage: build\n'
    [ "$hdr" != none ] && printf -- '- Base: %s\n' "$hdr"
    printf -- '\n## Gates\n- none\n'
  } >"$P/.artifacts/progress-log.md"

  if [ "$dc" = 1 ]; then
    printf 'line1 lane\nline2\nline3\n' >"$L/docs/changelog"
    printf 'd1 lane\nd2\nd3\n' >"$L/docs/deleted.md"
  fi
  [ "$pc" = 1 ] && printf 'p1 lane\np2\n' >"$L/project-plans/plans-conflict.md"
  printf 'b1 lane\nb2\nb3\nb4\nb5\nb6\nb7\n' >"$L/docs/both.md"
  g -C "$L" add docs project-plans
  g -C "$L" commit -q -m lane

  [ "$base" != main ] && g -C "$M" checkout -q -b "$base" "$INIT"
  printf 'line1 main\nline2\nline3\n' >"$M/docs/changelog"
  g -C "$M" rm -q -f docs/deleted.md
  printf 'b1\nb2\nb3\nb4\nb5\nb6\nb7 main\n' >"$M/docs/both.md"
  printf 'm1 main\n' >"$M/docs/main-only.md"
  printf 'n1\n' >"$M/docs/new-from-main.md"
  mkdir -p "$M/project-plans/completed"
  printf 'plan\n' >"$M/project-plans/completed/new-plan.md"
  printf 'p1 main\np2\n' >"$M/project-plans/plans-conflict.md"
  if [ -n "${INCOMING_DEL:-}" ]; then
    g -C "$M" rm -q -f docs/gone.md project-plans/gone-plan.md
    g -C "$M" mv project-plans/proposals/x.md project-plans/completed/x.md
  fi
  g -C "$M" add docs project-plans
  g -C "$M" commit -q -m main-side
  [ "$base" != main ] && g -C "$M" checkout -q main
  [ -z "${NO_ORIGIN_REF:-}" ] && g -C "$M" update-ref "refs/remotes/origin/$base" "$base"
  [ "$base" != main ] && g -C "$M" update-ref refs/remotes/origin/main main
  return 0
}

do_merge() {
  g -C "$L" merge -q --no-edit "$@" >/dev/null 2>&1
  return 0
}

settle() {
  printf 'line1 resolved\nline2\nline3\n' >"$L/docs/changelog"
  g -C "$L" add docs/changelog
  g -C "$L" rm -q -f docs/deleted.md
}

control() {
  if g -C "$L" ls-files -u | grep -qF -- "$2"; then
    pass "control: $1 is in conflict"
  else
    fail "control: $1 is in conflict" "ls-files -u: $(g -C "$L" ls-files -u | head -c 300)"
    return 1
  fi
}

sw() {
  local at="$1" path="$2" cwd="${3:-$L}" p
  p=$(printf '{"tool_name":"Edit","file_path":"%s","cwd":"%s"' "$path" "$cwd")
  [ -n "$at" ] && p="$p,\"agent_type\":\"$at\",\"agent_id\":\"a1\""
  printf '%s}' "$p" | "$SW" >"$OUTF" 2>"$ERRF"
  CODE=$?
}

ptg() {
  local at="$1" ident=""
  [ -n "$at" ] && ident=",\"agent_type\":\"$at\""
  (cd "$L" && printf '{"cwd":"%s","tool_name":"Bash"%s}' "$L" "$ident" | "$PTG") >"$OUTF" 2>"$ERRF"
  CODE=$?
}

chk() {
  local name="$1" want="$2" needle="${3:-}"
  if [ "$CODE" -ne "$want" ]; then
    fail "$name" "code=$CODE want=$want err=$(head -c 300 "$ERRF")"
    return
  fi
  if [ -n "$needle" ] && ! grep -qF -- "$needle" "$ERRF"; then
    fail "$name" "stderr lacks [$needle]: $(head -c 300 "$ERRF")"
    return
  fi
  pass "$name"
}

sw_allow() { sw "$2" "$3" "${4:-$L}"; chk "$1" 0; }
sw_deny() { sw "$2" "$3" "${4:-$L}"; chk "$1" 2; }
ptg_clean() { ptg "$2"; chk "$1" 0; }
ptg_flag() { ptg "$2"; chk "$1" 2 "$3"; }

ptg_quiet() {
  ptg "$2"
  if [ "$CODE" -ne 0 ]; then
    fail "$1" "code=$CODE err=$(head -c 300 "$ERRF")"
  elif [ -s "$ERRF" ]; then
    fail "$1" "stderr not empty: $(head -c 300 "$ERRF")"
  else
    pass "$1"
  fi
}

ptg_absent() {
  ptg "$2"
  if grep -qF -- "$3" "$ERRF"; then
    fail "$1" "stderr names [$3]: $(head -c 300 "$ERRF")"
  else
    pass "$1"
  fi
}

CL() { printf '%s' "$L/docs/changelog"; }

echo "== conflicting merge, step by step =="
mk_fx
do_merge origin/main
control "docs/changelog" docs/changelog || {
  echo "fixture not in conflict: stopping."
  finish
}
control "docs/deleted.md (modify/delete)" docs/deleted.md

sw_allow "[RED] builder edits conflict file at conflict" builder "$(CL)"
sw_allow "[RED] coder edits conflict file at conflict" coder "$(CL)"
sw_allow "[RED] builder edits modify/delete conflict file" builder "$L/docs/deleted.md"
ptg_clean "[RED] parent-tree-guard clean at conflict" builder

printf 'line1 resolved\nline2\nline3\n' >"$(CL)"
sw_allow "[RED] builder edits conflict file after the edit" builder "$(CL)"
ptg_clean "[RED] parent-tree-guard clean after the edit" builder

g -C "$L" add docs/changelog
g -C "$L" rm -q -f docs/deleted.md
sw_allow "[RED] builder edits conflict file after git add" builder "$(CL)"
sw_allow "[RED] coder edits conflict file after git add" coder "$(CL)"
sw_allow "[RED] builder edits removed conflict file after git rm" builder "$L/docs/deleted.md"
ptg_clean "[RED] parent-tree-guard clean after git add and git rm" builder
ptg_clean "[RED] parent-tree-guard clean for contract-tester after settle" contract-tester
ptg_clean "[RED] parent-tree-guard clean for documenter after settle" documenter
ptg_clean "[RED] parent-tree-guard clean with no agent_type after settle" ""
sw_deny "[GREEN] documenter edit of settled conflict file denied" documenter "$(CL)"

echo "== refusals while the same merge runs =="
sw_deny "[GREEN] builder edit of cleanly merged docs file denied" builder "$L/docs/both.md"
sw_deny "[GREEN] builder edit of docs file only main changed denied" builder "$L/docs/main-only.md"
sw_deny "[GREEN] builder edit of new docs file from main denied" builder "$L/docs/new-from-main.md"
sw_deny "[GREEN] builder edit of untouched docs file denied" builder "$L/docs/untouched.md"
sw_deny "[GREEN] builder write of brand-new docs file denied" builder "$L/docs/brand-new.md"
sw_deny "[GREEN] builder edit of new plans file from main denied" builder "$L/project-plans/completed/new-plan.md"
sw_deny "[GREEN] builder edit of the same docs path in the parent worktree denied" builder "$P/docs/changelog" "$P"
sw_deny "[GREEN] coder edit of the same docs path in the parent worktree denied" coder "$P/docs/changelog" "$P"

echo "== merge committed =="
g -C "$L" commit -q --no-edit
sw_deny "[GREEN] builder edit of conflict file after the merge commit denied" builder "$(CL)"
sw_deny "[GREEN] coder edit of conflict file after the merge commit denied" coder "$(CL)"
ptg_clean "[GREEN] parent-tree-guard clean after the merge commit" builder

echo "== other roles at the lane root =="
mk_fx
do_merge origin/main
control "docs/changelog" docs/changelog
for role in documenter planner committee contract-tester ""; do
  sw_deny "[GREEN] ${role:-none} edit of conflict file denied" "$role" "$(CL)"
done

echo "== changed after the merge is still flagged =="
for variant in unstaged staged untracked-new staged-new plans-unstaged; do
  mk_fx
  do_merge origin/main
  settle
  case "$variant" in
    unstaged)
      printf 'extra\n' >>"$L/docs/both.md"
      target=docs/both.md
      ;;
    staged)
      printf 'extra\n' >>"$L/docs/both.md"
      g -C "$L" add docs/both.md
      target=docs/both.md
      ;;
    untracked-new)
      printf 'new\n' >"$L/docs/brand-new.md"
      target=docs/brand-new.md
      ;;
    staged-new)
      printf 'new\n' >"$L/docs/brand-new.md"
      g -C "$L" add docs/brand-new.md
      target=docs/brand-new.md
      ;;
    plans-unstaged)
      printf 'edited\n' >>"$L/project-plans/completed/new-plan.md"
      target=project-plans/completed/new-plan.md
      ;;
  esac
  ptg_flag "[GREEN] parent-tree-guard flags $target ($variant)" builder "$target"
done

echo "== plans file in conflict =="
DOCS_CONFLICT=0 PLANS_CONFLICT=1 mk_fx
do_merge origin/main
control "project-plans/plans-conflict.md" project-plans/plans-conflict.md
sw_deny "[GREEN] builder edit of plans conflict file denied" builder "$L/project-plans/plans-conflict.md"
sw_deny "[GREEN] coder edit of plans conflict file denied" coder "$L/project-plans/plans-conflict.md"
ptg_flag "[GREEN] parent-tree-guard flags plans conflict file" builder project-plans/plans-conflict.md
ptg_absent "[RED] parent-tree-guard does not name untouched incoming docs file" builder docs/main-only.md
ptg_absent "[RED] parent-tree-guard does not name untouched incoming plans file" builder project-plans/completed/new-plan.md

echo "== header names a base other than main =="
BASE_NAME=release mk_fx
do_merge origin/release
control "docs/changelog" docs/changelog
sw_allow "[RED] builder edits conflict file when merging header base" builder "$(CL)"
ptg_clean "[RED] parent-tree-guard clean when merging header base" builder

echo "== clean merge without commit =="
DOCS_CONFLICT=0 mk_fx
do_merge --no-commit origin/main
if g -C "$L" rev-parse -q --verify MERGE_HEAD >/dev/null && [ -z "$(g -C "$L" ls-files -u)" ]; then
  pass "control: clean --no-commit merge is running without conflicts"
else
  fail "control: clean --no-commit merge is running without conflicts" "MERGE_HEAD or conflicts unexpected"
fi
ptg_clean "[RED] default strategy: untouched incoming docs and plans files not flagged" builder
sw_deny "[GREEN] default strategy: builder edit of incoming docs file denied" builder "$L/docs/main-only.md"

DOCS_CONFLICT=0 mk_fx
do_merge -s recursive --no-commit origin/main
ptg_flag "[GREEN] recursive strategy: incoming docs file still flagged" builder docs/main-only.md

echo "== origin moved past MERGE_HEAD =="
mk_fx
do_merge origin/main
control "docs/changelog" docs/changelog
printf 'later\n' >"$M/docs/later.md"
g -C "$M" add docs/later.md
g -C "$M" commit -q -m later
g -C "$M" update-ref refs/remotes/origin/main main
sw_allow "[RED] builder edits conflict file after origin/main moved on" builder "$(CL)"
ptg_clean "[RED] parent-tree-guard clean after origin/main moved on" builder

echo "== merge of a branch the lane made =="
mk_fx
g -C "$L" checkout -q -b side "$INIT"
printf 'line1 side\nline2\nline3\n' >"$(CL)"
g -C "$L" add docs/changelog
g -C "$L" commit -q -m side
g -C "$L" checkout -q feature/run-l1
do_merge side
control "docs/changelog" docs/changelog
sw_deny "[GREEN] builder edit denied when merging a lane-made branch" builder "$(CL)"
ptg_flag "[GREEN] parent-tree-guard flags docs conflict of a lane-made branch merge" builder docs/changelog

echo "== conflict entries forged without a merge =="
mk_fx
blob=$(g -C "$L" rev-parse HEAD:docs/changelog)
printf '0 0000000000000000000000000000000000000000\tdocs/changelog\n100644 %s 1\tdocs/changelog\n100644 %s 2\tdocs/changelog\n100644 %s 3\tdocs/changelog\n' "$blob" "$blob" "$blob" | g -C "$L" update-index --index-info
control "forged docs/changelog" docs/changelog
sw_deny "[GREEN] builder edit denied with forged entries and no merge" builder "$(CL)"
sw_deny "[GREEN] coder edit denied with forged entries and no merge" coder "$(CL)"

echo "== no merge running =="
mk_fx
sw_deny "[GREEN] builder edit of docs file with no merge denied" builder "$(CL)"
sw_deny "[GREEN] coder edit of docs file with no merge denied" coder "$(CL)"

echo "== second base merge in the same lane =="
mk_fx
do_merge origin/main
settle
g -C "$L" commit -q --no-edit
printf 's1 lane\ns2\ns3\n' >"$L/docs/second.md"
g -C "$L" add docs/second.md
g -C "$L" commit -q -m lane-second
printf 's1 main\ns2\ns3\n' >"$M/docs/second.md"
g -C "$M" add docs/second.md
g -C "$M" commit -q -m main-second
g -C "$M" update-ref refs/remotes/origin/main main
do_merge origin/main
control "docs/second.md" docs/second.md
sw_allow "[RED] builder edits the second merge's conflict file" builder "$L/docs/second.md"
sw_deny "[GREEN] file settled in the first merge is closed again" builder "$(CL)"
sw_deny "[GREEN] coder: file settled in the first merge is closed again" coder "$(CL)"

echo "== base name unknown to the guard =="
BASE_NAME=release HDR=none mk_fx
mkdir -p "$L/.claude"
printf '{"env":{"CLAUDE_BASE_BRANCH":"release"}}\n' >"$L/.claude/settings.local.json"
do_merge origin/release
control "docs/changelog" docs/changelog
sw_deny "[GREEN] no header, lane settings name another base: nothing opens" builder "$(CL)"

echo "== malformed merge state =="
mk_fx
do_merge origin/main
control "docs/changelog" docs/changelog
mh=$(g -C "$L" rev-parse --path-format=absolute --git-path MERGE_HEAD)
sha=$(cat "$mh")
printf '%s\n' "$sha" >>"$mh"
sw_deny "[GREEN] two-line MERGE_HEAD opens nothing" builder "$(CL)"

NO_ORIGIN_REF=1 mk_fx
do_merge main
control "docs/changelog" docs/changelog
sw_deny "[GREEN] missing origin/<base> ref opens nothing" builder "$(CL)"
ptg_flag "[GREEN] missing origin/<base> ref: parent-tree-guard still flags" builder docs/changelog

echo "== incoming deletions and renames =="
INCOMING_DEL=1 mk_fx
do_merge origin/main
control "docs/changelog" docs/changelog
ptg_clean "[RED] parent-tree-guard clean with incoming deletes of untouched files" builder
ptg_absent "[RED] parent-tree-guard does not name incoming deleted docs file" builder docs/gone.md
ptg_absent "[RED] parent-tree-guard does not name incoming deleted plans file" builder project-plans/gone-plan.md
ptg_absent "[GREEN] parent-tree-guard does not name incoming renamed plans file (old path)" builder project-plans/proposals/x.md
ptg_absent "[RED] parent-tree-guard does not name incoming renamed plans file (new path)" builder project-plans/completed/x.md
ptg_clean "[RED] parent-tree-guard clean with incoming rename of a plans file" builder

INCOMING_DEL=1 mk_fx
do_merge origin/main
settle
ptg_quiet "[RED] parent-tree-guard prints nothing on stderr with an incoming deletion" builder

echo "== builder deletes or recreates during the merge =="
INCOMING_DEL=1 mk_fx
do_merge origin/main
control "docs/changelog" docs/changelog
g -C "$L" rm -q -f docs/untouched.md
ptg_flag "[GREEN] parent-tree-guard flags builder git rm of untouched docs file" builder docs/untouched.md

INCOMING_DEL=1 mk_fx
do_merge origin/main
control "docs/changelog" docs/changelog
printf 'g1\ng2\ng3-rebuilt\n' >"$L/docs/gone.md"
ptg_flag "[GREEN] parent-tree-guard flags recreated untracked docs file main deleted" builder docs/gone.md
g -C "$L" add docs/gone.md
ptg_flag "[GREEN] parent-tree-guard flags recreated staged docs file main deleted" builder docs/gone.md

echo "== Antigravity adapter, registered builder =="
AGY_N=0
agy_register() {
  AGY_N=$((AGY_N + 1))
  AGY_ID="conv-b$AGY_N"
  bash "$REGISTER" --run-dir "$P/.artifacts" --id "$AGY_ID" --type builder >/dev/null 2>&1
}
agy_write() {
  AGYOUT=$(printf '{"hookEventName":"PreToolUse","conversationId":"%s","cwd":"%s","toolCall":{"id":"c1","name":"write_file","args":{"Path":"%s","Content":"x"}}}' "$AGY_ID" "$L" "$1" | bash "$ADAPTER" "$SW" 2>/dev/null)
}
agy_scan() {
  AGYOUT=$(printf '{"hookEventName":"PostToolUse","conversationId":"%s","cwd":"%s","toolCall":{"id":"c2","name":"run_command","args":{"CommandLine":"true","Cwd":"%s"}}}' "$AGY_ID" "$L" "$L" | bash "$ADAPTER" "$PTG" 2>/dev/null)
}
agy_decision() {
  if printf '%s' "$AGYOUT" | grep -qE "\"decision\"[[:space:]]*:[[:space:]]*\"$2\""; then
    pass "$1"
  else
    fail "$1" "adapter output [$AGYOUT]"
  fi
}
agy_not_flagged() {
  if printf '%s' "$AGYOUT" | grep -q 'overwriteResult'; then
    fail "$1" "adapter output [$AGYOUT]"
  else
    pass "$1"
  fi
}

mk_fx
do_merge origin/main
control "docs/changelog" docs/changelog
agy_register
agy_write "$(CL)"
agy_decision "[RED] adapter: registered builder write of conflict file allowed" allow
agy_scan
agy_not_flagged "[RED] adapter: parent-tree-guard clean at conflict"
agy_write "$L/docs/both.md"
agy_decision "[GREEN] adapter: registered builder write of cleanly merged docs file denied" deny
settle
agy_write "$(CL)"
agy_decision "[RED] adapter: registered builder write of conflict file allowed after git add" allow
agy_scan
agy_not_flagged "[RED] adapter: parent-tree-guard clean after git add and git rm"

echo "== odd file names during the merge =="
# Odd names are asserted by exit code only, never by how the guard prints them.
settled_fx() {
  mk_fx
  do_merge origin/main
  settle
}

staged_new_odd() {
  local label="$1" rel="$2"
  settled_fx
  mkdir -p "$(dirname "$L/$rel")"
  printf 'new\n' >"$L/$rel"
  g -C "$L" add -- "$rel"
  ptg_flag "[GREEN] parent-tree-guard flags staged new docs file named with $label" builder ""
}
staged_new_odd "a non-ASCII letter" "docs/caf$(printf '\303\251').md"
staged_new_odd "a tab" "docs/a$(printf '\t')b.md"
staged_new_odd 'a double quote' 'docs/a"b.md'

settled_fx
mkdir -p "$L/project-plans/completed"
printf 'new\n' >"$L/project-plans/completed/pl$(printf '\303\241').md"
g -C "$L" add project-plans
ptg_flag "[GREEN] parent-tree-guard flags staged new non-ASCII plans file" builder ""

ODD="docs/r$(printf '\303\251')sum$(printf '\303\251').md"
for variant in unstaged staged; do
  mk_fx
  printf 'r1\n' >"$L/$ODD"
  g -C "$L" add -- "$ODD"
  g -C "$L" commit -q -m odd-name
  do_merge origin/main
  settle
  printf 'edited\n' >>"$L/$ODD"
  [ "$variant" = staged ] && g -C "$L" add -- "$ODD"
  ptg_flag "[GREEN] parent-tree-guard flags $variant change to tracked non-ASCII docs file" builder ""
done

mk_fx
printf 'n1\n' >"$M/docs/na$(printf '\303\257')ve.md"
g -C "$M" add docs
g -C "$M" commit -q -m incoming-odd
g -C "$M" update-ref refs/remotes/origin/main main
do_merge origin/main
settle
ptg_clean "[RED] untouched incoming non-ASCII docs file not flagged" builder

mk_fx
UNI="docs/$(printf '\303\274')n$(printf '\303\257').md"
printf 'u lane\n' >"$L/$UNI"
g -C "$L" add -- "$UNI"
g -C "$L" commit -q -m lane-odd
printf 'u main\n' >"$M/$UNI"
g -C "$M" add docs
g -C "$M" commit -q -m main-odd
g -C "$M" update-ref refs/remotes/origin/main main
do_merge origin/main
if g -C "$L" -c core.quotepath=off ls-files -u | grep -qF -- "$UNI"; then
  pass "control: non-ASCII docs file is in conflict"
else
  fail "control: non-ASCII docs file is in conflict" "ls-files -u: $(g -C "$L" ls-files -u | head -c 300)"
fi
settle
sw_allow "[RED] builder edits conflicted non-ASCII docs file" builder "$L/$UNI"
printf 'u resolved\n' >"$L/$UNI"
g -C "$L" add -- "$UNI"
ptg_clean "[RED] parent-tree-guard clean for resolved non-ASCII docs conflict" builder

settled_fx
ln -s untouched.md "$L/docs/link.md"
g -C "$L" add docs/link.md
ptg_flag "[GREEN] parent-tree-guard flags staged docs link to an untouched docs file" builder ""
sw_deny "[GREEN] builder edit through docs link to an untouched docs file denied" builder "$L/docs/link.md"

settled_fx
ln -s changelog "$L/docs/link.md"
g -C "$L" add docs/link.md
ptg_flag "[GREEN] parent-tree-guard flags staged docs link to the settled conflict file" builder ""

settled_fx
g -C "$L" rm -q -f docs/untouched.md
mkdir -p "$L/docs/untouched.md"
printf 'inner\n' >"$L/docs/untouched.md/inner.md"
g -C "$L" add docs
ptg_flag "[GREEN] parent-tree-guard flags docs file replaced by a folder with a new file" builder ""

finish
