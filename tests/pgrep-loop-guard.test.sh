#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/pgrep-loop-guard.sh.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REAL_SCRIPT="$REPO_ROOT/agent-agnostic/hooks/pgrep-loop-guard.sh"
SCRIPT="$REAL_SCRIPT"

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
  TOOL="$1" CMD="$2" python3 -c '
import json, os
print(json.dumps({"tool_name": os.environ["TOOL"], "tool_input": {"command": os.environ["CMD"]}}))
'
}

run_cmd() {
  run_hook "$(build_payload "${TOOL_NAME:-Bash}" "$1")"
}

assert_allow() {
  run_cmd "$2"
  if [ "$CODE" -ne 0 ]; then
    fail "$1" "expected exit 0, code=$CODE err=[$ERR]"
  else
    pass "$1"
  fi
}

assert_block() {
  run_cmd "$2"
  if [ "$CODE" -ne 2 ]; then
    fail "$1" "expected exit 2, code=$CODE out=[$OUT] err=[$ERR]"
  elif [ -z "$ERR" ]; then
    fail "$1" "expected stderr reason, got empty"
  else
    pass "$1"
  fi
}

assert_inert() {
  if [ "$CODE" -ne 0 ]; then
    fail "$1" "expected exit 0, code=$CODE err=[$ERR]"
  else
    pass "$1"
  fi
}

if bash -n "$REAL_SCRIPT" 2>/dev/null; then
  pass "00: bash -n pgrep-loop-guard.sh"
else
  fail "00: bash -n pgrep-loop-guard.sh" "syntax error or missing script"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

DENY_CASES=(
  "while pgrep -f x; do sleep 1; done"
  "until ! pgrep -f x; do sleep 1; done"
  "while true; do pgrep -af x || break; sleep 1; done"
  "while pgrep --full x; do :; done"
  "while pgrep -fl x; do sleep 1; done"
)

i=0
for c in "${DENY_CASES[@]}"; do
  i=$((i + 1))
  assert_block "D$i: deny [$c]" "$c"
  assert_block "D$i-cd: deny with cd prefix [$c]" "cd /tmp && $c"
done

run_cmd "while pgrep -f x; do sleep 1; done"
if printf '%s' "$ERR" | grep -qi 'pgrep -f'; then
  pass "R1: reason names pgrep -f"
else
  fail "R1: reason names pgrep -f" "err=[$ERR]"
fi
if printf '%s' "$ERR" | grep -qiE 'PID|pid'; then
  pass "R2: reason offers a PID alternative"
else
  fail "R2: reason offers a PID alternative" "err=[$ERR]"
fi
if printf '%s' "$ERR" | grep -qi 'file'; then
  pass "R3: reason offers a file alternative"
else
  fail "R3: reason offers a file alternative" "err=[$ERR]"
fi
if printf '%s' "$ERR" | grep -q -- 'pgrep -x'; then
  pass "R4: reason offers pgrep -x alternative"
else
  fail "R4: reason offers pgrep -x alternative" "err=[$ERR]"
fi
if printf '%s' "$ERR" | grep -qiE 'shell|itself|own|match'; then
  pass "R5: reason explains the self-match"
else
  fail "R5: reason explains the self-match" "err=[$ERR]"
fi

assert_allow "A1: bare pgrep -f outside a loop" "pgrep -f x"
assert_allow "A2: while with pgrep -x" "while pgrep -x node; do sleep 1; done"
assert_allow "A3: while with plain pgrep" "while pgrep node; do sleep 1; done"
assert_allow "A4: for loop with pgrep -f" "for i in 1 2 3; do pgrep -f x; done"
assert_allow "A5: grep for the text inside quotes" 'grep -n "while pgrep -f" file'
assert_allow "A6: quoted loop text in echo" "echo 'while pgrep -f x; do :; done'"

HEREDOC_CMD=$(printf "cat > f <<'EOF'\nwhile pgrep -f x; do sleep 1; done\nEOF\n")
assert_allow "A7: loop text only inside heredoc body" "$HEREDOC_CMD"

run_hook_empty
assert_inert "I1: empty stdin is inert"

run_hook ''
assert_inert "I2: empty payload is inert"

run_hook 'not json at all {{{'
assert_inert "I3: garbage JSON is inert"

run_hook '{"tool_input":{}}'
assert_inert "I4: no command is inert"

TOOL_NAME=Monitor
assert_block "M1: Monitor while pgrep -f" "while pgrep -f x; do sleep 1; done"
assert_block "M2: Monitor until ! pgrep -f" "until ! pgrep -f x; do sleep 1; done"
assert_block "M3: Monitor body pgrep -af" "while true; do pgrep -af x || break; sleep 1; done"
assert_block "M4: Monitor --full with cd prefix" "cd /tmp && while pgrep --full x; do :; done"
assert_allow "M5: Monitor while pgrep -x" "while pgrep -x node; do sleep 1; done"
assert_allow "M6: Monitor bare pgrep -f" "pgrep -f x"
TOOL_NAME=Bash

STUB_DIR=$(mktemp -d)
printf '#!/usr/bin/env bash\nexit 0\n' >"$STUB_DIR/stub.sh"
chmod +x "$STUB_DIR/stub.sh"
SCRIPT="$STUB_DIR/stub.sh"
for c in "${DENY_CASES[@]}"; do
  run_cmd "$c"
  if [ "$CODE" -ne 2 ]; then
    pass "P: positive control, stub does not block [$c]"
  else
    fail "P: positive control [$c]" "stub unexpectedly blocked"
  fi
done
SCRIPT="$REAL_SCRIPT"
rm -rf "$STUB_DIR"

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
