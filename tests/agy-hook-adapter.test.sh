#!/usr/bin/env bash
# Contract tests for agy-hook-adapter.sh and the Antigravity hooks.json: bash tests/agy-hook-adapter.test.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS_JSON="$REPO_ROOT/agent-specific/antigravity/hooks.json"
ADAPTER="$REPO_ROOT/agent-specific/antigravity/hooks/agy-hook-adapter.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(mktemp -d)

cleanup() {
  rm -rf "$SCRATCH"
}
trap cleanup EXIT

export HOME="$SCRATCH/home"
export XDG_STATE_HOME="$SCRATCH/xdg"
mkdir -p "$HOME" "$XDG_STATE_HOME"

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

expect_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got [$2] want [$3]"; fi
}

echo "== hooks.json parses =="

if python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
sys.exit(1 if "workflow-dev" "-server" in d else 0)' "$HOOKS_JSON" 2>/dev/null; then
  pass "hooks.json is valid JSON without the removed server hook key"
else
  fail "hooks.json is valid JSON without the removed server hook key" "parse failed or key present"
fi

echo "== adapted payload and forwarded args via recording stub =="

WT="$SCRATCH/wt"
mkdir -p "$WT"

STUB="$SCRATCH/stub.sh"
cat >"$STUB" <<'EOF'
#!/usr/bin/env bash
[ "$#" -eq 0 ] && : >"$STUB_OUT.args" || printf '%s\n' "$@" >"$STUB_OUT.args"
cat >"$STUB_OUT.in"
EOF
chmod +x "$STUB"
export STUB_OUT="$SCRATCH/rec"

CMDTXT='pnpm dev --port 5173'
printf '%s' "{\"toolCall\":{\"name\":\"run_command\",\"arguments\":{\"CommandLine\":\"$CMDTXT\",\"Cwd\":\"$WT\"}}}" | bash "$ADAPTER" "$STUB" --flag-one second >/dev/null 2>&1

if [ -f "$STUB_OUT.in" ]; then
  expect_eq "tool_input.command equals CommandLine" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["tool_input"]["command"])' "$STUB_OUT.in" 2>/dev/null)" "$CMDTXT"
  expect_eq "top-level cwd from arguments.Cwd" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("cwd",""))' "$STUB_OUT.in" 2>/dev/null)" "$WT"
  expect_eq "tool_name preserved" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["tool_name"])' "$STUB_OUT.in" 2>/dev/null)" "run_command"
  expect_eq "arguments object preserved" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["arguments"]["CommandLine"])' "$STUB_OUT.in" 2>/dev/null)" "$CMDTXT"
else
  fail "stub received payload" "no stdin recorded"
fi

if [ -f "$STUB_OUT.args" ]; then
  expect_eq "extra args forwarded to hook" "$(tr '\n' ' ' <"$STUB_OUT.args")" "--flag-one second "
else
  fail "stub received args" "no args recorded"
fi

rm -f "$STUB_OUT.in" "$STUB_OUT.args"
printf '%s' '{"toolCall":{"name":"run_command","arguments":{"CommandLine":"ls"}}}' | bash "$ADAPTER" "$STUB" >/dev/null 2>&1
if [ -f "$STUB_OUT.in" ]; then
  expect_eq "no Cwd: command still present" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["tool_input"]["command"])' "$STUB_OUT.in" 2>/dev/null)" "ls"
  expect_eq "no extra args: none forwarded" "$(wc -c <"$STUB_OUT.args" | tr -d ' ')" "0"
else
  fail "no-Cwd payload reaches stub" "no stdin recorded"
fi

echo "---"
echo "passed: $TOTAL_PASS failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
