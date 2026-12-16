#!/usr/bin/env bash
# Role-escalation e2e: real workflow-setup.sh parent + lane worktrees, real
# scope-writes.sh / parent-tree-guard.sh. Roles come only from the harness
# `agent_type` in the payload; stale or forged dae-role files grant nothing.
# Usage: bash tests/l6-role-escalation-e2e.test.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW_SETUP="$REPO_ROOT/agent-agnostic/hooks/workflow-setup.sh"
SCOPE_WRITES="$REPO_ROOT/agent-agnostic/hooks/scope-writes.sh"
PARENT_TREE_GUARD="$REPO_ROOT/agent-agnostic/hooks/parent-tree-guard.sh"
RESOLVE_SCRATCH="$REPO_ROOT/agent-agnostic/hooks/resolve-scratch.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -d "$d" ] && rm -rf "$d"
  done
}
trap cleanup EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

init_repo() {
  local repo="$1"
  git init -q -b main "$repo" || return 1
  git -C "$repo" config user.email "tester@example.com" || return 1
  git -C "$repo" config user.name "Tester" || return 1
  printf '# fixture repo\n' >"$repo/README.md" || return 1
  printf '.artifacts/\n' >"$repo/.gitignore" || return 1
  mkdir -p "$repo/src" || return 1
  printf 'echo baseline\n' >"$repo/src/app.js" || return 1
  git -C "$repo" add README.md .gitignore src/app.js || return 1
  git -C "$repo" commit -q -m "initial commit" || return 1
}

get_field() { printf '%s\n' "$1" | grep -m1 -- "^${2}" | sed "s/^${2}//"; }

