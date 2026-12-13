#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/no-attribution-guard.sh.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/no-attribution-guard.sh"

M1="Co-Authored""-By"
M2="Claude-Ses""sion"
M3="claude.ai/code/""session"

TOTAL_PASS=0
TOTAL_FAIL=0

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

OUT=""
ERR=""
CODE=0
run_hook() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  printf '%s' "$1" | "$SCRIPT" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

run_hook_empty() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  "$SCRIPT" </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

build_payload() {
  CMD="$1" python3 -c '
import json, os
print(json.dumps({"tool_name": "Bash", "tool_input": {"command": os.environ["CMD"]}}))
'
}

run_cmd() {
  run_hook "$(build_payload "$1")"
}

assert_allow() {
  run_cmd "$2"
  if [ "$CODE" -ne 0 ]; then
    fail "$1" "expected exit 0, code=$CODE err=[$ERR]"
  elif [ -n "$ERR" ]; then
    fail "$1" "expected empty stderr, err=[$ERR]"
  else
    pass "$1"
  fi
}

assert_block() {
  run_cmd "$2"
  if [ "$CODE" -ne 2 ]; then
    fail "$1" "expected exit 2, code=$CODE out=[$OUT] err=[$ERR]"
  elif ! printf '%s' "$ERR" | grep -q "BLOCKED"; then
    fail "$1" "stderr lacks BLOCKED, err=[$ERR]"
  else
    pass "$1"
  fi
}

assert_inert() {
  if [ "$CODE" -ne 0 ]; then
    fail "$1" "expected exit 0, code=$CODE err=[$ERR]"
  elif [ -n "$ERR" ]; then
    fail "$1" "expected empty stderr, err=[$ERR]"
  else
    pass "$1"
  fi
}

if bash -n "$SCRIPT" 2>/dev/null; then
  pass "00: bash -n no-attribution-guard.sh"
else
  fail "00: bash -n no-attribution-guard.sh" "syntax error or missing script"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

assert_allow "A1: merge-base after search pipeline is not a publisher" \
  "git log -1 --format=%B | grep -ciE '$M1'; git fetch -q origin dev; git merge-base --is-ancestor origin/dev HEAD && echo BASE-OK"
assert_allow "A2: search piped after commit, marker only in grep args" \
  "git commit -m 'fix: x' && git log -1 --format=%B | grep -ciE '$M1'"
assert_allow "A3: rg search" \
  "rg -i '$M1' docs/"
assert_allow "A4: commit-graph is not a publisher" \
  "git commit-graph write; grep -c '$M1' f"
assert_allow "A5a: git log --grep" \
  "git log --grep='$M2' --oneline"
assert_allow "A5b: git grep" \
  "git grep -n '$M3' -- docs"
assert_allow "A5c: grep -ci with marker, no publisher" \
  "grep -ci '$M2' file.txt"

assert_block "B1: marker in commit message" \
  "git commit -m '$M1: x'"
assert_block "B2: marker in variable then commit" \
  "MSG='$M1: x'; git commit -m \"\$MSG\""
assert_block "B3: marker text inside commit message argument" \
  "git commit -m 'a; grep $M1 b'"
assert_block "B4: printf marker piped into commit -F -" \
  "printf '$M1: x' | git commit -F -"
assert_block "B5: grep output piped into commit -F -" \
  "grep -h '$M1' f | git commit -F -"
assert_block "B6: git merge -m with marker" \
  "git merge feature -m '$M1: x'"
assert_block "B7: quoted command substitution in commit message" \
  "git commit -m \"\$(grep -h '$M1' f)\""
assert_block "B8: unquoted command substitution in commit message" \
  "git commit -m \$(grep -h '$M1' f)"
assert_block "B9: unbalanced quotes, publisher and marker fail closed" \
  "git commit -m 'unbalanced $M1: x"
assert_block "B10: sudo git tag with marker" \
  "sudo git tag -a v1 -m '$M1'"
assert_block "B11: gh pr create with session URL" \
  "gh pr create --body 'https://$M3/abc'"
assert_block "B12: gh pr edit body with marker" \
  "gh pr edit 5 --body \"text $M2 text\""
assert_block "B13: grep redirected to file then commit -F" \
  "grep -h '$M1' notes > msg; git commit -F msg"
assert_block "B14a: grep appended to file then commit -F" \
  "grep -h '$M1' notes >> msg; git commit -F msg"
assert_block "B14b: grep piped to tee then commit -F" \
  "grep -h '$M1' notes | tee msg; git commit -F msg"
assert_block "B15a: quoted semicolon arg in commit" \
  "git commit -m ';' grep '$M1: x'"
assert_block "B15b: quoted double-ampersand arg in commit" \
  "git commit -m '&&' grep '$M1: x'"
assert_block "B15c: quoted pipe arg in commit" \
  "git commit -m '|' grep '$M1: x'"
assert_block "B15d: double-quoted semicolon arg in commit" \
  "git commit -m \";\" grep '$M1: x'"
assert_block "B15e: quoted semicolon arg in pr edit body" \
  "gh pr edit 5 --body ';' grep '$M3'"
assert_block "B15f: quoted separators then marker in pr create" \
  "gh pr create --title '&&' --body '|' '$M2: x'"

run_hook_empty
assert_inert "I1: empty stdin is inert"

run_hook 'not json at all {{{'
assert_inert "I2: garbage JSON is inert"

run_hook '{"tool_input":{}}'
assert_inert "I3: no command is inert"

HEREDOC_CMD=$(printf 'cat <<EOF\n%s: x\nEOF\ngit commit -m "fix: y"' "$M1")
assert_allow "I4: marker only in heredoc body, commit outside has none" "$HEREDOC_CMD"

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
