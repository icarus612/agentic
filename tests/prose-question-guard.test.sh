#!/usr/bin/env bash
# Contract tests for agent-specific/claude/hooks/prose-question-guard.sh (Stop hook).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GUARD="$REPO_ROOT/agent-specific/claude/hooks/prose-question-guard.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT
export HOME="$TMP_ROOT/home"
mkdir -p "$HOME"

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

CODE=0
ERR=""

payload() {
  python3 -c '
import json, sys
msg, active, tp = sys.argv[1], sys.argv[2], sys.argv[3]
d = {"stop_hook_active": active == "1", "last_assistant_message": msg}
if tp:
    d["transcript_path"] = tp
print(json.dumps(d))
' "$1" "${2:-0}" "${3:-}"
}

run_raw() {
  ERR=$(printf '%s' "$1" | bash "$GUARD" 2>&1 >/dev/null)
  CODE=$?
}

run_msg() { run_raw "$(payload "$1" "${2:-0}" "${3:-}")"; }

expect_block() {
  local name="$1" needle="$2"
  if [ "$CODE" -ne 2 ]; then fail "$name" "exit $CODE, want 2; stderr: $ERR"; return; fi
  local n
  for n in "$needle" AskUserQuestion ask-via-wizard; do
    case "$ERR" in *"$n"*) ;; *) fail "$name" "stderr missing '$n': $ERR"; return ;; esac
  done
  pass "$name"
}

expect_allow() {
  local name="$1"
  if [ "$CODE" -ne 0 ]; then fail "$name" "exit $CODE, want 0; stderr: $ERR"; return; fi
  case "$ERR" in
    *AskUserQuestion*|*ask-via-wizard*) fail "$name" "block text on allow: $ERR"; return ;;
  esac
  pass "$name"
}

transcript() {
  python3 -c '
import json, sys
path, spec = sys.argv[1], sys.argv[2]
ask = {"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"x","name":"AskUserQuestion","input":{}}]}}
prompt = {"type":"user","message":{"role":"user","content":"do it"}}
prompt_list = {"type":"user","message":{"role":"user","content":[{"type":"text","text":"do it"}]}}
result = {"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"x","content":"ok"}]}}
other = {"type":"summary","summary":"s"}
table = {"P":prompt,"L":prompt_list,"A":ask,"R":result,"O":other}
with open(path, "w") as f:
    for c in spec:
        f.write(json.dumps(table[c]) + "\n")
' "$1" "$2"
}

Q1="Want me to push this?"
FENCE=$'Done.\n\n```\nWant me to push this?\n```'
OPTS=$'Which approach do you prefer?\n\n- Option A\n- Option B'

run_msg "All done. $Q1"
if [ "$CODE" -ne 2 ]; then
  echo "FAIL: positive control (exit $CODE, want 2; stderr: $ERR)"
  echo "aborting suite"
  exit 1
fi
pass "positive control blocks"

run_msg "All done. $Q1"
expect_block "prose question blocks" "$Q1"

run_msg "$OPTS"
expect_block "option list after question blocks" "Which approach do you prefer?"

run_msg "Finished the work.

**Should I open the PR now?**"
expect_block "bold final question blocks" "Should I open the PR now?"

LONG="Do you want me to proceed with the very long plan that involves $(printf 'alpha %.0s' $(seq 1 60))ZZTAILMARKER?"
run_msg "Done. $LONG"
if [ "$CODE" -ne 2 ]; then
  fail "question truncated to 200 chars" "exit $CODE, want 2"
else
  if printf '%s' "$ERR" | grep -q ZZTAILMARKER; then fail "question truncated to 200 chars" "tail present"
  elif printf '%s' "$ERR" | grep -q "Do you want me to proceed with the very long plan"; then pass "question truncated to 200 chars"
  else fail "question truncated to 200 chars" "question head missing: $ERR"
  fi
fi

run_msg "$FENCE";                                                   expect_allow "question in fenced code block"
run_msg 'Run `Want me to push this?` to see it.';                   expect_allow "question in inline code span"
run_msg $'Done.\n\n> Want me to push this?';                        expect_allow "question in blockquote"
run_msg 'The prompt says "Want me to push this?"';                  expect_allow "question in straight double quotes"
run_msg $'The prompt says “Want me to push this?”';       expect_allow "question in curly double quotes"
run_msg 'Why does it fail? Because X is null.';                     expect_allow "rhetorical question answered in same block"
run_msg $'Summary.\n\n## Why?'; expect_allow "heading with question mark"
run_msg $'Results:\n\n| a | b? |\n|---|---|\n| 1 | 2 |'; expect_allow "table row with question mark"
run_msg 'See https://example.com/search?q=1';                       expect_allow "URL ending in ?q=1"
run_msg 'Everything is finished and tested.';                       expect_allow "no question"
run_msg $'Should we ship this?\n\nI shipped it and all tests pass.'; expect_allow "question only in early paragraph"

run_msg "All done. $Q1" 1;                                          expect_allow "stop_hook_active true allows"
run_raw "";                                                         expect_allow "empty stdin"
run_raw "not json {{{";                                             expect_allow "non-JSON stdin"
run_raw '{"stop_hook_active": false}';                              expect_allow "no last_assistant_message"

T="$TMP_ROOT/t.jsonl"
BLOCKMSG="All done. $Q1"

transcript "$T" PAO; run_msg "$BLOCKMSG" 0 "$T"
expect_allow "AskUserQuestion after last user prompt exempts"

transcript "$T" PLAO; run_msg "$BLOCKMSG" 0 "$T"
expect_allow "list-content user prompt then AskUserQuestion exempts"

transcript "$T" APO; run_msg "$BLOCKMSG" 0 "$T"
expect_block "AskUserQuestion before last user prompt still blocks" "$Q1"

transcript "$T" PAR; run_msg "$BLOCKMSG" 0 "$T"
expect_allow "tool_result-only user entry after AskUserQuestion still exempt"

transcript "$T" PO; run_msg "$BLOCKMSG" 0 "$T"
expect_block "transcript without AskUserQuestion blocks" "$Q1"

run_msg "$BLOCKMSG" 0 "$TMP_ROOT/missing.jsonl"
expect_block "unreadable transcript still blocks" "$Q1"

echo "passed=$TOTAL_PASS failed=$TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
