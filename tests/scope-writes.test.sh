#!/usr/bin/env bash
# scope-writes.test.sh
#
# SYNOPSIS
#   bash tests/scope-writes.test.sh
#
# DESCRIPTION
#   Blind contract test for agent-agnostic/hooks/scope-writes.sh. Roles come
#   only from the harness `agent_type` payload field; no role file is read.
#   Fixtures are real git repos: a main checkout with `.workflows/<name>`
#   linked worktrees (parent on feature/<name>, lane child on
#   feature/<name>-l1). Never reads the hook's source.
#
# EXIT CODES
#   0  every case passed
#   1  at least one case failed (or the bash -n precondition failed)

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/scope-writes.sh"
RESOLVE_SCRIPT="$REPO_ROOT/agent-agnostic/hooks/resolve-config.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_ROOT=$(mktemp -d)
trap 'rm -rf "$SCRATCH_ROOT"' EXIT

export HOME="$SCRATCH_ROOT/home"
mkdir -p "$HOME"
unset CLAUDE_WORKFLOWS_DIR CLAUDE_DOCS_DIR CLAUDE_PROJECT_PLANS_DIR CLAUDE_BASE_BRANCH

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

new_scratch() {
  mktemp -d -p "$SCRATCH_ROOT"
}

OUT=""
ERR=""
CODE=0
run_hook() {
  local out_f err_f
  out_f=$(mktemp -p "$SCRATCH_ROOT")
  err_f=$(mktemp -p "$SCRATCH_ROOT")
  printf '%s' "$1" | "$SCRIPT" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

run_hook_empty() {
  local out_f err_f
  out_f=$(mktemp -p "$SCRATCH_ROOT")
  err_f=$(mktemp -p "$SCRATCH_ROOT")
  "$SCRIPT" </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

mk_payload() {
  local tool="$1" target="$2" agent_type="${3:-}" agent_id="${4:-}" cwd="${5:-}" p
  p=$(printf '{"tool_name":"%s","file_path":"%s"' "$tool" "$target")
  [ -n "$agent_type" ] && p="$p$(printf ',"agent_type":"%s"' "$agent_type")"
  [ -n "$agent_id" ] && p="$p$(printf ',"agent_id":"%s"' "$agent_id")"
  [ -n "$cwd" ] && p="$p$(printf ',"cwd":"%s"' "$cwd")"
  printf '%s}' "$p"
}

expect_allow() {
  if [ "$CODE" -ne 0 ]; then
    fail "$1 -> exit 0" "code=$CODE out=[$OUT] err=[$ERR]"
    return 1
  fi
  pass "$1 -> exit 0"
}

expect_deny() {
  local label="$1" target="$2" needle="${3:-}"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
    return 1
  fi
  if ! printf '%s\n' "$ERR" | grep -qF -- "$target"; then
    fail "$label -> stderr names the offending path" "target=[$target] err=[$ERR]"
    return 1
  fi
  if [ -n "$needle" ] && ! printf '%s\n' "$ERR" | grep -qF -- "$needle"; then
    fail "$label -> stderr contains [$needle]" "err=[$ERR]"
    return 1
  fi
  pass "$label -> exit 2, stderr names target${needle:+ and [$needle]}"
}

# chk <label> <a|d> <target> [agent_type] [agent_id] [cwd] [tool]
chk() {
  local label="$1" want="$2" target="$3" at="${4:-}" aid="${5:-}" cwd="${6:-}" tool="${7:-Write}"
  run_hook "$(mk_payload "$tool" "$target" "$at" "$aid" "$cwd")"
  if [ "$want" = a ]; then
    expect_allow "$label"
  else
    expect_deny "$label" "$target"
  fi
}

resolve_var() {
  local var="$1" default="$2" root="$3"
  shift 3
  "$RESOLVE_SCRIPT" "$var" --default "$default" --root "$root" "$@" 2>/dev/null
}

join_under() {
  local base="$1" rel="$2"
  rel="${rel#/}"
  rel="${rel%/}"
  base="${base%/}"
  if [ -z "$rel" ]; then
    printf '%s' "$base"
  else
    printf '%s/%s' "$base" "$rel"
  fi
}

plans_dir() {
  join_under "$1" "$(resolve_var CLAUDE_PROJECT_PLANS_DIR /project-plans/ "$1")"
}

docs_dir() {
  join_under "$1" "$(resolve_var CLAUDE_DOCS_DIR /docs "$1" --expect path)"
}

new_main_repo() {
  local d
  d=$(new_scratch)
  git -C "$d" init -q -b main
  git -C "$d" config user.email "scope-writes-test@example.com"
  git -C "$d" config user.name "scope-writes-test"
  git -C "$d" commit -q --allow-empty -m init
  printf '%s' "$d"
}

# new_run [name] [with_progress_log] -> "<parent> <lane-child>"
new_run() {
  local name="${1:-x}" with_log="${2:-1}" main parent child
  main=$(new_main_repo)
  mkdir -p "$main/.workflows"
  parent="$main/.workflows/$name"
  child="$main/.workflows/$name-l1"
  git -C "$main" worktree add -q -b "feature/$name" "$parent" >/dev/null 2>&1
  git -C "$main" worktree add -q -b "feature/$name-l1" "$child" >/dev/null 2>&1
  mkdir -p "$parent/.artifacts"
  [ "$with_log" = 1 ] && echo x >"$parent/.artifacts/progress-log.md"
  printf '%s %s' "$parent" "$child"
}

# new_chat_root -> main checkout carrying the ship: chat marker
new_chat_root() {
  local d
  d=$(new_main_repo)
  mkdir -p "$d/.artifacts"
  echo x >"$d/.artifacts/progress-log.md"
  printf '%s' "$d"
}

# new_outside_worktree -> linked worktree NOT under the main checkout's workflows dir
new_outside_worktree() {
  local main base target
  main=$(new_main_repo)
  base=$(new_scratch)
  target="$base/linked-wt"
  git -C "$main" worktree add -q -b feature/outside "$target" >/dev/null 2>&1
  mkdir -p "$target/.artifacts"
  echo x >"$target/.artifacts/progress-log.md"
  printf '%s' "$target"
}

# new_odd_branch_worktree <branch> -> worktree inside .workflows on a non-matching branch
new_odd_branch_worktree() {
  local branch="$1" main target
  main=$(new_main_repo)
  mkdir -p "$main/.workflows"
  target="$main/.workflows/odd"
  git -C "$main" worktree add -q -b "$branch" "$target" >/dev/null 2>&1
  mkdir -p "$target/.artifacts"
  echo x >"$target/.artifacts/progress-log.md"
  printf '%s' "$target"
}

new_unmarked_tree() {
  local d
  d=$(new_scratch)
  mkdir -p "$d/sub/dir"
  printf '%s' "$d"
}

fixture() {
  local pair
  pair=$(new_run "${1:-x}" "${2:-1}")
  PARENT="${pair% *}"
  CHILD="${pair#* }"
}

A1=a1111111111111111
A2=a2222222222222222
A9=a9999999999999999

bind_lane() {
  mkdir -p "$1/.artifacts/lanes"
  printf '%s\n' "$3" >"$1/.artifacts/lanes/$2.agent"
}

SYN_ERR_FILE=$(mktemp -p "$SCRATCH_ROOT")
if bash -n "$SCRIPT" 2>"$SYN_ERR_FILE"; then
  pass "00: bash -n scope-writes.sh exits 0"
else
  fail "00: bash -n scope-writes.sh exits 0" "syntax error: $(cat "$SYN_ERR_FILE")"
  echo "sanity failed: nothing else can be trusted, stopping."
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

fixture base
P="$PARENT"
C="$CHILD"
PLANS=$(plans_dir "$P")
DOCS=$(docs_dir "$P")
CPLANS=$(plans_dir "$C")
CDOCS=$(docs_dir "$C")

# 01-04: orchestrator (no agent_type) in a linked parent
chk "01: no agent_type, product path in parent -> deny" d "$P/agent-agnostic/hooks/foo.sh"
chk "02: no agent_type, <parent>/.artifacts/progress-log.md -> deny" d "$P/.artifacts/progress-log.md"
chk "02 control: *-review.md under plans root -> allow" a "$PLANS/case02-plan-09-02-26/plan-review.md"
chk "03: no agent_type, plan.md under plans root -> deny" d "$PLANS/case03-plan-08-29-26/plan.md"
chk "04: no agent_type, docs root -> deny" d "$DOCS/topic.md"

# 05-06
chk "05: unmarked tree (no run) -> allow" a "$(new_unmarked_tree)/sub/dir/agent-agnostic/hooks/foo.sh"
chk "06: plain tree -> allow" a "$(new_unmarked_tree)/README.md"

# 07: non-write tools
run_hook "$(printf '{"tool_name": "Read", "file_path": "%s"}' "$P/agent-agnostic/hooks/foo.sh")"
expect_allow "07a: Read tool out-of-scope path"
run_hook "$(printf '{"tool_name": "Bash", "command": "cat %s"}' "$P/x")"
expect_allow "07b: Bash tool"
run_hook "$(printf '{"tool_name": "Grep", "pattern": "foo", "path": "%s"}' "$P/x")"
expect_allow "07c: Grep tool"

# 08: Antigravity alias
t="$P/agent-agnostic/hooks/aliased.sh"
run_hook "$(printf '{"tool_name": "write_to_file", "TargetFile": "%s"}' "$t")"
expect_deny "08: write_to_file/TargetFile out-of-scope" "$t"

# 09-10
run_hook $'\x01\x02 not json at all {{{ [[[ ))) $$$ ---- \xff\xfe'
expect_allow "09: malformed stdin"
run_hook_empty
expect_allow "10: empty stdin"

# 11-12
chk "11: Edit tool out-of-scope" d "$P/agent-agnostic/hooks/edited.sh" "" "" "" Edit
t="$P/agent-agnostic/hooks/notebook.ipynb"
run_hook "$(printf '{"tool_name": "NotebookEdit", "notebook_path": "%s"}' "$t")"
expect_deny "12: NotebookEdit out-of-scope" "$t"

# 13: builder by agent_type in the parent (not under a lane root) -> backstop deny
chk "13a: agent_type=builder, product path in parent -> deny" d "$P/src/app.js" builder "$A1"
chk "13b: agent_type=builder, plans path in parent -> deny" d "$PLANS/case13-plan-09-02-26/plan.md" builder "$A1"
chk "13c: agent_type=builder, docs path in parent -> deny" d "$DOCS/topic.md" builder "$A1"
chk "13d: agent_type=coder, product path in parent -> deny" d "$P/src/app.js" coder "$A1"
chk "13e: agent_type=contract-tester, product path in parent -> deny" d "$P/src/app.js" contract-tester "$A1"
chk "13f: agent_type=builder, edit tool, product path in parent -> deny" d "$P/src/app.js" builder "$A1" "" Edit

# 14: planner
chk "14: planner, plans root -> allow" a "$PLANS/case14-plan-09-02-26/plan.md" planner
chk "14: planner, product path -> deny" d "$P/agent-agnostic/hooks/planner-denied.sh" planner
chk "14: planner, docs root -> deny" d "$DOCS/topic.md" planner

# 15: orchestrator
chk "15: orchestrator, *-review.md -> allow" a "$PLANS/case15-plan-09-02-26/plan-review.md"
chk "15: orchestrator, sync-report.md -> allow" a "$PLANS/case15-plan-09-02-26/sync-report.md"
chk "15: orchestrator, plan.md -> deny" d "$PLANS/case15-plan-09-02-26/plan.md"

# 16: lane child resolves to builder structurally (with and without agent_type)
for at in "" builder coder contract-tester; do
  chk "16 [${at:-none}]: lane child product path -> allow" a "$C/agent-agnostic/hooks/lane-allowed.sh" "$at"
  chk "16 [${at:-none}]: lane child plans-dir-shaped path -> deny" d "$CPLANS/case16-plan-09-02-26/plan.md" "$at"
  chk "16 [${at:-none}]: lane child docs-dir-shaped path -> deny" d "$CDOCS/topic.md" "$at"
done

# 17: unrecognized agent_type behaves like orchestrator
chk "17: unknown agent_type, plan.md -> deny" d "$PLANS/case17-plan-09-02-26/plan.md" not-a-real-role
chk "17: unknown agent_type, *-review.md -> allow" a "$PLANS/case17-plan-09-02-26/plan-review.md" not-a-real-role
chk "17: unknown agent_type, product -> deny" d "$P/agent-agnostic/hooks/garbage-role-denied.sh" not-a-real-role
chk "17: unknown agent_type, docs -> deny" d "$DOCS/topic.md" not-a-real-role

# 18-21: stale dae-role files carry no authority (negative cases only)
for stale in builder scratch xyz-garbage orchestrator; do
  printf '%s' "$stale" >"$P/.artifacts/dae-role"
  chk "18 [dae-role=$stale, no agent_type]: product -> deny" d "$P/src/app.js"
  chk "18 [dae-role=$stale, no agent_type]: plans plan.md -> deny" d "$PLANS/case18-plan-09-02-26/plan.md"
  chk "18 [dae-role=$stale, no agent_type]: docs -> deny" d "$DOCS/case18-topic.md"
done
printf 'builder' >"$P/.artifacts/dae-role"
chk "21: planner payload + dae-role=builder file, product -> deny" d "$P/src/app.js" planner
chk "21: planner payload + dae-role=builder file, plans root -> allow" a "$PLANS/case21-plan-09-02-26/plan.md" planner
chk "21: planner payload + dae-role=builder file, docs -> deny" d "$DOCS/case21-topic.md" planner
chk "21: orchestrator + dae-role=builder file, product -> deny" d "$P/src/app.js" orchestrator
rm -f "$P/.artifacts/dae-role"

# 22: unmarked, fail-open
chk "22: unmarked fixture arbitrary write -> allow" a "$(new_unmarked_tree)/sub/dir/anything/goes/here.md"

# 23: ship: chat marker at the main checkout root -> scratch
CH=$(new_chat_root)
chk "23a: chat root, .artifacts/reports/<slug>/report.md -> allow" a "$CH/.artifacts/reports/some-slug/report.md"
chk "23b: chat root, top-level file -> deny" d "$CH/top-level-scratch-file.txt"
chk "23c: chat root, .artifacts/some-other-file.txt -> allow" a "$CH/.artifacts/some-other-file.txt"
printf 'builder\n' >"$CH/.artifacts/dae-role"
chk "23d: chat root + stale dae-role=builder, no agent_type, product -> deny" d "$CH/src/app.js"
chk "23d: chat root + stale dae-role=builder, no agent_type, .artifacts -> allow" a "$CH/.artifacts/reports/s/report.md"
rm -f "$CH/.artifacts/dae-role"
chk "23e: chat root, agent_type=builder, product -> deny (no longer special)" d "$CH/src/app.js" builder "$A1"
chk "23e: chat root, agent_type=builder, .artifacts -> allow (scratch)" a "$CH/.artifacts/reports/s/report.md" builder "$A1"

# 24: scratch allowance does not leak to a linked-parent orchestrator
chk "24: orchestrator in linked parent, .artifacts/reports/<slug>/report.md -> deny" d "$P/.artifacts/reports/some-slug/report.md"

# 26-31, 65-67: documenter
chk "26: documenter, docs root -> allow" a "$DOCS/case26-topic.md" documenter
chk "27: documenter, product path -> deny" d "$P/src/app.js" documenter
chk "28: documenter, plans/<plan>/plan.md -> allow" a "$PLANS/some-plan-09-02-26/plan.md" documenter
chk "29: documenter, plans/<plan>/notes.md -> deny" d "$PLANS/some-plan-09-02-26/notes.md" documenter
chk "30: same docs target without agent_type -> deny" d "$DOCS/case30-topic.md"
chk "31: coder at lane child, docs root -> deny" d "$CDOCS/case31-topic.md" coder
chk "65: documenter, plans/<plan>/spec.md -> allow" a "$PLANS/some-plan-09-02-26/spec.md" documenter
chk "66: documenter, plans/<plan>/notes.md still denied" d "$PLANS/some-plan-09-02-26/notes.md" documenter
chk "67: no agent_type, plans/<plan>/spec.md -> deny" d "$PLANS/some-plan-09-02-26/spec.md"

# 32-37: lane-bound builder identity
case32() {
  local label="32: builder bound to l1, parent's contracts/l1.md -> allow"
  fixture c32
  bind_lane "$PARENT" l1 "$A1"
  run_hook "$(mk_payload Write "$PARENT/.artifacts/contracts/l1.md" builder "$A1" "$PARENT")"
  expect_allow "$label"
  run_hook "$(mk_payload Write "$PARENT/.artifacts/contracts/l1.md" builder "$A1" "$(new_scratch)")"
  expect_allow "32b: same, cwd unrelated (hook ignores cwd)"
  run_hook "$(mk_payload Write "$PARENT/.artifacts/contracts/l1.md" builder "$A1" "$CHILD")"
  expect_allow "32c: same, cwd the lane child"
}
case32

case33() {
  fixture c33
  bind_lane "$PARENT" l1 "$A1"
  run_hook "$(mk_payload Write "$PARENT/.artifacts/reports/l1-exit.md" builder "$A1" "$PARENT")"
  expect_allow "33: builder bound to l1, parent's reports/l1-exit.md -> allow"
}
case33

case34() {
  local label="34: l1 identity on contracts/l2.md (l2 bound elsewhere) -> deny; l2 identity -> allow"
  fixture c34
  bind_lane "$PARENT" l1 "$A1"
  bind_lane "$PARENT" l2 "$A2"
  local target="$PARENT/.artifacts/contracts/l2.md"
  run_hook "$(mk_payload Write "$target" builder "$A1" "$PARENT")"
  expect_deny "$label" "$target" "bound to a different agent" || return
  run_hook "$(mk_payload Write "$target" builder "$A2" "$PARENT")"
  expect_allow "34 (control): l2's own identity"
}
case34

chk "35: cwd=l1 child, no agent_type, parent's src/app.js -> deny" d "$P/src/app.js" "" "" "$C"
chk "36: cwd=parent, no agent_type, contracts/l1.md -> deny" d "$P/.artifacts/contracts/l1.md" "" "" "$P"
chk "37: no cwd, no agent_type, contracts/l1.md -> deny" d "$P/.artifacts/contracts/l1.md"

# 38-50: .artifacts allowances
chk "38: orchestrator, .artifacts/explore-map-foo-09-17-26.md -> allow" a "$P/.artifacts/explore-map-foo-09-17-26.md"
chk "39: planner, .artifacts/explore-map-foo-09-17-26.md -> allow" a "$P/.artifacts/explore-map-foo-09-17-26.md" planner
chk "40: orchestrator, explore-map-foo.txt -> deny" d "$P/.artifacts/explore-map-foo.txt"
chk "41: orchestrator, nested explore-map -> deny" d "$P/.artifacts/sub/explore-map-foo-09-17-26.md"
chk "42: orchestrator, not-explore-map-... -> deny" d "$P/.artifacts/not-explore-map-foo-09-17-26.md"
chk "43: orchestrator, committees/review-code/claims-c1.md -> allow" a "$P/.artifacts/committees/review-code/claims-c1.md"
chk "44: planner, committees/explore/claims-c3.md -> allow" a "$P/.artifacts/committees/explore/claims-c3.md" planner
chk "45: orchestrator, committees/review-code/accepted.md -> allow" a "$P/.artifacts/committees/review-code/accepted.md"
chk "46: orchestrator, committees/review-code/reverify.md -> allow" a "$P/.artifacts/committees/review-code/reverify.md"
chk "47: orchestrator, committees/review-code/notes.md -> deny" d "$P/.artifacts/committees/review-code/notes.md"
chk "48: orchestrator, committees/some-file.md -> deny" d "$P/.artifacts/committees/some-file.md"
chk "49: orchestrator, committees/review-code/sub/claims-c1.md -> deny" d "$P/.artifacts/committees/review-code/sub/claims-c1.md"
chk "50: orchestrator, .artifacts/random-notes.md -> deny" d "$P/.artifacts/random-notes.md"

# 51-54: contract path needs agent_type=builder, cwd alone is not enough
chk "51: cwd=l1 child, contracts/l1.md, no agent_type -> deny" d "$P/.artifacts/contracts/l1.md" "" "" "$C"
chk "52: cwd=l1 child, reports/l1-exit.md, no agent_type -> deny" d "$P/.artifacts/reports/l1-exit.md" "" "" "$C"
chk "53: cwd=l1 child, contracts/l1.md, agent_type=general-purpose -> deny" d "$P/.artifacts/contracts/l1.md" general-purpose "" "$C"
chk "54: cwd=l1 child, contracts/l1.md, agent_type=orchestrator -> deny" d "$P/.artifacts/contracts/l1.md" orchestrator "" "$C"

# 55: lane binding
case55() {
  local t
  fixture c55a
  t="$PARENT/.artifacts/contracts/l1.md"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "55a: no lanes/l1.agent" "$t" "has no binding" || true
  bind_lane "$PARENT" l1 "$A1"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_allow "55a (control): after binding written"

  fixture c55b
  bind_lane "$PARENT" l1 "$A1"
  t="$PARENT/.artifacts/contracts/l1.md"
  run_hook "$(mk_payload Write "$t" builder "$A9")"
  expect_deny "55b: bound a1.., payload a9.." "$t" "bound to a different agent" || true
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_allow "55b (control): bound identity"

  fixture c55c
  bind_lane "$PARENT" l1 "$A1"
  t="$PARENT/.artifacts/contracts/l1.md"
  run_hook "$(mk_payload Write "$t" coder "$A1")"
  expect_deny "55c: agent_type=coder with the bound id" "$t" || true
  run_hook "$(mk_payload Write "$t" contract-tester "$A1")"
  expect_deny "55c: agent_type=contract-tester with the bound id" "$t" || true
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_allow "55c (control): agent_type=builder, same id"

  fixture c55d
  bind_lane "$PARENT" l1 "$A1"
  t="$PARENT/.artifacts/contracts/l1.md"
  run_hook "$(mk_payload Write "$t" builder "")"
  expect_deny "55d: agent_type=builder, no agent_id" "$t" "no agent_id" || true
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_allow "55d (control): with agent_id"

  t="$(new_scratch)/.artifacts/contracts/l1.md"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_allow "55e: lane-file path under an unmarked dir (inert)"

  fixture c55g
  mkdir -p "$PARENT/.artifacts/lanes"
  printf '  %s  \n\n\n' "$A1" >"$PARENT/.artifacts/lanes/l1.agent"
  run_hook "$(mk_payload Write "$PARENT/.artifacts/reports/l1-exit.md" builder "$A1")"
  expect_allow "55g: binding file with trailing spaces/newlines still matches"

  fixture c55h
  bind_lane "$PARENT" l1 "$A1"
  local rel
  for rel in contracts/l1.md.bak reports/l1-exit.md/x contracts/lx.md; do
    t="$PARENT/.artifacts/$rel"
    run_hook "$(mk_payload Write "$t" builder "$A1")"
    expect_deny "55h: lookalike [$rel]" "$t"
  done

  fixture c55i
  bind_lane "$PARENT" l1 "$A1"
  t="$PARENT/.artifacts/lanes/l1.agent"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "55i: Write on lanes/l1.agent (builder, bound id)" "$t"
  run_hook "$(mk_payload Write "$t" orchestrator "")"
  expect_deny "55i: Write on lanes/l1.agent (orchestrator)" "$t"

  fixture c55j
  bind_lane "$PARENT" l1 "$A1"
  t="$PARENT/.artifacts/contracts/l1.md"
  run_hook "$(mk_payload Edit "$t" builder "$A1")"
  expect_allow "55j: Edit on bound lane's contract (correct identity)"
  run_hook "$(mk_payload Edit "$t" builder "$A9")"
  expect_deny "55j: Edit foreign agent_id" "$t" "bound to a different agent"
}
case55

# 56: bound builder carve-out is exact; coder/contract-tester never carved out
case56() {
  local t
  fixture c56
  bind_lane "$PARENT" l1 "$A1"
  for t in "$PARENT/.artifacts/contracts/l1.md" "$PARENT/.artifacts/reports/l1-exit.md"; do
    run_hook "$(mk_payload Write "$t" builder "$A1")"
    expect_allow "56: bound builder writes ${t##*/}"
    run_hook "$(mk_payload Write "$t" coder "$A1")"
    expect_deny "56: coder (same id) writes ${t##*/}" "$t"
    run_hook "$(mk_payload Write "$t" contract-tester "$A1")"
    expect_deny "56: contract-tester (same id) writes ${t##*/}" "$t"
    run_hook "$(mk_payload Write "$t" builder "$A2")"
    expect_deny "56: different builder agent_id writes ${t##*/}" "$t" "bound to a different agent"
  done
  chk "56: bound builder cannot write parent product file" d "$PARENT/src/app.js" builder "$A1"
}
case56

# Table: agent_type x root x path (product | plans | docs)
table_run() {
  local rootlabel="$1" root="$2" rows="$3" row at p pl d pdir ddir
  pdir=$(plans_dir "$root")
  ddir=$(docs_dir "$root")
  while IFS='|' read -r at p pl d; do
    [ -z "${p:-}" ] && continue
    [ "$at" = none ] && at=""
    chk "T[$rootlabel/${at:-none}] product" "$p" "$root/src/app.js" "$at" "$A1"
    chk "T[$rootlabel/${at:-none}] plans" "$pl" "$pdir/t-plan-12-14-26/plan.md" "$at" "$A1"
    chk "T[$rootlabel/${at:-none}] docs" "$d" "$ddir/topic.md" "$at" "$A1"
  done <<<"$rows"
}

fixture table
table_run parent "$PARENT" "planner|d|a|d
builder|d|d|d
coder|d|d|d
contract-tester|d|d|d
documenter|d|a|a
none|d|d|d
zzz-unknown|d|d|d"

table_run lane "$CHILD" "builder|a|d|d
coder|a|d|d
contract-tester|a|d|d
documenter|a|d|d
planner|a|d|d
committee|a|d|d
none|a|d|d
zzz-unknown|a|d|d"

CH2=$(new_chat_root)
table_run chat "$CH2" "none|d|d|d
zzz-unknown|d|d|d
builder|d|d|d"
for at in "" zzz-unknown builder; do
  chk "T[chat/${at:-none}] .artifacts scratch" a "$CH2/.artifacts/reports/s/report.md" "$at" "$A1"
done

fixture lanerole
LCPLANS=$(plans_dir "$CHILD")
LCDOCS=$(docs_dir "$CHILD")
for at in documenter planner committee; do
  chk "L[$at in lane child]: docs-shaped path -> deny" d "$LCDOCS/a.md" "$at" "$A1" "$CHILD"
  chk "L[$at in lane child]: plans-shaped path -> deny" d "$LCPLANS/p-12-14-26/plan.md" "$at" "$A1" "$CHILD"
  chk "L[$at in lane child]: product path -> allow" a "$CHILD/src/app.js" "$at" "$A1" "$CHILD"
done
bind_lane "$PARENT" l1 "$A1"
chk "L control: bound builder writes parent contracts/l1.md -> allow" a "$PARENT/.artifacts/contracts/l1.md" builder "$A1" "$CHILD"
chk "L control: bound builder writes parent reports/l1-exit.md -> allow" a "$PARENT/.artifacts/reports/l1-exit.md" builder "$A1" "$CHILD"

# Run detection: progress-log.md is not required
fixture nolog 0
if [ -e "$PARENT/.artifacts/progress-log.md" ]; then
  fail "R0: fixture has no progress-log.md" "unexpected file"
else
  pass "R0: fixture has no progress-log.md"
fi
NPLANS=$(plans_dir "$PARENT")
chk "R1: no progress-log, orchestrator, product in parent -> deny" d "$PARENT/src/app.js"
chk "R1: no progress-log, orchestrator, plan.md -> deny" d "$NPLANS/r1-plan-12-14-26/plan.md"
chk "R1: no progress-log, orchestrator, *-review.md -> allow" a "$NPLANS/r1-plan-12-14-26/plan-review.md"
chk "R1: no progress-log, builder agent_type, product in parent -> deny" d "$PARENT/src/app.js" builder "$A1"
chk "R1: no progress-log, planner, plans root -> allow" a "$NPLANS/r1-plan-12-14-26/plan.md" planner
chk "R1: no progress-log, planner, product -> deny" d "$PARENT/src/app.js" planner
chk "R1: no progress-log, lane child product -> allow" a "$CHILD/src/app.js"
chk "R1: no progress-log, lane child plans-shaped -> deny" d "$(plans_dir "$CHILD")/r1-plan-12-14-26/plan.md"

fixture delmid
rm -f "$PARENT/.artifacts/progress-log.md"
chk "R2: progress-log deleted, parent product -> deny" d "$PARENT/src/app.js"
chk "R2: progress-log deleted, lane child product -> allow" a "$CHILD/src/app.js"

# Fail-closed regression: ordinary worktrees outside a dae run are inert
OUTW=$(new_outside_worktree)
ODPLANS=$(plans_dir "$OUTW")
ODDOCS=$(docs_dir "$OUTW")
for at in "" builder coder contract-tester planner documenter zzz-unknown; do
  chk "R3 [${at:-none}]: outside worktree, product -> allow" a "$OUTW/src/app.js" "$at" "$A1"
  chk "R3 [${at:-none}]: outside worktree, plans root -> allow" a "$ODPLANS/r3-plan-12-14-26/plan.md" "$at" "$A1"
  chk "R3 [${at:-none}]: outside worktree, docs root -> allow" a "$ODDOCS/topic.md" "$at" "$A1"
  chk "R3 [${at:-none}]: outside worktree, contracts/l1.md -> allow" a "$OUTW/.artifacts/contracts/l1.md" "$at" "$A1"
done

for br in wip/odd plain-branch; do
  ODD=$(new_odd_branch_worktree "$br")
  chk "R4 [$br]: worktree under .workflows on non-matching branch, product -> allow" a "$ODD/src/app.js"
  chk "R4 [$br]: same, planner, product -> allow" a "$ODD/src/app.js" planner
  chk "R4 [$br]: same, builder, product -> allow" a "$ODD/src/app.js" builder "$A1"
done

# F1-F4: confirmation records are never writable by agents
forge_deny() {
  local label="$1" tool="$2" at="$3" t="$P/.artifacts/confirmations/push-pr-finalize.json"
  run_hook "$(mk_payload "$tool" "$t" "$at" "$A1")"
  expect_deny "$label" "$t" "AskUserQuestion"
}
forge_deny "F1 Write, no agent_type, confirmation record" Write ""
forge_deny "F1b Edit, no agent_type, confirmation record" Edit ""
forge_deny "F1c NotebookEdit, no agent_type, confirmation record" NotebookEdit ""
forge_deny "F2 Write, builder, confirmation record" Write builder
forge_deny "F2b Edit, builder, confirmation record" Edit builder
forge_deny "F3 Write, documenter, confirmation record" Write documenter
forge_deny "F3b Edit, documenter, confirmation record" Edit documenter
chk "F3c planner Write, confirmation record -> deny" d "$P/.artifacts/confirmations/push-pr-open-draft.json" planner
chk "F4 positive control: planner Write to .artifacts/explore-map-x-12-13-26.md -> allow" a "$P/.artifacts/explore-map-x-12-13-26.md" planner

# N1-N6: lane notes allowance
case_notes() {
  local n t at
  fixture n1
  bind_lane "$PARENT" l1 "$A1"
  bind_lane "$PARENT" l2 "$A2"
  n="$PARENT/.artifacts/notes"

  run_hook "$(mk_payload Write "$n/l1/review.md" builder "$A1")"
  expect_allow "N1a: bound builder Write notes/l1/review.md"
  run_hook "$(mk_payload Edit "$n/l1/sub/dir/coverage.md" builder "$A1")"
  expect_allow "N1b: bound builder Edit notes/l1/sub/dir/coverage.md"

  for at in coder contract-tester planner documenter committee ""; do
    t="$n/l1/review.md"
    run_hook "$(mk_payload Write "$t" "$at" "$A1")"
    expect_deny "N2a [${at:-no agent_type}]: same id, notes/l1/review.md" "$t"
  done

  t="$n/l1/review.md"
  run_hook "$(mk_payload Write "$t" builder "$A9")"
  expect_deny "N2c: builder with another id, notes/l1/review.md" "$t"
  run_hook "$(mk_payload Write "$t" builder "$A2")"
  expect_deny "N2c: builder bound to l2 writing notes/l1" "$t"

  t="$n/l2/x.md"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "N2d: builder bound to l1 writing notes/l2/x.md" "$t"
  run_hook "$(mk_payload Write "$t" builder "$A2")"
  expect_allow "N2d (control): builder bound to l2 writing notes/l2/x.md"

  t="$n/l1"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "N2e: target is notes/l1 itself" "$t"

  t="$n/shared/x.md"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "N2f: target notes/shared/x.md" "$t"

  t="$PARENT/.artifacts/lanes/l1.agent"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "N3a: bound builder writing lanes/l1.agent" "$t"

  t="$n/l1/../../lanes/l1.agent"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "N3b: notes/l1/../../lanes/l1.agent traversal" ".artifacts/lanes/l1.agent"
  run_hook "$(mk_payload Edit "$t" builder "$A1")"
  expect_deny "N3b: same via Edit" ".artifacts/lanes/l1.agent"

  mkdir -p "$n/l1"
  ln -s ../../lanes/l1.agent "$n/l1/link"
  t="$n/l1/link"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "N4: symlink notes/l1/link -> lanes/l1.agent judged by resolved path" ".artifacts/lanes/l1.agent"

  fixture n2
  t="$PARENT/.artifacts/notes/l1/review.md"
  run_hook "$(mk_payload Write "$t" builder "$A1")"
  expect_deny "N2b: no lanes/l1.agent file" "$t"
}
case_notes

ADAPTER="$REPO_ROOT/agent-specific/antigravity/hooks/agy-hook-adapter.sh"

add_main_marker() {
  mkdir -p "$1/.artifacts"
  echo x >"$1/.artifacts/progress-log.md"
}

run_via_adapter() {
  local out_f err_f
  out_f=$(mktemp -p "$SCRATCH_ROOT")
  err_f=$(mktemp -p "$SCRATCH_ROOT")
  printf '%s' "$1" | bash "$ADAPTER" "$SCRIPT" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

agy_denied() {
  [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qE '"decision"[[:space:]]*:[[:space:]]*"deny"'
}

expect_agy_allow() {
  if agy_denied || [ "$CODE" -ne 0 ]; then
    fail "$1 -> decision not deny" "code=$CODE out=[$OUT] err=[$ERR]"
    return 1
  fi
  pass "$1 -> exit 0, decision not deny"
}

expect_agy_deny() {
  if ! agy_denied; then
    fail "$1 -> exit 0 with decision deny" "code=$CODE out=[$OUT] err=[$ERR]"
    return 1
  fi
  pass "$1 -> exit 0, decision deny"
}

agy_payload() {
  printf '{"toolCall":{"name":"write_to_file","id":"call-1","arguments":{"TargetFile":"%s","Cwd":"%s"}},"cwd":"%s","conversationId":"conv-1"}' "$1" "$2" "$2"
}

case_marker() {
  local m main t at
  for m in 0 1; do
    fixture "mk$m"
    main="${PARENT%/.workflows/*}"
    [ "$m" = 1 ] && add_main_marker "$main"
    local pl dc lpl ldc
    pl=$(plans_dir "$PARENT")
    dc=$(docs_dir "$PARENT")
    lpl=$(plans_dir "$CHILD")
    ldc=$(docs_dir "$CHILD")

    for at in "" builder coder contract-tester; do
      chk "M1 [marker=$m ${at:-none}]: lane product write -> allow" a "$CHILD/src/lane.js" "$at" "$A1" "$CHILD"
    done
    chk "M1 [marker=$m builder]: lane docs-shaped path -> deny" d "$ldc/t.md" builder "$A1" "$CHILD"
    chk "M1 [marker=$m builder]: lane plans-shaped path -> deny" d "$lpl/p-12-14-26/plan.md" builder "$A1" "$CHILD"

    chk "M3 [marker=$m orchestrator]: parent product -> deny" d "$PARENT/src/app.js"
    chk "M3 [marker=$m orchestrator]: parent plan.md -> deny" d "$pl/m-plan-12-14-26/plan.md"
    chk "M3 [marker=$m orchestrator]: parent *-review.md -> allow" a "$pl/m-plan-12-14-26/plan-review.md"
    chk "M3 [marker=$m planner]: parent plans -> allow" a "$pl/m-plan-12-14-26/plan.md" planner
    chk "M3 [marker=$m planner]: parent product -> deny" d "$PARENT/src/app.js" planner
    chk "M3 [marker=$m documenter]: parent docs -> allow" a "$dc/t.md" documenter
    chk "M3 [marker=$m documenter]: parent product -> deny" d "$PARENT/src/app.js" documenter
    chk "M3 [marker=$m builder]: parent product -> deny" d "$PARENT/src/app.js" builder "$A1"

    run_via_adapter "$(agy_payload "$CHILD/src/agy-lane.js" "$CHILD")"
    expect_agy_allow "M6 [marker=$m]: Antigravity lane write via adapter"
    run_via_adapter "$(agy_payload "$PARENT/src/agy-parent.js" "$PARENT")"
    expect_agy_deny "M6 control [marker=$m]: Antigravity parent product write via adapter"
  done

  local ch
  ch=$(new_main_repo)
  add_main_marker "$ch"
  chk "M4 [marker=1]: chat run, main-checkout product write, start in main -> deny" d "$ch/src/app.js" "" "" "$ch"
  chk "M4 [marker=1]: chat run, builder agent_type, start in main -> deny" d "$ch/src/app.js" builder "$A1" "$ch"
  chk "M4 [marker=1]: chat run, scratch report -> allow" a "$ch/.artifacts/reports/s/report.md" "" "" "$ch"

  for m in 0 1; do
    fixture "sub$m"
    main="${PARENT%/.workflows/*}"
    [ "$m" = 1 ] && add_main_marker "$main"
    local src
    src=$(new_main_repo)
    echo x >"$src/f.txt"
    git -C "$src" add f.txt
    git -C "$src" commit -q -m f
    git -c protocol.file.allow=always -C "$PARENT" submodule add -q "$src" vendor-sub >/dev/null 2>&1
    if [ ! -e "$PARENT/vendor-sub/.git" ]; then
      fail "M5 [marker=$m]: submodule fixture" "submodule not created"
      continue
    fi
    chk "M5 [marker=$m]: product write inside submodule of run parent -> deny" d "$PARENT/vendor-sub/f.txt"
    chk "M5 [marker=$m planner]: product write inside submodule of run parent -> deny" d "$PARENT/vendor-sub/f.txt" planner
  done
}
case_marker

case_asks() {
  local f t tool at
  fixture asks
  for tool in Write Edit; do
    for f in 1.md 12.md; do
      chk "A1 [$tool]: main session, asks/$f -> allow" a "$PARENT/.artifacts/asks/$f" "" "" "" "$tool"
    done
    for f in notes.md sub/1.md 1.txt; do
      chk "A2 [$tool]: main session, asks/$f -> deny" d "$PARENT/.artifacts/asks/$f" "" "" "" "$tool"
    done

    t="$PARENT/.artifacts/asks/1.md"
    chk "A3 [$tool]: agent_id, no agent_type, asks/1.md -> deny" d "$t" "" "$A1" "" "$tool"
    chk "A3 [$tool]: agent_id, agent_type=general-purpose, asks/1.md -> deny" d "$t" general-purpose "$A1" "" "$tool"
    for at in builder planner documenter committee; do
      chk "A4 [$tool]: agent_type=$at, asks/1.md -> deny" d "$t" "$at" "$A1" "" "$tool"
    done
  done

  t="$PARENT/.artifacts/asks/notes.md"
  run_hook "$(mk_payload Write "$t")"
  expect_deny "A5: main session deny message under the run dir" "$t" "asks/<number>.md"
}
case_asks

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
if [ "$TOTAL_FAIL" -eq 0 ]; then
  exit 0
else
  exit 1
fi
