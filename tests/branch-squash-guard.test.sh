#!/usr/bin/env bash
# Contract test: branch-squash-guard push denials by integration mode.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="$REPO_ROOT/agent-agnostic/hooks/branch-squash-guard.sh"

PASS=0; FAIL=0
SANDBOX=$(mktemp -d)
EMPTY_HOME=$(mktemp -d)
trap 'rm -rf "$SANDBOX" "$EMPTY_HOME"' EXIT

ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

# make_repo <mode: A|B> <branch> [extra-env-json-fragment]
# Builds a fresh fixture (own bare origin) and sets FIXTURE, or "" on failure.
make_repo() {
  local mode="$1" branch="$2" extra="${3:-}"
  local root dir origin actual
  FIXTURE=""
  root=$(mktemp -d "$SANDBOX/fx.XXXXXX")
  dir="$root/work"; origin="$root/origin.git"
  git init -q --bare "$origin" >/dev/null 2>/dev/null
  git init -q -b main "$dir" >/dev/null 2>/dev/null
  git -C "$dir" config user.email t@example.com
  git -C "$dir" config user.name tester
  git -C "$dir" commit -q --allow-empty -m init >/dev/null 2>/dev/null
  git -C "$dir" remote add origin "$origin" >/dev/null 2>/dev/null
  git -C "$dir" push -q origin main >/dev/null 2>/dev/null
  mkdir -p "$dir/.claude"
  if [ "$mode" = A ]; then
    git -C "$dir" branch dev >/dev/null 2>/dev/null
    git -C "$dir" push -q origin dev >/dev/null 2>/dev/null
    printf '{"env":{"CLAUDE_BASE_BRANCH":"dev"%s}}\n' "$extra" > "$dir/.claude/settings.json"
  elif [ -n "$extra" ]; then
    printf '{"env":{%s}}\n' "${extra#,}" > "$dir/.claude/settings.json"
  fi
  if [ "$branch" != main ]; then
    git -C "$dir" checkout -q -b "$branch" >/dev/null 2>/dev/null
  fi
  actual=$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null)
  if [ "$actual" != "$branch" ]; then
    FIXTURE_ERR="fixture on '$actual', expected '$branch' ($dir)"
    return 1
  fi
  FIXTURE="$dir"
}

# run_hook <dir> <command> -> sets RC and ERR
run_hook() {
  local dir="$1" cmd="$2"
  ERR=$(printf '{"tool_name":"Bash","tool_input":{"command":"%s"},"cwd":"%s"}' "$cmd" "$dir" \
    | HOME="$EMPTY_HOME" bash "$HOOK" 2>&1 >/dev/null)
  RC=$?
}

# case_deny / case_allow <name> <mode> <branch> <command> [extra]
case_deny() {
  local name="$1" mode="$2" branch="$3" cmd="$4" extra="${5:-}"
  if ! make_repo "$mode" "$branch" "$extra"; then
    bad "$name" "$FIXTURE_ERR"
    return
  fi
  run_hook "$FIXTURE" "$cmd"
  if [ "$RC" -eq 2 ] && [[ "$ERR" == "branch-squash-guard: DENIED"* ]]; then
    ok "$name"
  else
    bad "$name" "rc=$RC stderr=$ERR"
  fi
}

case_allow() {
  local name="$1" mode="$2" branch="$3" cmd="$4" extra="${5:-}"
  if ! make_repo "$mode" "$branch" "$extra"; then
    bad "$name" "$FIXTURE_ERR"
    return
  fi
  run_hook "$FIXTURE" "$cmd"
  if [ "$RC" -eq 0 ]; then
    ok "$name"
  else
    bad "$name" "rc=$RC stderr=$ERR"
  fi
}

echo "branch-squash-guard contract"

if [ ! -f "$HOOK" ]; then
  bad "hook exists" "missing: $HOOK"
  printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
  exit 1
fi
ok "hook exists"

echo "controls"
case_allow "control: git status allowed" B feature/x "git status"
case_deny  "control: force push denied" B feature/x "git push --force origin feature/x"

echo "mode B (base main, no dev)"
case_allow "B: push origin feature/x:feature/x allowed on feature/x" B feature/x "git push origin feature/x:feature/x"
case_allow "B: push -u origin HEAD allowed on feature/x" B feature/x "git push -u origin HEAD"
case_deny  "B: push origin main denied" B main "git push origin main"
case_deny  "B: push -u origin HEAD denied while on main" B main "git push -u origin HEAD"

echo "mode A (base dev)"
case_deny  "A: push origin dev denied" A bug/y "git push origin dev"
case_deny  "A: push origin main denied" A bug/y "git push origin main"
case_allow "A: push origin bug/y allowed" A bug/y "git push origin bug/y"

echo "hotfix escape"
case_deny  "A+hotfix: push origin main still denied" A bug/y "git push origin main" ',"CLAUDE_HOTFIX_MAIN_AUTHORIZED":"1"'

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
