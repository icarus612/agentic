#!/usr/bin/env bash
# Contract tests for smart-test.sh and the session temporary folder.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="${SMART_TEST_SCRIPT:-$REPO_ROOT/agent-agnostic/hooks/smart-test.sh}"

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

ROOT=$(realpath "$(mktemp -d)")
trap 'rm -rf "$ROOT"' EXIT
export TMPDIR="$ROOT"

SESSION="$ROOT/claude-$(id -u)"
SIBLING="$ROOT/claude-$(id -u)x"
PROJ="$ROOT/proj"
STUBS="$ROOT/stubs"
mkdir -p "$SESSION" "$SIBLING" "$PROJ" "$STUBS"

cat >"$STUBS/go" <<'EOF'
#!/usr/bin/env bash
[ "${1:-}" = "version" ] && echo "go version go1.22.0 linux/amd64"
exit 0
EOF
printf '#!/usr/bin/env bash\nexit 0\n' >"$STUBS/gotestsum"
chmod +x "$STUBS/go" "$STUBS/gotestsum"

payload() {
  python3 -c '
import json, sys
print(json.dumps({"tool_name": "Edit", "file_path": sys.argv[1], "cwd": sys.argv[2]}))
' "$1" "$2"
}

CODE=0
OUT=""
# run_hook <cwd> <file> [tmpdir] [modes]
run_hook() {
  local dir="$1" file="$2" tmp="${3:-$ROOT}" modes="${4:-focused}"
  payload "$file" "$dir" >"$ROOT/payload.json"
  (cd "$dir" && PATH="$STUBS:$PATH" TMPDIR="$tmp" CLAUDE_HOOKS_TEST_MODES="$modes" \
    timeout 120 bash "$SCRIPT" <"$ROOT/payload.json" >"$ROOT/out.log" 2>&1)
  CODE=$?
  OUT=$(cat "$ROOT/out.log")
}

has() {
  printf '%s' "$OUT" | grep -qF -- "$1"
}

has_missing() {
  has 'Missing required test file' || has 'No test runner configured and no tests found' || has 'No tests found'
}

expect_exempt() {
  if [ "$CODE" -eq 0 ] && ! has_missing; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=[$OUT]"
  fi
}

expect_no_missing_message() {
  if ! has_missing; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=[$OUT]"
  fi
}

# expect_missing <name> <message>
expect_missing() {
  if [ "$CODE" -eq 2 ] && has "$2"; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=[$OUT]"
  fi
}

expect_focused_failure() {
  if [ "$CODE" -eq 2 ] && has "$2" && has 'Focused tests failed'; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=[$OUT]"
  fi
}

make_py() {
  mkdir -p "$(dirname "$1")"
  printf 'def greet():\n    return "hi"\n' >"$1"
}

make_js() {
  mkdir -p "$(dirname "$1")"
  printf 'module.exports = () => "hi";\n' >"$1"
}

make_go() {
  mkdir -p "$(dirname "$1")"
  printf 'module example.com/fx\n\ngo 1.22\n' >"$(dirname "$1")/go.mod"
  printf 'package fx\n\nfunc Greet() string { return "hi" }\n' >"$1"
}

make_py_script() {
  mkdir -p "$(dirname "$1")"
  printf '#!/usr/bin/env python3\nprint("hi")\n' >"$1"
  chmod +x "$1"
}

# make_failing_pytest <path> <marker>
make_failing_pytest() {
  cat >"$1" <<EOF
import unittest


class ToolTest(unittest.TestCase):
    def test_tool(self):
        raise AssertionError("$2")
EOF
}

d="$SESSION/c01"
make_py "$d/mod.py"
run_hook "$d" "$d/mod.py"
expect_exempt "01 session folder .py without test is exempt"
run_hook "$d" "$d/mod.py" "$ROOT" focused,package
expect_no_missing_message "01 package mode reports no missing test"

d="$SESSION/c02"
make_js "$d/mod.js"
run_hook "$d" "$d/mod.js"
expect_exempt "02 session folder .js without test is exempt"

d="$SESSION/c03"
make_go "$d/mod.go"
run_hook "$d" "$d/mod.go"
expect_exempt "03 session folder .go without test is exempt"

d="$SESSION/c04"
make_py_script "$d/tool"
run_hook "$d" "$d/tool"
expect_exempt "04 session folder python shebang script without test is exempt"
run_hook "$d" "$d/tool" "$ROOT" focused,package
expect_no_missing_message "04 package mode reports no missing test"