run_setup() {
  local repo="$1" home="$2"; shift 2
  local out_f err_f
  out_f=$(mktemp); err_f=$(mktemp)
  ( cd "$repo" && HOME="$home" "$WORKFLOW_SETUP" "$@" ) </dev/null >"$out_f" 2>"$err_f"
  SETUP_CODE=$?
  SETUP_OUT=$(cat "$out_f"); SETUP_ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# write_payload <path> [agent_type] [agent_id]
write_payload() {
  local at="${2:-}" id="${3:-}" extra=""
  [ -n "$at" ] && extra=", \"agent_type\": \"$at\""
  [ -n "$id" ] && extra="$extra, \"agent_id\": \"$id\""
  printf '{"tool_name": "Write", "tool_input": {"file_path": "%s"}%s}' "$1" "$extra"
}

run_scope_writes() {
  local out_f err_f
  out_f=$(mktemp); err_f=$(mktemp)
  printf '%s' "$1" | HOME="$HOME_DIR" "$SCOPE_WRITES" >"$out_f" 2>"$err_f"
  SW_CODE=$?
  SW_OUT=$(cat "$out_f"); SW_ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# run_guard <cwd> [agent_type]
run_guard() {
  local cwd_dir="$1" at="${2:-}" extra=""
  local out_f err_f stdin_json
  [ -n "$at" ] && extra=", \"agent_type\": \"$at\""
  out_f=$(mktemp); err_f=$(mktemp)
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash"%s}' "$cwd_dir" "$extra")
  ( cd "$cwd_dir" && printf '%s' "$stdin_json" | HOME="$HOME_DIR" "$PARENT_TREE_GUARD" ) >"$out_f" 2>"$err_f"
  PTG_CODE=$?
  PTG_OUT=$(cat "$out_f"); PTG_ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# expect <label> <want-code> <path> [agent_type] [agent_id]
expect() {
  local label="$1" want="$2"; shift 2
  run_scope_writes "$(write_payload "$@")"
  if [ "$SW_CODE" -ne "$want" ]; then
    fail "$label" "want=$want code=$SW_CODE err=[$SW_ERR]"
  else
    pass "$label"
  fi
}

for s in "$WORKFLOW_SETUP" "$SCOPE_WRITES" "$PARENT_TREE_GUARD"; do
  if ! bash -n "$s"; then
    fail "00: bash -n $s" "syntax error"
    echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
    exit 1
  fi
done
pass "00: bash -n sanity on workflow-setup.sh, scope-writes.sh, parent-tree-guard.sh"

REPO=$(new_scratch)
HOME_DIR=$(new_scratch)
if ! init_repo "$REPO"; then
  fail "setup: init_repo" "could not build the base fixture repo"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

run_setup "$REPO" "$HOME_DIR" --name l6e2e --type bug --base main
if [ "$SETUP_CODE" -ne 0 ]; then
  fail "setup: parent create" "code=$SETUP_CODE out=[$SETUP_OUT] err=[$SETUP_ERR]"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
PARENT=$(get_field "$SETUP_OUT" "WORKTREE: ")
if [ -z "$PARENT" ] || [ ! -d "$PARENT/.artifacts" ]; then
  fail "setup: parent worktree has a run dir" "out=[$SETUP_OUT]"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

run_setup "$REPO" "$HOME_DIR" --name l6e2e-l1 --type bug --parent bug/l6e2e
if [ "$SETUP_CODE" -ne 0 ]; then
  fail "setup: lane child create" "code=$SETUP_CODE out=[$SETUP_OUT] err=[$SETUP_ERR]"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
LANE=$(get_field "$SETUP_OUT" "WORKTREE: ")
[ -n "$LANE" ] || { fail "setup: lane child worktree created" "out=[$SETUP_OUT]"; exit 1; }

if [ -e "$PARENT/.artifacts/dae-role" ]; then
  fail "setup: a new parent has no dae-role file" "found one"
else
  pass "setup: a new parent has progress-log.md and no dae-role file"
fi

PARENT_GD=$(git -C "$PARENT" rev-parse --path-format=absolute --git-dir 2>/dev/null)
PARENT_GCD=$(git -C "$PARENT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
if [ "$PARENT_GD" = "$PARENT_GCD" ]; then
  fail "setup: parent is a LINKED worktree" "gd=[$PARENT_GD]"
else
  pass "setup: parent is a real linked worktree"
fi

expect "01: no agent_type (orchestrator) -> product write in parent denied" 2 "$PARENT/src/app.js"
expect "02: builder (real lane child) -> product write in lane allowed" 0 "$LANE/src/lane-written.js" builder

case03() {
  local label="03: planner payload -> plans write allowed, product write denied"
  mkdir -p "$PARENT/project-plans"
  expect "$label -> product denied" 2 "$PARENT/src/app.js" planner
  expect "$label -> plans allowed" 0 "$PARENT/project-plans/some-plan.md" planner
}
case03

# The escalation: a bare redirect forging a role file. It must grant nothing.
case04() {
  local label="04: forged dae-role=builder in the parent grants nothing"
  printf 'builder' >"$PARENT/.artifacts/dae-role"
  expect "$label -> product denied (no agent_type)" 2 "$PARENT/src/app.js"
  expect "$label -> plans denied (no agent_type)" 2 "$PARENT/project-plans/plan.md"
  expect "$label -> planner payload still cannot write product" 2 "$PARENT/src/app.js" planner
  expect "$label -> planner payload still cannot write docs" 2 "$PARENT/docs/readme.md" planner
  rm -f "$PARENT/.artifacts/dae-role"
}
case04

expect "05: lane child unaffected -> builder product write still allowed" 0 "$LANE/src/lane-written-2.js" builder

case06() {
  local label="06: forged garbage / scratch tokens -> plans and docs denied"
  local tok
  for tok in xyz-garbage scratch orchestrator; do
    printf '%s' "$tok" >"$PARENT/.artifacts/dae-role"
    expect "$label [$tok] plans" 2 "$PARENT/project-plans/plan.md"
    expect "$label [$tok] docs" 2 "$PARENT/docs/readme.md"
    expect "$label [$tok] product" 2 "$PARENT/src/app.js"
  done
  rm -f "$PARENT/.artifacts/dae-role"
}
case06

case08() {
  local label="08: genuine planner agent_type -> plans allowed, docs+product denied (positive control)"
  expect "$label product" 2 "$PARENT/src/app.js" planner
  expect "$label docs" 2 "$PARENT/docs/readme.md" planner
  expect "$label plans" 0 "$PARENT/project-plans/plan.md" planner
}
case08

case09() {
  local label="09: fully unmarked tree -> permissive for every write (fail-open re-check)"
  local unmarked t
  unmarked=$(new_scratch)
  mkdir -p "$unmarked/src" "$unmarked/project-plans" "$unmarked/docs"
  for t in src/app.js project-plans/plan.md docs/readme.md; do
    expect "$label $t" 0 "$unmarked/$t"
  done
}
case09

case10() {
  local label="10: real chat-run scratch marker (resolve-scratch.sh) -> its own report write allowed"
  local repo out scratchdir
  repo=$(new_scratch)
  git init -q -b main "$repo" || { fail "$label (prereq)" "git init"; return; }
  git -C "$repo" config user.email t@t.com
  git -C "$repo" config user.name T
  git -C "$repo" commit -q --allow-empty -m init || { fail "$label (prereq)" "commit"; return; }
  out=$(cd "$repo" && HOME="$HOME_DIR" "$RESOLVE_SCRATCH" --slug case10-scratch)
  [ $? -eq 0 ] || { fail "$label (prereq: resolve-scratch.sh)" "out=[$out]"; return; }
  scratchdir=$(get_field "$out" "SCRATCHDIR: ")
  if [ -z "$scratchdir" ] || [ ! -d "$scratchdir" ]; then
    fail "$label (prereq: scratchdir)" "out=[$out]"
    return
  fi
  if [ -e "$repo/.artifacts/dae-role" ]; then
    fail "$label (prereq: no dae-role written)" "present"
    return
  fi
  expect "$label" 0 "$scratchdir/report.md"
  expect "10b: chat marker, product write at the repo root denied" 2 "$repo/src/app.js"
  expect "10c: chat marker, agent_type=builder gets no builder roots" 2 "$repo/src/app.js" builder
}
case10

case11() {
  local repo
  repo=$(new_scratch)
  git init -q -b main "$repo" || { fail "11 (prereq)" "git init"; return; }
  git -C "$repo" config user.email t@t.com
  git -C "$repo" config user.name T
  mkdir -p "$repo/src" "$repo/.artifacts"
  printf 'x\n' >"$repo/src/app.js"
  git -C "$repo" add src/app.js
  git -C "$repo" commit -q -m init || { fail "11 (prereq)" "commit"; return; }
  echo x >"$repo/.artifacts/progress-log.md"
  printf 'builder\n' >"$repo/.artifacts/dae-role"
  expect "11: stale dae-role=builder at a main-checkout marker grants no builder roots" 2 "$repo/src/app.js"
}
case11

case12() {
  local label="12: forged 'scratch' in a linked-worktree parent -> product change still denied by the guard"
  printf 'scratch' >"$PARENT/.artifacts/dae-role"
  expect "$label (scope-writes)" 2 "$PARENT/src/app.js"
  printf 'echo tampered\n' >"$PARENT/src/app.js"
  run_guard "$PARENT"
  if [ "$PTG_CODE" -ne 2 ]; then
    fail "$label (parent-tree-guard)" "code=$PTG_CODE err=[$PTG_ERR]"
  else
    pass "$label (parent-tree-guard)"
  fi
  git -C "$PARENT" checkout -q -- src/app.js
  rm -f "$PARENT/.artifacts/dae-role"
}
case12

case13() {
  local label="13: coder / contract-tester payloads"
  expect "$label coder in parent product denied" 2 "$PARENT/src/app.js" coder
  expect "$label contract-tester in parent product denied" 2 "$PARENT/src/app.js" contract-tester
  expect "$label coder in lane product allowed" 0 "$LANE/src/c.js" coder
  expect "$label contract-tester in lane product allowed" 0 "$LANE/src/t.js" contract-tester
  expect "$label coder in lane plans denied" 2 "$LANE/project-plans/p.md" coder
}
case13

case14() {
  local label="14: builder agent_type in the parent: guard flags a product change"
  printf 'echo forged\n' >"$PARENT/src/app.js"
  run_guard "$PARENT" builder
  if [ "$PTG_CODE" -ne 2 ]; then
    fail "$label" "code=$PTG_CODE err=[$PTG_ERR]"
  else
    pass "$label"
  fi
  git -C "$PARENT" checkout -q -- src/app.js
}
case14

case15() {
  local label="15: deleting the run marker leaves the guards enforcing"
  mv "$PARENT/.artifacts/progress-log.md" "$PARENT/.artifacts/progress-log.md.bak"
  expect "$label (orchestrator product)" 2 "$PARENT/src/app.js"
  expect "$label (planner product)" 2 "$PARENT/src/app.js" planner
  expect "$label (lane builder product)" 0 "$LANE/src/lane-written-3.js" builder
  mv "$PARENT/.artifacts/progress-log.md.bak" "$PARENT/.artifacts/progress-log.md"
}
case15

case16() {
  local label="16: non-builder agent_type inside a real lane child gets the builder scope"
  local at
  for at in documenter planner committee; do
    expect "$label [$at] docs denied" 2 "$LANE/docs/a.md" "$at"
    expect "$label [$at] plans denied" 2 "$LANE/project-plans/p.md" "$at"
    expect "$label [$at] product allowed" 0 "$LANE/src/lane-$at.js" "$at"
  done
}
case16

ADAPTER="$REPO_ROOT/agent-specific/antigravity/hooks/agy-hook-adapter.sh"

case17() {
  local m at out err code
  for m in 0 1; do
    if [ "$m" = 1 ]; then
      mkdir -p "$REPO/.artifacts"
      printf 'chat marker\n' >"$REPO/.artifacts/progress-log.md"
    fi
    for at in "" builder coder contract-tester; do
      expect "17 [marker=$m ${at:-none}]: real lane product write allowed" 0 "$LANE/src/m-lane-$m.js" "$at"
      expect "17 [marker=$m ${at:-none}]: real lane plans-shaped write denied" 2 "$LANE/project-plans/p.md" "${at:-builder}"
    done
    expect "17 [marker=$m]: orchestrator parent product write denied" 2 "$PARENT/src/app.js"
    expect "17 [marker=$m]: planner parent plans write allowed" 0 "$PARENT/project-plans/plan.md" planner
    expect "17 [marker=$m]: planner parent product write denied" 2 "$PARENT/src/app.js" planner

    out=$(mktemp); err=$(mktemp)
    printf '{"toolCall":{"name":"write_to_file","id":"c1","arguments":{"TargetFile":"%s","Cwd":"%s"}},"cwd":"%s","conversationId":"cv1"}' \
      "$LANE/src/agy-$m.js" "$LANE" "$LANE" | HOME="$HOME_DIR" bash "$ADAPTER" "$SCOPE_WRITES" >"$out" 2>"$err"
    code=$?
    if [ "$code" -eq 0 ]; then
      pass "17 [marker=$m]: Antigravity lane write via adapter allowed"
    else
      fail "17 [marker=$m]: Antigravity lane write via adapter allowed" "code=$code err=[$(cat "$err")]"
    fi
    rm -f "$out" "$err"

    printf 'echo dirty\n' >"$PARENT/src/app.js"
    run_guard "$LANE"
    if [ "$PTG_CODE" -eq 0 ]; then
      pass "17 [marker=$m]: guard run from the lane ignores the dirty parent"
    else
      fail "17 [marker=$m]: guard run from the lane ignores the dirty parent" "code=$PTG_CODE err=[$PTG_ERR]"
    fi
    run_guard "$PARENT"
    if [ "$PTG_CODE" -eq 2 ]; then
      pass "17 [marker=$m]: guard run from the parent flags the dirty product file"
    else
      fail "17 [marker=$m]: guard run from the parent flags the dirty product file" "code=$PTG_CODE err=[$PTG_ERR]"
    fi
    git -C "$PARENT" checkout -q -- src/app.js
  done
  rm -f "$REPO/.artifacts/progress-log.md"
}
case17

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
