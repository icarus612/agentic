#!/usr/bin/env bash
# scope-writes-run-record.test.sh
#
# SYNOPSIS
#   bash tests/scope-writes-run-record.test.sh
#
# DESCRIPTION
#   Contract test for the run-record check in agent-agnostic/hooks/scope-writes.sh.
#   Fixtures: a temp repo with dirty files and no worktree, a real parent
#   worktree and lane child from workflow-setup.sh, and a fake harness temp
#   folder outside any repo.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS="$REPO_ROOT/agent-agnostic/hooks"
SCRIPT="$HOOKS/scope-writes.sh"
SETUP="$HOOKS/workflow-setup.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_ROOT=$(mktemp -d)
trap 'rm -rf "$SCRATCH_ROOT"' EXIT

export HOME="$SCRATCH_ROOT/home"
export XDG_RUNTIME_DIR="$SCRATCH_ROOT/xdg"
export TMPDIR="$SCRATCH_ROOT/tmp"
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" "$TMPDIR"
unset CLAUDE_WORKFLOWS_DIR CLAUDE_DOCS_DIR CLAUDE_PROJECT_PLANS_DIR CLAUDE_BASE_BRANCH

source "$HOOKS/dae-run-detect.sh"

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

ERR=""
CODE=0
run_hook() {
  local err_f
  err_f=$(mktemp -p "$SCRATCH_ROOT")
  printf '%s' "$1" | "$SCRIPT" >/dev/null 2>"$err_f"
  CODE=$?
  ERR=$(cat "$err_f")
  rm -f "$err_f"
}

payload() {
  local target="$1" sid="${2:-}" agent_type="${3:-}" p
  p=$(printf '{"tool_name":"Write","file_path":"%s"' "$target")
  [ -n "$sid" ] && p="$p$(printf ',"session_id":"%s"' "$sid")"
  [ -n "$agent_type" ] && p="$p$(printf ',"agent_type":"%s"' "$agent_type")"
  printf '%s}' "$p"
}

allow() {
  run_hook "$(payload "$2" "$3" "${4:-}")"
  if [ "$CODE" -eq 0 ]; then pass "$1"; else fail "$1" "code=$CODE err=[$ERR]"; fi
}

deny() {
  local label="$1" target="$2" sid="$3" needle="${4:-}" at="${5:-}"
  run_hook "$(payload "$target" "$sid" "$at")"
  if [ "$CODE" -ne 2 ]; then fail "$label" "code=$CODE err=[$ERR]"; return; fi
  if [ -n "$needle" ] && ! printf '%s' "$ERR" | grep -qF -- "$needle"; then
    fail "$label" "stderr lacks [$needle]: [$ERR]"
    return
  fi
  pass "$label"
}

new_repo() {
  local d
  d=$(mktemp -d -p "$SCRATCH_ROOT")
  git -C "$d" init -q -b main
  git -C "$d" config user.email "t@example.com"
  git -C "$d" config user.name "t"
  printf 'tracked\n' >"$d/tracked.txt"
  git -C "$d" add tracked.txt
  git -C "$d" commit -q -m init
  printf 'edited\n' >"$d/tracked.txt"
  printf 'new\n' >"$d/untracked.txt"
  printf '%s' "$d"
}

record() {
  local sid="$1" mode="$2" type="$3" scratch="${4:-}" body
  body=$(printf 'TYPE=%s\nPIPELINE=x\nMODE=%s\n' "$type" "$mode")
  [ -n "$scratch" ] && body=$(printf '%s\nSCRATCHDIR=%s' "$body" "$scratch")
  printf '%s\n' "$body" | dae_run_write "$sid"
}

REPO=$(new_repo)
SCRATCHDIR_LO="$SCRATCH_ROOT/pad/reports/q-1"
MEMDIR="$HOME/.claude/projects/proj/memory"
HTMP="$TMPDIR/claude-$(id -u)"
mkdir -p "$SCRATCHDIR_LO" "$MEMDIR" "$HTMP"

STORE=$(dae_run_store)

allow "no record: main checkout file allowed as today" "$REPO/untracked.txt" "none-sid"
allow "no record: /tmp file allowed as today" "/tmp/dae-l2-probe.txt" "none-sid"
allow "no session id: allowed as today" "/tmp/dae-l2-probe.txt" ""
allow "invalid session id: allowed" "/tmp/dae-l2-probe.txt" "bad/../id"

