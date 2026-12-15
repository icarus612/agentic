#!/usr/bin/env bash
# guard-run.test.sh: blind contract test for guard-run.sh and guard-audit.sh (Packet P4).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN="$REPO_ROOT/agent-agnostic/hooks/guard-run.sh"
AUDIT="$REPO_ROOT/agent-agnostic/hooks/guard-audit.sh"

PASS=0
FAIL=0

SCRATCH="$(mktemp -d)"
cleanup() { rm -rf "$SCRATCH"; }
trap cleanup EXIT

export XDG_RUNTIME_DIR="$SCRATCH/xdg"
mkdir -p "$XDG_RUNTIME_DIR"
AUDIT_ROOT="$XDG_RUNTIME_DIR/claude-guard-audit"
GUARDS="$SCRATCH/guards"
mkdir -p "$GUARDS"

ok() { PASS=$((PASS + 1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s%s\n' "$1" "${2:+ ($2)}"; }
check() { # name, condition-exit
  if [ "$2" -eq 0 ]; then ok "$1"; else bad "$1" "${3:-}"; fi
}

mkguard() { # name, body
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$GUARDS/$1"
  chmod +x "$GUARDS/$1"
}

payload() { # session, tool_use_id, command
  printf '{"session_id":"%s","tool_use_id":"%s","tool_name":"Bash","tool_input":{"command":"%s"}}' "$1" "$2" "$3"
}

mkguard ok.sh 'cat >/dev/null; echo hello-out; echo hello-err >&2; exit 0'
mkguard blk.sh 'cat >/dev/null; echo blocked >&2; echo partial-out; exit 2'
mkguard slow.sh 'cat >/dev/null; sleep 5'
mkguard echo-stdin.sh 'cat >"$GUARD_STDIN_OUT"; exit 0'
mkguard args.sh 'cat >/dev/null; printf "%s|" "$@"; exit 0'

OUT="$SCRATCH/out"
ERR="$SCRATCH/err"

echo "case 1: guard exits 0 -> begin/end recorded, audit silent"
payload s1 t1 "echo one" | bash "$RUN" "$GUARDS/ok.sh" >"$OUT" 2>"$ERR"
rc=$?
check "1a exit code 0" "$rc"
grep -qx 'hello-out' "$OUT"; check "1b stdout passthrough" $?
grep -qx 'hello-err' "$ERR"; check "1c stderr passthrough" $?
F1="$AUDIT_ROOT/s1/t1"
[ -f "$F1" ]; check "1d audit file exists" $?
grep -q '^begin ok.sh' "$F1" 2>/dev/null; check "1e begin line recorded" $?
grep -q '^begin ok.sh	echo one' "$F1" 2>/dev/null; check "1f begin line carries command after TAB" $?
grep -q '^end ok.sh 0$' "$F1" 2>/dev/null; check "1g end line with exit 0" $?
payload s1 t1 "echo one" | bash "$AUDIT" >"$OUT" 2>"$ERR"
rc=$?
check "1h audit exit 0" "$rc"
[ ! -s "$OUT" ] && [ ! -s "$ERR" ]; check "1i audit silent" $?

echo "case 2: guard killed by timeout -> begin only, audit exits 2"
payload s2 t2 "sleep-cmd" | timeout 1 bash "$RUN" "$GUARDS/slow.sh" >"$OUT" 2>"$ERR"
rc=$?
check "2a killed by timeout (124)" "$([ "$rc" -eq 124 ] && echo 0 || echo 1)" "rc=$rc"
F2="$AUDIT_ROOT/s2/t2"
grep -q '^begin slow.sh' "$F2" 2>/dev/null; check "2b begin recorded" $?
! grep -q '^end slow.sh' "$F2" 2>/dev/null; check "2c no end recorded" $?
payload s2 t2 "sleep-cmd" | bash "$AUDIT" >"$OUT" 2>"$ERR"
rc=$?
check "2d audit exit 2" "$([ "$rc" -eq 2 ] && echo 0 || echo 1)" "rc=$rc"
grep -q 'GUARD TIMED OUT' "$OUT"; check "2e stdout has GUARD TIMED OUT" $?
grep -q 'slow.sh' "$OUT"; check "2f stdout names guard" $?
grep -q 'sleep-cmd' "$OUT"; check "2g stdout names command" $?
grep -q 'guard failed open' "$OUT"; check "2h stdout says failed open" $?
grep -q '"systemMessage"' "$OUT"; check "2i stdout is systemMessage JSON" $?
if command -v jq >/dev/null 2>&1; then
  jq -e '.systemMessage | type == "string"' "$OUT" >/dev/null 2>&1; check "2j stdout valid JSON" $?
fi
grep -q 'GUARD TIMED OUT' "$ERR" && grep -q 'slow.sh' "$ERR"; check "2k stderr has same sentence" $?
LOG="$AUDIT_ROOT/s2/timeouts.log"
[ -f "$LOG" ] && grep -q 'slow.sh' "$LOG" && grep -q 'sleep-cmd' "$LOG"; check "2l timeouts.log appended" $?

echo "case 3: exit code and streams pass through"
payload s3 t3 "danger" | bash "$RUN" "$GUARDS/blk.sh" >"$OUT" 2>"$ERR"
rc=$?
check "3a exit 2 propagated" "$([ "$rc" -eq 2 ] && echo 0 || echo 1)" "rc=$rc"
[ "$(cat "$ERR")" = "blocked" ]; check "3b stderr unchanged" $?
[ "$(cat "$OUT")" = "partial-out" ]; check "3c stdout unchanged" $?
grep -q '^end blk.sh 2$' "$AUDIT_ROOT/s3/t3" 2>/dev/null; check "3d end line with exit 2" $?
payload s3 t3 "danger" | bash "$AUDIT" >"$OUT" 2>"$ERR"
check "3e audit exit 0 for finished guard" "$?"

echo "case 4: no tool_use_id -> pass-through, nothing audited"
rm -rf "$AUDIT_ROOT"
P4='{"session_id":"s4","tool_name":"Bash","tool_input":{"command":"x y"}}'
printf '%s' "$P4" | GUARD_STDIN_OUT="$SCRATCH/stdin4" bash "$RUN" "$GUARDS/echo-stdin.sh" >"$OUT" 2>"$ERR"
rc=$?
check "4a guard exit code" "$rc"
[ "$(cat "$SCRATCH/stdin4" 2>/dev/null)" = "$P4" ]; check "4b stdin intact" $?
n=0
[ -d "$AUDIT_ROOT" ] && n="$(find "$AUDIT_ROOT" -type f | wc -l)"
[ "$n" -eq 0 ]; check "4c no audit file" $?
printf '%s' "$P4" | bash "$AUDIT" >"$OUT" 2>"$ERR"
rc=$?
check "4d audit exit 0" "$rc"
[ ! -s "$OUT" ] && [ ! -s "$ERR" ]; check "4e audit silent" $?

echo "case 5: stdin intact with tool_use_id, args forwarded"
P5="$(payload s5 t5 "echo five")"
printf '%s' "$P5" | GUARD_STDIN_OUT="$SCRATCH/stdin5" bash "$RUN" "$GUARDS/echo-stdin.sh" >"$OUT" 2>"$ERR"
[ "$(cat "$SCRATCH/stdin5" 2>/dev/null)" = "$P5" ]; check "5a stdin intact" $?
printf '%s' "$P5" | bash "$RUN" "$GUARDS/args.sh" a "b c" >"$OUT" 2>"$ERR"
[ "$(cat "$OUT")" = "a|b c|" ]; check "5b guard args forwarded" $?

echo "case 6: non-executable guard runs via bash"
printf '#!/usr/bin/env bash\ncat >/dev/null\necho viabash\nexit 0\n' >"$GUARDS/noexec.sh"
chmod -x "$GUARDS/noexec.sh"
payload s6 t6 "c" | bash "$RUN" "$GUARDS/noexec.sh" >"$OUT" 2>"$ERR"
rc=$?
check "6a exit 0" "$rc"
grep -qx 'viabash' "$OUT"; check "6b ran" $?

echo "case 7: command summary single-line, truncated to 200"
LONG="$(printf 'x%.0s' $(seq 1 300))"
payload s7 t7 "$LONG" | bash "$RUN" "$GUARDS/ok.sh" >"$OUT" 2>"$ERR"
begin="$(grep '^begin ' "$AUDIT_ROOT/s7/t7" 2>/dev/null)"
summary="$(printf '%s' "$begin" | cut -f2-)"
[ "${#summary}" -gt 0 ] && [ "${#summary}" -le 200 ]; check "7a summary <= 200 chars" $? "len=${#summary}"
[ "$(printf '%s\n' "$begin" | wc -l)" -eq 1 ]; check "7b begin is one line" $?
payload s7b t7b "x" | sed 's/"command":"x"/"file_path":"\/tmp\/some-file.txt"/' | bash "$RUN" "$GUARDS/ok.sh" >"$OUT" 2>"$ERR"
grep -q '/tmp/some-file.txt' "$AUDIT_ROOT/s7b/t7b" 2>/dev/null; check "7c file_path used as summary" $?

echo "case 8: prune old files, keep fresh"
mkdir -p "$AUDIT_ROOT/old-sess" "$AUDIT_ROOT/fresh-sess"
printf 'begin g\tc\nend g 0\n' >"$AUDIT_ROOT/old-sess/oldtool"
printf 'begin g\tc\nend g 0\n' >"$AUDIT_ROOT/fresh-sess/freshtool"
touch -d '3 days ago' "$AUDIT_ROOT/old-sess/oldtool"
payload s8 t8 "c" | bash "$RUN" "$GUARDS/ok.sh" >"$OUT" 2>"$ERR"
[ ! -e "$AUDIT_ROOT/old-sess/oldtool" ]; check "8a old file pruned" $?
[ -e "$AUDIT_ROOT/fresh-sess/freshtool" ]; check "8b fresh file kept" $?
[ -e "$AUDIT_ROOT/s8/t8" ]; check "8c current file kept" $?

echo "case 9: Stop-style audit reports leftover once"
payload s9 t9 "stuck-cmd" | timeout 1 bash "$RUN" "$GUARDS/slow.sh" >/dev/null 2>&1
touch -d '5 minutes ago' "$AUDIT_ROOT/s9/t9"
STOP='{"session_id":"s9","hook_event_name":"Stop"}'
printf '%s' "$STOP" | bash "$AUDIT" >"$OUT" 2>"$ERR"
rc=$?
check "9a first Stop audit exit 2" "$([ "$rc" -eq 2 ] && echo 0 || echo 1)" "rc=$rc"
grep -q 'GUARD TIMED OUT' "$OUT" && grep -q 'slow.sh' "$OUT" && grep -q 'stuck-cmd' "$OUT"; check "9b names guard and command" $?
printf '%s' "$STOP" | bash "$AUDIT" >"$OUT" 2>"$ERR"
rc=$?
check "9c second Stop audit exit 0" "$rc"
[ ! -s "$OUT" ] && [ ! -s "$ERR" ]; check "9d second Stop audit silent" $?
grep -q '^reported slow.sh' "$AUDIT_ROOT/s9/t9" 2>/dev/null; check "9e entry marked reported" $?

echo "case 10: Stop audit with no leftovers, and unknown session"
printf '%s' '{"session_id":"s1"}' | bash "$AUDIT" >"$OUT" 2>"$ERR"
check "10a clean session exit 0" "$?"
printf '%s' '{"session_id":"never-seen"}' | bash "$AUDIT" >"$OUT" 2>"$ERR"
check "10b unknown session exit 0" "$?"

echo "case 11: missing session_id uses nosession dir"
printf '{"tool_use_id":"t11","tool_input":{"command":"c"}}' | bash "$RUN" "$GUARDS/ok.sh" >"$OUT" 2>"$ERR"
[ -f "$AUDIT_ROOT/nosession/t11" ]; check "11a nosession file" $?

echo "case 12: Stop sweep skips a guard still in flight in another agent"
payload s12 t12 "inflight-cmd" | timeout 1 bash "$RUN" "$GUARDS/slow.sh" >/dev/null 2>&1
STOP12='{"session_id":"s12","hook_event_name":"Stop"}'
printf '%s' "$STOP12" | bash "$AUDIT" >"$OUT" 2>"$ERR"
check "12a fresh entry: Stop audit exit 0" "$?"
[ ! -s "$OUT" ] && [ ! -s "$ERR" ]; check "12b fresh entry: Stop audit silent" $?
! grep -q '^reported' "$AUDIT_ROOT/s12/t12"; check "12c fresh entry not marked reported" $?
printf '%s' '{"session_id":"s12","tool_use_id":"t12"}' | bash "$AUDIT" >"$OUT" 2>"$ERR"
rc=$?
check "12d same entry by tool_use_id still reported" "$([ "$rc" -eq 2 ] && echo 0 || echo 1)" "rc=$rc"
payload s12 t12b "late-cmd" | timeout 1 bash "$RUN" "$GUARDS/slow.sh" >/dev/null 2>&1
touch -d '5 minutes ago' "$AUDIT_ROOT/s12/t12b"
printf '%s' "$STOP12" | bash "$AUDIT" >"$OUT" 2>"$ERR"
rc=$?
check "12e aged entry: Stop audit exit 2" "$([ "$rc" -eq 2 ] && echo 0 || echo 1)" "rc=$rc"
grep -q 'late-cmd' "$OUT"; check "12f aged entry named" $?

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
