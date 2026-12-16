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

echo "== safe output =="

export XDG_CACHE_HOME="$SCRATCH/xdg-cache"
mkdir -p "$XDG_CACHE_HOME"
IN="$SCRATCH/safe-in.bin"
OUT="$SCRATCH/safe-out.bin"
ERR="$SCRATCH/safe-err.bin"

DENY_STUB="$SCRATCH/deny-stub.sh"
printf '#!/usr/bin/env bash\necho "stub says no" >&2\nexit 2\n' >"$DENY_STUB"
BADBYTES_STUB="$SCRATCH/badbytes-stub.sh"
printf '#!/usr/bin/env bash\nprintf "\\xff\\xfe \\xed\\xa0\\x80 \\\\ud800\\n" >&2\nprintf "\\xff\\xed\\xa0\\x80"\nexit "${STUB_RC:-2}"\n' >"$BADBYTES_STUB"
BADJSON_STUB="$SCRATCH/badjson-stub.sh"
printf '#!/usr/bin/env bash\nprintf "{\\"decision\\":\\"deny\\",\\"reason\\":\\"\\xff\\xed\\xa0\\x80\\"}"\nexit 0\n' >"$BADJSON_STUB"
PWD_STUB="$SCRATCH/pwd-stub.sh"
printf '#!/usr/bin/env bash\npwd -P >"$STUB_OUT.pwd"\ncat >"$STUB_OUT.in"\n' >"$PWD_STUB"
chmod +x "$DENY_STUB" "$BADBYTES_STUB" "$BADJSON_STUB" "$PWD_STUB"

SAFE_PY='import json,sys
b=open(sys.argv[1],"rb").read()
t=b.decode("ascii")
lines=[l for l in t.split("\n") if l]
assert len(lines)==1 and t.count("\n")<=1, "not exactly one line"
d=json.loads(lines[0])
assert isinstance(d,dict), "not an object"
assert "Traceback" not in t
print(d.get("decision",""))'

run_in() { bash "$ADAPTER" "$@" <"$IN" >"$OUT" 2>"$ERR"; }
safe_dec() { python3 -I -c "$SAFE_PY" "$OUT" 2>/dev/null || echo "NOT-SAFE"; }
expect_safe() {
  local got
  got=$(safe_dec)
  if [ "$got" = "NOT-SAFE" ]; then fail "$1" "output is not one ASCII JSON line: $(head -c 200 "$OUT")"; else pass "$1"; fi
}
expect_dec() {
  local got
  got=$(safe_dec)
  expect_eq "$1" "$got" "$2"
}
pre() { printf '{"hookEventName":"PreToolUse",%s}' "$1"; }

printf '%s' "$(pre '"toolCall":{"name":"run_command","args":{"CommandLine":"echo \ud800"}}')" >"$IN"
run_in "$DENY_STUB"
expect_dec "lone surrogate in command with deny guard: deny" "deny"

printf '%s' "$(pre '"toolCall":{"name":"write_file","args":{"Path":"/tmp/x\ud800y","Content":"c"}}')" >"$IN"
run_in "$DENY_STUB"
expect_dec "lone surrogate in path with deny guard: deny" "deny"

printf '%s' "$(pre '"conversationId":"c\ud800","toolCall":{"name":"run_command","args":{"CommandLine":"ls"}}')" >"$IN"
run_in "$DENY_STUB"
expect_dec "lone surrogate in conversation id with deny guard: deny" "deny"

printf '{"hookEventName":"PreToolUse","toolCall":{"name":"run_command","args":{"CommandLine":"echo \xff\xfe\x80 end"}}}' >"$IN"
run_in "$DENY_STUB"
expect_dec "invalid utf-8 bytes in stdin with deny guard: deny" "deny"

printf '{"hookEventName":"PreToolUse","conversationId":"c\xff","toolCall":{"name":"write_file","args":{"Path":"/tmp/\xc3\x28"}}}' >"$IN"
run_in "$DENY_STUB"
expect_dec "invalid utf-8 bytes in id and path with deny guard: deny" "deny"

printf '%s' "$(pre '"toolCall":{"name":"run_command","args":{"CommandLine":"ls"}}')" >"$IN"
run_in "$BADBYTES_STUB"
expect_safe "guard printing invalid utf-8 and surrogate bytes with exit 2: valid json"
expect_dec "guard printing invalid bytes with exit 2: deny" "deny"
STUB_RC=1 run_in "$BADBYTES_STUB"
expect_safe "guard printing invalid bytes with exit 1: valid json"
expect_dec "guard printing invalid bytes with exit 1: ask" "ask"
run_in "$BADJSON_STUB"
expect_safe "guard printing json with invalid bytes: valid json"

: >"$IN"
run_in "$DENY_STUB"
expect_safe "empty stdin: one valid json line"

printf '{"hookEventName":"PreToolUse","toolCall":{"name":"run_command","args":{"CommandLine":"a\0b"}}}' >"$IN"
run_in "$DENY_STUB"
expect_safe "NUL byte in stdin: one valid json line"

python3 -I -c 'import sys
sys.stdout.write("{\"hookEventName\":\"PreToolUse\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"" + "a"*5000000 + "\"}}}")' >"$IN"
run_in "$DENY_STUB"
expect_safe "5 MB command with deny guard: one valid json line"
run_in "$STUB"
expect_safe "5 MB command with silent guard: one valid json line"

printf '%s' "$(pre '"toolCall":{"name":"run_command","args":{"CommandLine":"ls"}}')" >"$IN"
run_in "$STUB"
expect_dec "silent guard exit 0 on PreToolUse: allow" "allow"