deny "store write denied with no record" "$STORE/anything" "none-sid" "scope-writes"
deny "store write denied with no session" "$STORE/anything.baseline" "" "scope-writes"

record lo look-only map "$SCRATCHDIR_LO"
deny "store write denied under a look-only record" "$STORE/lo" "lo" "scope-writes"
allow "look-only: scratch folder file" "$SCRATCHDIR_LO/report.md" lo
allow "look-only: memory folder file" "$MEMDIR/note.md" lo
deny "look-only: harness temp denied" "$HTMP/x.py" lo "map"
deny "look-only: main checkout dirty file denied" "$REPO/tracked.txt" lo "this run only looks"
deny "look-only: main checkout new file denied" "$REPO/new.txt" lo "resolve-scratch.sh --slug"
deny "look-only: /tmp file denied" "/tmp/dae-l2-probe.txt" lo "scope-writes"
deny "look-only: home file denied" "$HOME/x.txt" lo "scope-writes"
deny "look-only: .. escape out of scratch denied" "$SCRATCHDIR_LO/../../../x.txt" lo "scope-writes"
deny "look-only: .. escape out of memory denied" "$MEMDIR/../../x.txt" lo "scope-writes"

record lonoscratch look-only map
deny "look-only before SCRATCHDIR known: denied, names resolve-scratch.sh --slug" "$REPO/a.txt" lonoscratch "resolve-scratch.sh --slug"
allow "look-only before SCRATCHDIR known: memory folder still allowed" "$MEMDIR/n.md" lonoscratch

record bld building feature
deny "store write denied under a building record" "$STORE/bld" bld "scope-writes"
allow "building: harness temp file" "$HTMP/probe.py" bld
allow "building: memory folder file" "$MEMDIR/note.md" bld
deny "building: main checkout file denied" "$REPO/tracked.txt" bld "feature"
deny "building: main checkout new file denied" "$REPO/new.txt" bld "builders"
deny "building: /tmp file denied" "/tmp/dae-l2-probe.txt" bld "scope-writes"
deny "building: .. escape out of harness temp denied" "$HTMP/../x.txt" bld "scope-writes"
deny "building: scratch-like folder not allowed" "$SCRATCHDIR_LO/report.md" bld "scope-writes"

touch -d '2 hours ago' "$(dae_run_path lo)"
run_hook "$(payload "$SCRATCHDIR_LO/report.md" lo)"
if [ -n "$(find "$(dae_run_path lo)" -mmin -5 2>/dev/null)" ]; then
  pass "a judged call touches the record"
else
  fail "a judged call touches the record" "mtime not refreshed"
fi

record idle look-only map "$SCRATCHDIR_LO"
touch -d '13 hours ago' "$(dae_run_path idle)"
allow "idle record reads as absent: /tmp file allowed" "/tmp/dae-l2-probe.txt" idle

(cd "$REPO" && "$SETUP" --type feature --name rr --base main >/dev/null 2>&1)
(cd "$REPO" && "$SETUP" --parent feature/rr --type feature --name rr-l1 >/dev/null 2>&1)
PARENT="$REPO/.workflows/rr"
CHILD="$REPO/.workflows/rr-l1"
mkdir -p "$CHILD/src"

if [ -d "$PARENT" ] && [ -d "$CHILD" ]; then
  allow "look-only: builder write in a lane child decided by existing rules" "$CHILD/src/a.txt" lo builder
  allow "building: builder write in a lane child decided by existing rules" "$CHILD/src/a.txt" bld builder
  deny "look-only: orchestrator write in parent worktree keeps today's message" "$PARENT/src/a.txt" lo "orchestrator write-scope guard"
  run_hook "$(payload "$PARENT/src/a.txt" lo)"
  if printf '%s' "$ERR" | grep -qF "look-only run"; then
    fail "worktree targets never reach the new check" "err=[$ERR]"
  else
    pass "worktree targets never reach the new check"
  fi
else
  fail "workflow-setup.sh made a parent and a lane child" "parent=$PARENT child=$CHILD"
fi

echo
echo "passed: $TOTAL_PASS failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