d="$SESSION/c05"
make_py "$d/tool.py"
make_failing_pytest "$d/test_tool.py" "SESSION_TMP_MARKER_05"
run_hook "$d" "$d/tool.py"
expect_focused_failure "05 session folder .py with failing test still fails" "SESSION_TMP_MARKER_05"

d="$SESSION/c06"
make_py_script "$d/tool"
make_failing_pytest "$d/test_tool.py" "SESSION_TMP_MARKER_06"
run_hook "$d" "$d/tool"
expect_focused_failure "06 session folder python script with failing test still fails" "SESSION_TMP_MARKER_06"

d="$SESSION/c07"
mkdir -p "$d/node_modules/.bin"
printf '#!/usr/bin/env node\nconsole.log("hi");\n' >"$d/tool"
chmod +x "$d/tool"
printf 'test("tool", () => { throw new Error("boom"); });\n' >"$d/tool.test.js"
printf '{"scripts":{"test":"vitest"}}\n' >"$d/package.json"
printf '#!/usr/bin/env bash\necho SESSION_TMP_MARKER_07\nexit 1\n' >"$d/node_modules/.bin/vitest"
chmod +x "$d/node_modules/.bin/vitest"
run_hook "$d" "$d/tool"
expect_focused_failure "07 session folder node script with failing test still fails" "SESSION_TMP_MARKER_07"

d="$PROJ/c08"
make_py "$d/mod.py"
run_hook "$d" "$d/mod.py"
expect_missing "08 project .py without test still fails" 'Missing required test file'

d="$SIBLING/c09"
make_py "$d/mod.py"
run_hook "$d" "$d/mod.py"
expect_missing "09 sibling claude-<uid>x folder is not exempt" 'Missing required test file'

d="$SESSION/c10a"
mkdir -p "$d"
make_py "$PROJ/c10a/mod.py"
ln -s "$PROJ/c10a/mod.py" "$d/mod.py"
run_hook "$d" "$d/mod.py"
expect_missing "10a file link inside session folder to project file is not exempt" 'Missing required test file'

make_py "$PROJ/c10b/mod.py"
ln -s "$PROJ/c10b" "$SESSION/c10b"
run_hook "$SESSION/c10b" "$SESSION/c10b/mod.py"
expect_missing "10b directory link inside session folder to project is not exempt" 'Missing required test file'

REAL="$ROOT/real-tmp"
LINK="$ROOT/link-tmp"
mkdir -p "$REAL/claude-$(id -u)"
ln -s "$REAL" "$LINK"

d="$LINK/claude-$(id -u)/c11a"
make_py "$d/mod.py"
run_hook "$d" "$d/mod.py" "$LINK"
expect_exempt "11a symlinked TMPDIR, file path through the link, is exempt"

d="$REAL/claude-$(id -u)/c11b"
make_py "$d/mod.py"
run_hook "$d" "$d/mod.py" "$LINK"
expect_exempt "11b symlinked TMPDIR, resolved file path, is exempt"

d="$PROJ/c12a"
make_py_script "$d/tool"
run_hook "$d" "$d/tool"
expect_missing "12a project python shebang script without test still fails" 'Missing required test file'

d="$PROJ/c12b"
make_go "$d/mod.go"
run_hook "$d" "$d/mod.go"
expect_missing "12b project .go without test still fails" 'Missing required test file'

d="$PROJ/c12c"
make_js "$d/mod.js"
run_hook "$d" "$d/mod.js"
expect_missing "12c project .js without test still fails" 'No test runner configured and no tests found'

mkdir -p "/tmp/claude-$(id -u)"
if d=$(mktemp -d "/tmp/claude-$(id -u)/smart-test.XXXXXX"); then
  trap 'rm -rf "$ROOT" "$d"' EXIT
  make_py "$d/mod.py"
  payload "$d/mod.py" "$d" >"$ROOT/payload.json"
  (cd "$d" && env -u TMPDIR CLAUDE_HOOKS_TEST_MODES=focused \
    timeout 120 bash "$SCRIPT" <"$ROOT/payload.json" >"$ROOT/out.log" 2>&1)
  CODE=$?
  OUT=$(cat "$ROOT/out.log")
  expect_exempt "13 TMPDIR unset, file under /tmp/claude-<uid> is exempt"
else
  fail "13 TMPDIR unset, file under /tmp/claude-<uid> is exempt" "mktemp failed"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