printf '%s' "$(pre '"cwd":123,"toolCall":{"name":"run_command","args":{"CommandLine":"ls"}}')" >"$IN"
run_in "$DENY_STUB"
expect_safe "numeric cwd with deny guard: one valid json line"
case "$(safe_dec)" in deny|ask) pass "numeric cwd with deny guard: deny or ask" ;; *) fail "numeric cwd with deny guard: deny or ask" "got [$(safe_dec)]" ;; esac
if grep -q Traceback "$OUT"; then fail "numeric cwd: no traceback on stdout" "found"; else pass "numeric cwd: no traceback on stdout"; fi

printf 'not json at all but mentions toolCall here' >"$IN"
run_in "$STUB"
expect_dec "unparseable stdin mentioning toolCall: ask" "ask"
printf '<<< PreToolUse >>>' >"$IN"
run_in "$STUB"
expect_dec "unparseable stdin mentioning PreToolUse: ask" "ask"
printf '[1,2,3]' >"$IN"
run_in "$STUB"
expect_safe "json array on stdin: one valid json line"

printf '%s' "$(pre '"toolCall":{"name":"run_command","args":{"CommandLine":"ls"}}')" >"$IN"
run_in "$SCRATCH/no-such-guard.sh"
expect_dec "missing guard on PreToolUse: allow" "allow"
printf '#!/usr/bin/env bash\nexit 1\n' >"$SCRATCH/exit1.sh"
chmod +x "$SCRATCH/exit1.sh"
run_in "$SCRATCH/exit1.sh"
expect_dec "guard exit 1: ask" "ask"
printf '#!/usr/bin/env bash\necho "{\\"hookSpecificOutput\\":{\\"permissionDecision\\":\\"deny\\",\\"permissionDecisionReason\\":\\"hso\\"}}"\n' >"$SCRATCH/hso.sh"
chmod +x "$SCRATCH/hso.sh"
run_in "$SCRATCH/hso.sh"
expect_dec "hookSpecificOutput.permissionDecision deny honoured" "deny"

echo "== surrogates and unicode forwarded to the guard =="

rm -f "$STUB_OUT.in"
printf '%s' "$(pre '"toolCall":{"name":"run_command","args":{"CommandLine":"echo \ud800"}}')" >"$IN"
run_in "$STUB"
expect_eq "guard receives lone surrogate as a json escape in valid utf-8 text" "$(python3 -I -c 'import json,sys
b=open(sys.argv[1],"rb").read()
b.decode("utf-8")
assert b"\\ud800" in b
print(json.loads(b)["tool_input"]["command"]=="echo \ud800")' "$STUB_OUT.in" 2>/dev/null)" "True"

rm -f "$STUB_OUT.in"
printf '%s' "$(pre '"toolCall":{"name":"run_command","args":{"CommandLine":"echo é✓"}}')" >"$IN"
run_in "$STUB"
expect_eq "guard receives valid utf-8 text kept as is" "$(python3 -I -c 'import sys
b=open(sys.argv[1],"rb").read()
print("echo é✓".encode("utf-8") in b)' "$STUB_OUT.in" 2>/dev/null)" "True"

echo "== effective cwd from Cwd argument =="

CWD_A="$SCRATCH/cwd-a"
CWD_B="$SCRATCH/cwd-b"
mkdir -p "$CWD_A/sub" "$CWD_B"

rm -f "$STUB_OUT.in" "$STUB_OUT.pwd"
printf '%s' "$(pre "\"cwd\":\"$CWD_A\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"ls\",\"Cwd\":\"$CWD_B\"}}")" >"$IN"
run_in "$PWD_STUB"
expect_eq "absolute Cwd arg replaces translated cwd" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["cwd"])' "$STUB_OUT.in" 2>/dev/null)" "$CWD_B"
expect_eq "absolute Cwd arg is the guard process cwd" "$(cat "$STUB_OUT.pwd" 2>/dev/null)" "$CWD_B"

rm -f "$STUB_OUT.in" "$STUB_OUT.pwd"
printf '%s' "$(pre "\"cwd\":\"$CWD_A\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"ls\",\"Cwd\":\"sub\"}}")" >"$IN"
run_in "$PWD_STUB"
expect_eq "relative Cwd arg resolved against payload cwd" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["cwd"])' "$STUB_OUT.in" 2>/dev/null)" "$CWD_A/sub"
expect_eq "relative Cwd arg is the guard process cwd" "$(cat "$STUB_OUT.pwd" 2>/dev/null)" "$CWD_A/sub"

rm -f "$STUB_OUT.in" "$STUB_OUT.pwd"
printf '%s' "$(pre "\"cwd\":\"$CWD_A\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"ls\",\"Cwd\":\"\"}}")" >"$IN"
run_in "$PWD_STUB"
expect_eq "empty Cwd arg keeps payload cwd" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["cwd"])' "$STUB_OUT.in" 2>/dev/null)" "$CWD_A"

rm -f "$STUB_OUT.in" "$STUB_OUT.pwd"
printf '%s' "$(pre "\"cwd\":\"$CWD_A\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"ls\",\"Cwd\":7}}")" >"$IN"
run_in "$PWD_STUB"
expect_eq "non-string Cwd arg keeps payload cwd" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["cwd"])' "$STUB_OUT.in" 2>/dev/null)" "$CWD_A"

echo "---"
echo "passed: $TOTAL_PASS failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
