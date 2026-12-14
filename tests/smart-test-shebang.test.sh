#!/usr/bin/env bash
# Contract tests for smart-test.sh extensionless shebang dispatch.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="${SMART_TEST_SCRIPT:-$REPO_ROOT/agent-agnostic/hooks/smart-test.sh}"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -e "$d" ] && rm -rf "$d"
  done
  return 0
}
trap cleanup EXIT

new_fixture() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  mkdir -p "$d/bin"
  printf '%s' "$d"
}

# write_script <path> <first-line>
write_script() {
  mkdir -p "$(dirname "$1")"
  printf '%s\nprint("hi")\n' "$2" >"$1"
  chmod +x "$1"
}

payload() {
  python3 -c '
import json, sys
print(json.dumps({"tool_name": "Edit", "file_path": sys.argv[1], "cwd": sys.argv[2]}))
' "$1" "$2"
}

CODE=0
OUT=""
run_hook() {
  local fx="$1" file="$2" pl errf
  pl=$(mktemp); SCRATCH_DIRS+=("$pl")
  errf=$(mktemp); SCRATCH_DIRS+=("$errf")
  payload "$file" "$fx" >"$pl"
  (cd "$fx" && CLAUDE_HOOKS_TEST_MODES=focused,package timeout 120 bash "$SCRIPT" <"$pl" >"$errf" 2>&1)
  CODE=$?
  OUT=$(cat "$errf")
}

fx=$(new_fixture)
write_script "$fx/bin/tool" '#!/usr/bin/env python3'
run_hook "$fx" "$fx/bin/tool"
if printf '%s' "$OUT" | grep -qF 'Missing required test file'; then
  pass "01 env python3 shebang without test file reports Missing required test file"
else
  fail "01 env python3 shebang without test file reports Missing required test file" "code=$CODE out=[$OUT]"
fi

fx=$(new_fixture)
write_script "$fx/bin/tool" '#!/usr/bin/python'
run_hook "$fx" "$fx/bin/tool"
if printf '%s' "$OUT" | grep -qF 'Missing required test file'; then
  pass "02 direct python shebang without test file reports Missing required test file"
else
  fail "02 direct python shebang without test file reports Missing required test file" "code=$CODE out=[$OUT]"
fi

fx=$(new_fixture)
write_script "$fx/bin/tool" '#!/usr/bin/env node'
run_hook "$fx" "$fx/bin/tool"
if printf '%s' "$OUT" | grep -qF 'No test runner configured' && ! printf '%s' "$OUT" | grep -qF 'No applicable tests'; then
  pass "03 node shebang is routed to the JS runner"
else
  fail "03 node shebang is routed to the JS runner" "code=$CODE out=[$OUT]"
fi

fx=$(new_fixture)
write_script "$fx/bin/tool" '#!/usr/bin/env bash'
run_hook "$fx" "$fx/bin/tool"
if printf '%s' "$OUT" | grep -qF 'No applicable tests' && ! printf '%s' "$OUT" | grep -qF 'Missing required test file'; then
  pass "04 bash shebang logs No applicable tests"
else
  fail "04 bash shebang logs No applicable tests" "code=$CODE out=[$OUT]"
fi

fx=$(new_fixture)
write_script "$fx/bin/tool" '#!/bin/sh'
run_hook "$fx" "$fx/bin/tool"
if printf '%s' "$OUT" | grep -qF 'No applicable tests' && ! printf '%s' "$OUT" | grep -qF 'Missing required test file'; then
  pass "05 sh shebang logs No applicable tests"
else
  fail "05 sh shebang logs No applicable tests" "code=$CODE out=[$OUT]"
fi

fx=$(new_fixture)
write_script "$fx/examples/lib/tool" '#!/usr/bin/env python3'
run_hook "$fx" "$fx/examples/lib/tool"
if ! printf '%s' "$OUT" | grep -qF 'Missing required test file'; then
  pass "06 python shebang under examples skip pattern does not require a test"
else
  fail "06 python shebang under examples skip pattern does not require a test" "code=$CODE out=[$OUT]"
fi

fx=$(new_fixture)
write_script "$fx/vendor/lib/tool" '#!/usr/bin/env python3'
run_hook "$fx" "$fx/vendor/lib/tool"
if ! printf '%s' "$OUT" | grep -qF 'Missing required test file'; then
  pass "07 python shebang under vendor skip pattern does not require a test"
else
  fail "07 python shebang under vendor skip pattern does not require a test" "code=$CODE out=[$OUT]"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
