#!/usr/bin/env bash
# Contract tests for the Antigravity dev-server wiring (hooks.json + agy-hook-adapter.sh): bash tests/agy-dev-server-wiring.test.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS_JSON="$REPO_ROOT/agent-specific/antigravity/hooks.json"
ADAPTER="$REPO_ROOT/agent-specific/antigravity/hooks/agy-hook-adapter.sh"
HOOK="$REPO_ROOT/agent-agnostic/hooks/workflow-dev-server.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(mktemp -d)
SPID=""

cleanup() {
  if [ -n "$SPID" ]; then
    kill -- "-$SPID" 2>/dev/null || true
    kill "$SPID" 2>/dev/null || true
  fi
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

wait_until() {
  local i
  for ((i = 0; i < 100; i++)); do
    "$@" && return 0
    sleep 0.1
  done
  return 1
}

alive() { kill -0 "$1" 2>/dev/null; }
dead() { ! alive "$1"; }
has_file() { [ -f "$1" ]; }

jq_get() {
  python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
for k in sys.argv[2:]:
    d=d[int(k)] if isinstance(d,list) else d[k]
print(d)' "$@" 2>/dev/null
}

echo "== (a) hooks.json wiring =="

if python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$HOOKS_JSON" 2>/dev/null; then
  pass "hooks.json is valid JSON"
else
  fail "hooks.json is valid JSON" "parse failed"
fi

GROUP_DUMP="$(python3 -I -c 'import json,sys
g=json.load(open(sys.argv[1])).get("workflow-dev-server")
if not isinstance(g,dict):
    sys.exit(1)
def walk(o):
    if isinstance(o,dict):
        for k,v in o.items():
            yield k,v
            yield from walk(v)
    elif isinstance(o,list):
        for v in o:
            yield from walk(v)
for ev in ("PreToolUse","PostToolUse"):
    s=json.dumps(g.get(ev,None))
    print(ev, s)' "$HOOKS_JSON" 2>/dev/null)"
GRC=$?
expect_eq "workflow-dev-server group exists" "$GRC" 0

PRE_LINE="$(printf '%s\n' "$GROUP_DUMP" | grep '^PreToolUse ')"
POST_LINE="$(printf '%s\n' "$GROUP_DUMP" | grep '^PostToolUse ')"
CMD_PRE='~/.gemini/config/hooks/agy-hook-adapter.sh ~/.gemini/config/hooks/workflow-dev-server.sh --hook-pre-remove'
CMD_POST='~/.gemini/config/hooks/agy-hook-adapter.sh ~/.gemini/config/hooks/workflow-dev-server.sh'

case "$PRE_LINE" in *'"run_command"'*) pass "PreToolUse matcher run_command" ;; *) fail "PreToolUse matcher run_command" "$PRE_LINE" ;; esac
case "$POST_LINE" in *'"run_command"'*) pass "PostToolUse matcher run_command" ;; *) fail "PostToolUse matcher run_command" "$POST_LINE" ;; esac
case "$PRE_LINE" in *"\"$CMD_PRE\""*) pass "PreToolUse exact command" ;; *) fail "PreToolUse exact command" "$PRE_LINE" ;; esac
case "$POST_LINE" in *"\"$CMD_POST\""*) pass "PostToolUse exact command" ;; *) fail "PostToolUse exact command" "$POST_LINE" ;; esac
case "$POST_LINE" in *--hook-pre-remove*) fail "PostToolUse has no pre-remove flag" "$POST_LINE" ;; *) pass "PostToolUse has no pre-remove flag" ;; esac

echo "== (b) adapter into real hook --hook-pre-remove stops server =="

REPO="$SCRATCH/repo"
WT="$REPO/.workflows/agyfix"
mkdir -p "$REPO"
git init -q -b main "$REPO"
git -C "$REPO" config user.email "agy-wiring@example.com"
git -C "$REPO" config user.name "agy-wiring"
printf 'x\n' >"$REPO/README.md"
git -C "$REPO" add README.md
git -C "$REPO" commit -q -m base
git -C "$REPO" worktree add -q -b feature/agyfix "$WT" >/dev/null 2>&1
mkdir -p "$REPO/.claude"
BASE=$((40000 + RANDOM % 9000))
printf '{"env":{"CLAUDE_DEV_SERVER_CMD":"python3 -m http.server {port} --bind 127.0.0.1","CLAUDE_DEV_SERVER_PORT_BASE":"%s","CLAUDE_DEV_SERVER_PORT_SPAN":"100","CLAUDE_DEV_SERVER_READY_TIMEOUT":"20","CLAUDE_DEV_SERVER_BROWSER":"none"}}\n' "$BASE" >"$REPO/.claude/settings.json"

bash "$HOOK" --start "$WT" --no-open >"$SCRATCH/start.out" 2>"$SCRATCH/start.err" </dev/null
PIDFILE="$WT/.artifacts/dev-server.pid"
if wait_until has_file "$PIDFILE"; then
  read -r SPID <"$PIDFILE"
  pass "fixture server started"
else
  fail "fixture server started" "no pidfile; err=$(cat "$SCRATCH/start.err")"
fi

if [ -n "$SPID" ]; then
  PAYLOAD="$(printf '{"toolCall":{"name":"run_command","arguments":{"CommandLine":"git worktree remove %s"}}}' "$WT")"
  printf '%s' "$PAYLOAD" | bash "$ADAPTER" "$HOOK" --hook-pre-remove >"$SCRATCH/ad.out" 2>"$SCRATCH/ad.err"
  if wait_until dead "$SPID"; then pass "adapter+pre-remove kills server"; else fail "adapter+pre-remove kills server" "pid $SPID alive; err=$(cat "$SCRATCH/ad.err")"; fi
  if [ ! -e "$PIDFILE" ]; then pass "pidfile removed"; else fail "pidfile removed" "still present"; fi
fi

echo "== (c) adapted payload and forwarded args via recording stub =="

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
