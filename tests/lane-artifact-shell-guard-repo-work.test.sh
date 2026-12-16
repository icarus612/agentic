#!/usr/bin/env bash
# Contract tests for the two repo-work shapes of lane-artifact-shell-guard.sh: bash tests/lane-artifact-shell-guard-repo-work.test.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GUARD="$REPO_ROOT/agent-agnostic/hooks/lane-artifact-shell-guard.sh"
ADAPTER="$REPO_ROOT/agent-specific/antigravity/hooks/agy-hook-adapter.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(realpath "$(mktemp -d)")
trap 'rm -rf "$SCRATCH"' EXIT

export HOME="$SCRATCH/home"
export XDG_CACHE_HOME="$SCRATCH/cache"
export XDG_STATE_HOME="$SCRATCH/state"
mkdir -p "$HOME/.claude/hooks" "$HOME/.gemini/config/hooks" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"

git_q() { git -C "$R" -c user.name=t -c user.email=t@example.com "$@"; }

R="$SCRATCH/repo"
OUT="$SCRATCH/out"
mkdir -p "$R/agent-agnostic/hooks" "$R/agent-specific/claude/hooks" "$R/untracked/hooks" \
  "$R/linkfile/hooks" "$R/dest2/hooks" "$R/tests" "$R/other" "$OUT/hooks"
git -C "$R" init -q
printf '#!/usr/bin/env bash\n' >"$R/agent-agnostic/hooks/confirm-record.sh"
printf '#!/usr/bin/env bash\n' >"$R/dest2/hooks/confirm-record.sh"
printf '#!/usr/bin/env bash\n' >"$R/agent-agnostic/hooks/other.sh"
printf '#!/usr/bin/env bash\ntrue\n' >"$R/tests/scope-writes.test.sh"
printf '#!/usr/bin/env bash\ntrue\n' >"$R/other/plain.sh"
printf '#!/usr/bin/env bash\n' >"$R/untracked/hooks/confirm-record.sh"
printf '#!/usr/bin/env bash\n' >"$OUT/hooks/confirm-record.sh"
printf '#!/usr/bin/env bash\n' >"$HOME/.claude/hooks/confirm-record.sh"
ln -s "$R/agent-agnostic/hooks/confirm-record.sh" "$R/linkfile/hooks/confirm-record.sh"
ln -s "$OUT" "$R/escape"
ln -s "$R/other/plain.sh" "$R/tests/linked.test.sh"
git_q add agent-agnostic dest2 tests other linkfile
git_q commit -q -m init

run_claude() {
  python3 -I -c '
import json, sys
cmd, cwd, builder = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
p = {"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": cwd, "tool_input": {"command": cmd}}
if builder:
    p["agent_id"] = "ab0dc0b94f1af8740"
    p["agent_type"] = "builder"
print(json.dumps(p))
' "$1" "$2" "$3" | "$GUARD" >/dev/null 2>&1
  [ $? -eq 2 ] && echo deny || echo allow
}

run_agy() {
  python3 -I -c '
import json, sys
cmd, cwd = sys.argv[1], sys.argv[2]
print(json.dumps({"toolCall": {"name": "run_command", "args": {"CommandLine": cmd, "Cwd": cwd}, "id": "t1"},
                  "cwd": cwd, "conversationId": "conv-1"}))
' "$1" "$2" | bash "$ADAPTER" "$GUARD" 2>/dev/null |
    python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("decision",""))'
}

