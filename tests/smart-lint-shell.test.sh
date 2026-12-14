#!/usr/bin/env bash
# Contract tests for smart-lint.sh shell (.sh) linting via shellcheck.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="${SMART_LINT_SCRIPT:-$REPO_ROOT/agent-agnostic/hooks/smart-lint.sh}"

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
    [ -n "$d" ] && [ -d "$d" ] && rm -rf "$d"
  done
  return 0
}
trap cleanup EXIT

SCRATCH=$(mktemp -d)
SCRATCH_DIRS+=("$SCRATCH")

TOOLS="$SCRATCH/tools"
mkdir -p "$TOOLS"
IFS=: read -r -a PATH_DIRS <<<"$PATH"
for dir in "${PATH_DIRS[@]}"; do
  [ -d "$dir" ] || continue
  for exe in "$dir"/*; do
    name=$(basename "$exe")
    [ "$name" = "shellcheck" ] && continue
    [ -x "$exe" ] && [ ! -d "$exe" ] && [ ! -e "$TOOLS/$name" ] && ln -s "$exe" "$TOOLS/$name"
  done
done

FIXTURE="$SCRATCH/proj"
mkdir -p "$FIXTURE"
git -C "$FIXTURE" init -q 2>/dev/null
printf '#!/usr/bin/env bash\necho hello\n' >"$FIXTURE/hook.sh"

# make_stub <dir> <exit-code> <output>
make_stub() {
  mkdir -p "$1"
  cat >"$1/shellcheck" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >>"$1/argv.log"
echo "$3"
exit $2
STUB
  chmod +x "$1/shellcheck"
}

CODE=0
OUT=""
# run_hook <path-prefix-dir> [ENV=VAL ...]
run_hook() {
  local prefix="$1"
  shift
  local payload
  payload=$(printf '{"tool_name":"Write","file_path":"%s","cwd":"%s"}' "$FIXTURE/hook.sh" "$FIXTURE")
  OUT=$(cd "$FIXTURE" && printf '%s' "$payload" | env PATH="$prefix:$TOOLS" "$@" timeout 60 bash "$SCRIPT" 2>&1)
  CODE=$?
}

# 01 findings: blocking failure with shellcheck output
S1="$SCRATCH/stub-fail"
make_stub "$S1" 1 "SC2086-MARKER finding text"
run_hook "$S1" CLAUDE_HOOKS_SHELL_ENABLED=true
if [ "$CODE" -ne 0 ] && printf '%s' "$OUT" | grep -qF "SC2086-MARKER"; then
  pass "01 shellcheck findings block and print output"
else
  fail "01 shellcheck findings block and print output" "code=$CODE out=[$OUT]"
fi

# 02 clean
S2="$SCRATCH/stub-ok"
make_stub "$S2" 0 "STUB-CLEAN-OUTPUT"
run_hook "$S2" CLAUDE_HOOKS_SHELL_ENABLED=true
if [ "$CODE" -eq 0 ] && [ -f "$S2/argv.log" ]; then
  pass "02 clean shellcheck passes and was invoked on the .sh file"
else
  fail "02 clean shellcheck passes and was invoked on the .sh file" "code=$CODE ran=$([ -f "$S2/argv.log" ] && echo yes || echo no) out=[$OUT]"
fi

# 03 default severity is error
if [ -f "$S2/argv.log" ] && grep -qE -e '-S[ =]?error' "$S2/argv.log" && grep -qF "hook.sh" "$S2/argv.log"; then
  pass "03 default severity error and target file passed"
else
  fail "03 default severity error and target file passed" "argv=[$(cat "$S2/argv.log" 2>/dev/null)]"
fi

# 04 severity override
S4="$SCRATCH/stub-sev"
make_stub "$S4" 0 "ok"
run_hook "$S4" CLAUDE_HOOKS_SHELLCHECK_SEVERITY=warning
if [ -f "$S4/argv.log" ] && grep -qE -e '-S[ =]?warning' "$S4/argv.log"; then
  pass "04 CLAUDE_HOOKS_SHELLCHECK_SEVERITY overrides severity"
else
  fail "04 CLAUDE_HOOKS_SHELLCHECK_SEVERITY overrides severity" "argv=[$(cat "$S4/argv.log" 2>/dev/null)]"
fi

# 05 shellcheck absent: one-line install hint, treated clean
EMPTY="$SCRATCH/empty"
mkdir -p "$EMPTY"
run_hook "$EMPTY" CLAUDE_HOOKS_SHELL_ENABLED=true
if [ "$CODE" -eq 0 ] && printf '%s' "$OUT" | grep -qi "shellcheck" && printf '%s' "$OUT" | grep -qiE "install|apt|brew|dnf|pacman"; then
  pass "05 absent shellcheck prints install hint and passes"
else
  fail "05 absent shellcheck prints install hint and passes" "code=$CODE out=[$OUT]"
fi

# 06 disabled: skipped even with failing stub
S6="$SCRATCH/stub-disabled"
make_stub "$S6" 1 "SHOULD-NOT-APPEAR"
run_hook "$S6" CLAUDE_HOOKS_SHELL_ENABLED=false
if [ "$CODE" -eq 0 ] && [ ! -f "$S6/argv.log" ] && ! printf '%s' "$OUT" | grep -qF "SHOULD-NOT-APPEAR"; then
  pass "06 CLAUDE_HOOKS_SHELL_ENABLED=false skips shellcheck"
else
  fail "06 CLAUDE_HOOKS_SHELL_ENABLED=false skips shellcheck" "code=$CODE ran=$([ -f "$S6/argv.log" ] && echo yes || echo no) out=[$OUT]"
fi

# 07 default enabled when var unset
S7="$SCRATCH/stub-default"
make_stub "$S7" 1 "DEFAULT-ON-MARKER"
run_hook "$S7" CLAUDE_HOOKS_SHELL_ENABLED=
if [ "$CODE" -ne 0 ] && printf '%s' "$OUT" | grep -qF "DEFAULT-ON-MARKER"; then
  pass "07 shell linting defaults to enabled"
else
  fail "07 shell linting defaults to enabled" "code=$CODE out=[$OUT]"
fi

echo "Passed: $TOTAL_PASS Failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