expect() {
  local label="$1" want="$2" cmd="$3" cwd="${4:-$R}" got
  got=$(run_claude "$cmd" "$cwd" 0)
  [ "$got" = "$want" ] && { echo "PASS: claude main: $label"; TOTAL_PASS=$((TOTAL_PASS + 1)); } || { echo "FAIL: claude main: $label (got $got want $want)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }
  got=$(run_agy "$cmd" "$cwd")
  [ "$got" = "$want" ] && { echo "PASS: agy main: $label"; TOTAL_PASS=$((TOTAL_PASS + 1)); } || { echo "FAIL: agy main: $label (got $got want $want)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }
}

expect_builder() {
  local label="$1" want="$2" cmd="$3" cwd="${4:-$R}" got
  got=$(run_claude "$cmd" "$cwd" 1)
  [ "$got" = "$want" ] && { echo "PASS: claude builder: $label"; TOTAL_PASS=$((TOTAL_PASS + 1)); } || { echo "FAIL: claude builder: $label (got $got want $want)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }
}

SRC="$R/agent-agnostic/hooks/confirm-record.sh"
DST="$R/agent-specific/claude/hooks/confirm-record.sh"

echo "== git mv: allowed shapes =="
expect "absolute git mv" allow "git mv $SRC $DST"
expect "git -C with relative paths" allow "git -C $R mv agent-agnostic/hooks/confirm-record.sh agent-specific/claude/hooks/confirm-record.sh" /tmp
expect "relative paths from the checkout cwd" allow "git mv agent-agnostic/hooks/confirm-record.sh agent-specific/claude/hooks/confirm-record.sh"
expect_builder "builder, absolute git mv" allow "git mv $SRC $DST"
expect_builder "builder, git -C form" allow "git -C $R mv agent-agnostic/hooks/confirm-record.sh agent-specific/claude/hooks/confirm-record.sh" /tmp

echo "== git mv: refused shapes =="
expect "from the installed hooks" deny "git mv $HOME/.claude/hooks/confirm-record.sh $DST"
expect "to the installed hooks" deny "git mv $SRC $HOME/.claude/hooks/confirm-record.sh"
expect "to the other installed hooks" deny "git mv $SRC $HOME/.gemini/config/hooks/confirm-record.sh"
expect "onto an existing file" deny "git mv $SRC $R/dest2/hooks/confirm-record.sh"
expect "untracked source" deny "git mv $R/untracked/hooks/confirm-record.sh $DST"
expect "link source" deny "git mv $R/linkfile/hooks/confirm-record.sh $DST"
expect "different destination name" deny "git mv $SRC $R/agent-specific/claude/hooks/other.sh"
expect "different source name" deny "git mv $R/agent-agnostic/hooks/other.sh $DST"
expect "force option" deny "git mv -f $SRC $DST"
expect "second command" deny "git mv $SRC $DST && true"
expect "second command after a semicolon" deny "git mv $SRC $DST ; ls"
expect "destination through a link leaving the checkout" deny "git mv $SRC $R/escape/hooks/confirm-record.sh"
expect "destination in another checkout" deny "git mv $SRC $OUT/hooks/confirm-record.sh"
expect "dollar in a path" deny "git mv \$HOME/x/hooks/confirm-record.sh $DST"
expect "tilde in a path" deny "git mv ~/x/hooks/confirm-record.sh $DST"
expect "dot-dot in a path" deny "git mv $R/other/../agent-agnostic/hooks/confirm-record.sh $DST"
expect "copy instead of move" deny "cp $SRC $DST"
expect "link instead of move" deny "ln -s $SRC $DST"
expect "redirect after the move" deny "git mv $SRC $DST > $R/other/log"
expect "extra operand" deny "git mv $SRC $DST $R/other"
expect "quoted path" deny "git mv '$SRC' $DST"
expect_builder "builder, second command" deny "git mv $SRC $DST && true"
expect_builder "builder, installed hooks" deny "git mv $SRC $HOME/.claude/hooks/confirm-record.sh"

echo "== read-only test command =="
T="$R/tests/scope-writes.test.sh"
FIXED="bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run --setenv TMPDIR /tmp --unshare-all --die-with-parent --new-session bash"
expect "exact command on a tests file" allow "$FIXED $T"
expect_builder "builder, exact command" allow "$FIXED $T"

echo "== other bwrap commands are inspected like bash =="
BIND="bwrap --bind / / bash"
expect "writable mount, clean script" allow "$BIND $R/other/plain.sh"
expect "script that cannot be read" deny "bwrap --bind / / bash /x/missing.sh"
expect "variable path to a script" deny "bwrap --bind / / bash \$R/other/plain.sh"
expect "exact options on a missing script" deny "$FIXED /x/missing.test.sh"
expect_builder "builder naming the binder inside bwrap" deny "bwrap --bind / / bash /x/lane-bind.sh"
expect_builder "builder naming the binder with the exact options" deny "$FIXED /x/lane-bind.sh"
expect_builder "builder, binder after the exact command" deny "$FIXED $T ; bwrap --bind / / bash /x/lane-bind.sh"

echo
echo "Passed: $TOTAL_PASS  Failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
