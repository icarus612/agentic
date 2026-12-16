#!/usr/bin/env bash
# Contract tests for the recorder move allowed by lane-artifact-shell-guard.sh; names no run files: bash tests/lane-artifact-shell-guard-repo-work.test.sh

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
mkdir -p "$HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"

MVA="agent-agnostic/hooks/confirm-record.sh"
MVB="agent-specific/claude/hooks/confirm-record.sh"

mkrepo() {
  local dir="$1"
  mkdir -p "$dir/agent-agnostic/hooks" "$dir/agent-specific/claude/hooks" "$dir/other" "$dir/tests"
  printf '#!/usr/bin/env bash\n' >"$dir/$MVA"
  printf '#!/usr/bin/env bash\ntrue\n' >"$dir/tests/scope-writes.test.sh"
  printf '#!/usr/bin/env bash\ntrue\n' >"$dir/other/plain.sh"
  git -C "$dir" init -q
  git -C "$dir" add .
  git -C "$dir" -c user.name=t -c user.email=t@example.com commit -q -m init
}

R="$SCRATCH/repo"
mkrepo "$R"
SRC="$R/$MVA"
DST="$R/$MVB"

run_claude() {
  python3 -I -c '
import json, sys
cmd, cwd, builder = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
p = {"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": cwd, "tool_input": {"command": cmd}}
if builder:
    p["agent_id"] = "ab0dc0b94f1af8740"
    p["agent_type"] = "builder"
print(json.dumps(p))
' "$1" "$2" "$3" | ${XENV:+env $XENV} "${G:-$GUARD}" >/dev/null 2>"$SCRATCH/last.err"
  [ $? -eq 2 ] && echo deny || echo allow
}

run_agy() {
  python3 -I -c '
import json, sys
cmd, cwd = sys.argv[1], sys.argv[2]
print(json.dumps({"toolCall": {"name": "run_command", "args": {"CommandLine": cmd, "Cwd": cwd}, "id": "t1"},
                  "cwd": cwd, "conversationId": "conv-1"}))
' "$1" "$2" | bash "$ADAPTER" "${G:-$GUARD}" 2>/dev/null |
    python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("decision",""))'
}

record() {
  local label="$1" want="$2" got="$3"
  if [ "$got" = "$want" ]; then
    echo "PASS: $label"; TOTAL_PASS=$((TOTAL_PASS + 1))
  else
    echo "FAIL: $label (got $got want $want)"; TOTAL_FAIL=$((TOTAL_FAIL + 1))
    head -c 300 "$SCRATCH/last.err" 2>/dev/null
  fi
}

expect() {
  local label="$1" want="$2" cmd="$3" cwd="${4:-$R}"
  record "claude main: $label" "$want" "$(run_claude "$cmd" "$cwd" 0)"
  record "agy main: $label" "$want" "$(run_agy "$cmd" "$cwd")"
}

expect_builder() {
  local label="$1" want="$2" cmd="$3" cwd="${4:-$R}"
  record "claude builder: $label" "$want" "$(run_claude "$cmd" "$cwd" 1)"
}

echo "== allowed =="
expect "absolute git mv" allow "git mv $SRC $DST"
expect "git -C with relative paths" allow "git -C $R mv $MVA $MVB" /tmp
expect "relative paths from the checkout cwd" allow "git mv $MVA $MVB"
expect "relative cwd" deny "git mv $MVA $MVB" .
expect_builder "builder, absolute git mv" allow "git mv $SRC $DST"
expect_builder "builder, git -C form" allow "git -C $R mv $MVA $MVB" /tmp

echo "== refused =="
mkrepo "$SCRATCH/rev"
git -C "$SCRATCH/rev" mv "$MVA" "$MVB"
expect "reverse direction" deny "git mv $SCRATCH/rev/$MVB $SCRATCH/rev/$MVA"
mkdir -p "$R/.claude/hooks" "$R/other/hooks"
expect "to .claude/hooks in the same checkout" deny "git mv $SRC $R/.claude/hooks/confirm-record.sh"
expect "to another hooks folder" deny "git mv $SRC $R/other/hooks/confirm-record.sh"
expect "different destination name" deny "git mv $SRC $R/agent-specific/claude/hooks/other.sh"
expect "different source name" deny "git mv $R/agent-agnostic/hooks/other.sh $DST"
expect "force option" deny "git mv -f $SRC $DST"
expect "second command" deny "git mv $SRC $DST && true"
expect "second command after a semicolon" deny "git mv $SRC $DST ; ls"
expect "redirect after the move" deny "git mv $SRC $DST > $R/other/log"
expect "extra operand" deny "git mv $SRC $DST $R/other"
expect "quoted path" deny "git mv '$SRC' $DST"
expect "dollar in a path" deny "git mv \$HOME/$MVA $DST"
expect "tilde in a path" deny "git mv ~/$MVA $DST"
expect "dot-dot in a path" deny "git mv $R/other/../$MVA $DST"
expect "copy instead of move" deny "cp $SRC $DST"
expect "link instead of move" deny "ln -s $SRC $DST"
expect_builder "builder, second command" deny "git mv $SRC $DST && true"
expect_builder "builder, reverse direction" deny "git mv $SCRATCH/rev/$MVB $SCRATCH/rev/$MVA"

echo "== other checkouts and files =="
mkrepo "$SCRATCH/untracked"
git -C "$SCRATCH/untracked" rm -q --cached "$MVA"
expect "untracked source" deny "git mv $SCRATCH/untracked/$MVA $SCRATCH/untracked/$MVB" "$SCRATCH/untracked"

mkrepo "$SCRATCH/both"
printf 'x\n' >"$SCRATCH/both/$MVB"
expect "onto an existing file" deny "git mv $SCRATCH/both/$MVA $SCRATCH/both/$MVB" "$SCRATCH/both"

mkrepo "$SCRATCH/dangling"
ln -s /nonexistent "$SCRATCH/dangling/$MVB"
expect "onto a dangling link" deny "git mv $SCRATCH/dangling/$MVA $SCRATCH/dangling/$MVB" "$SCRATCH/dangling"

mkrepo "$SCRATCH/linksrc"
rm "$SCRATCH/linksrc/$MVA"
ln -s ../../other/plain.sh "$SCRATCH/linksrc/$MVA"
git -C "$SCRATCH/linksrc" add -A agent-agnostic
expect "link source" deny "git mv $SCRATCH/linksrc/$MVA $SCRATCH/linksrc/$MVB" "$SCRATCH/linksrc"

mkrepo "$SCRATCH/linkdir"
ln -s "$SCRATCH/linkdir/agent-agnostic" "$SCRATCH/linkdir/alias"
expect "source through a linked folder inside the checkout" deny "git mv $SCRATCH/linkdir/alias/hooks/confirm-record.sh $SCRATCH/linkdir/$MVB" "$SCRATCH/linkdir"
ln -s "$SCRATCH/linkdir/agent-specific/claude" "$SCRATCH/linkdir/alias2"
expect "destination through a linked folder inside the checkout" deny "git mv $SCRATCH/linkdir/$MVA $SCRATCH/linkdir/alias2/hooks/confirm-record.sh " "$SCRATCH/linkdir"

mkrepo "$SCRATCH/leave"
mkrepo "$SCRATCH/elsewhere"
rm -rf "$SCRATCH/leave/agent-specific/claude"
ln -s "$SCRATCH/elsewhere/agent-specific/claude" "$SCRATCH/leave/agent-specific/claude"
expect "destination through a linked folder that leaves the checkout" deny "git mv $SCRATCH/leave/$MVA $SCRATCH/leave/$MVB" "$SCRATCH/leave"

mkrepo "$SCRATCH/nested"
git -C "$SCRATCH/nested/agent-specific/claude" init -q
expect "destination folder is its own checkout" deny "git mv $SCRATCH/nested/$MVA $SCRATCH/nested/$MVB" "$SCRATCH/nested"

mkrepo "$SCRATCH/otherbase"
expect "git -C names another checkout" deny "git -C $SCRATCH/otherbase mv $SRC $DST" /tmp

mkdir -p "$SCRATCH/plain/agent-agnostic/hooks" "$SCRATCH/plain/agent-specific/claude/hooks"
printf 'x\n' >"$SCRATCH/plain/$MVA"
expect "not inside any checkout" deny "git mv $SCRATCH/plain/$MVA $SCRATCH/plain/$MVB" "$SCRATCH/plain"

mkrepo "$SCRATCH/d\$lar"
expect "literal dollar in the checkout path" deny "git mv $SCRATCH/d\$lar/$MVA $SCRATCH/d\$lar/$MVB" "$SCRATCH/d\$lar"
mkdir -p "$SCRATCH/w"
mkrepo "$SCRATCH/w/~co"
expect "literal tilde in the folder" deny "git -C ~co mv $MVA $MVB" "$SCRATCH/w"

echo "== installed hook folders =="
mkrepo "$HOME/.claude"
mkrepo "$SCRATCH/gemini-real"
ln -s "$SCRATCH/gemini-real" "$HOME/.gemini"
expect "checkout under ~/.claude" deny "git mv $HOME/.claude/$MVA $HOME/.claude/$MVB"
expect "checkout under ~/.gemini through a link" deny "git mv $HOME/.gemini/$MVA $HOME/.gemini/$MVB"
expect "checkout reached by its real path behind ~/.gemini" deny "git mv $SCRATCH/gemini-real/$MVA $SCRATCH/gemini-real/$MVB"

echo "== errors refuse =="
raw_code() {
  python3 -I -c '
import json, sys
p = {"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": sys.argv[2], "tool_input": {"command": eval(sys.argv[1])}}
print(json.dumps(p))
' "$1" "$R" | ${XENV:+env $XENV} "${G:-$GUARD}" >/dev/null 2>&1
  echo $?
}
BADDIR="$SCRATCH/bad"
mkrepo "$BADDIR$(printf '\377')"
record "broken unicode in a path" 2 "$(raw_code "'git mv $BADDIR' + chr(0xdcff) + '/$MVA $BADDIR' + chr(0xdcff) + '/$MVB'")"
record "NUL in a path" 2 "$(raw_code "'git mv $SRC ' + chr(0) + '$DST'")"

mkrepo "$SCRATCH/chain"
python3 -I -c '
import os, sys
root = sys.argv[1]
os.rename(root + "/agent-agnostic", root + "/c1200")
for i in range(1200):
    os.symlink("c%d" % (i + 1), root + "/c%d" % i) if i else os.symlink("c1", root + "/c0")
os.symlink("c0", root + "/agent-agnostic")
' "$SCRATCH/chain" 2>/dev/null
record "source behind a 1200-link chain" 2 "$(raw_code "'git mv $SCRATCH/chain/$MVA $SCRATCH/chain/$MVB'")"

BIN="$SCRATCH/bin"
mkdir -p "$BIN"
ln -s "$(command -v cat)" "$BIN/cat"
ln -s "$(python3 -I -c 'import sys; print(sys.executable)')" "$BIN/python3"
nogit() {
  python3 -I -c '
import json, sys
print(json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": sys.argv[2], "tool_input": {"command": sys.argv[1]}}))
' "git mv $SRC $DST" "$R" | env PATH="$BIN" /bin/bash "${G:-$GUARD}" >/dev/null 2>&1
  echo $?
}
record "git missing" 2 "$(nogit)"

echo "== long and huge commands =="
LONG=$(python3 -I -c 'print("./" * 2100, end="")')
expect "valid move over 4096 characters" deny "git mv $LONG$MVA $MVB" "$R"
start=$(date +%s%N)
huge_code=$(raw_code "'git mv $SRC $DST ' + 'x' * 1048576")
elapsed=$(( ($(date +%s%N) - start) / 1000000 ))
record "move followed by one megabyte is refused" 2 "$huge_code"
[ "$elapsed" -lt 5000 ] && record "one megabyte answered in ${elapsed} ms" ok ok || record "one megabyte answered in ${elapsed} ms" ok slow

echo "== no repo-chosen program runs =="
mkrepo "$SCRATCH/fsm"
printf '#!/usr/bin/env bash\ntouch "$0.ran"\nexit 0\n' >"$SCRATCH/fsm.sh"
chmod +x "$SCRATCH/fsm.sh"
git -C "$SCRATCH/fsm" config core.fsmonitor "$SCRATCH/fsm.sh"
git -C "$SCRATCH/fsm" status >/dev/null 2>&1
if [ -e "$SCRATCH/fsm.sh.ran" ]; then record "control: plain git status runs the repo program" ok ok; else record "control: plain git status runs the repo program" ok none; fi
rm -f "$SCRATCH/fsm.sh.ran"
expect "move in a repo that names a watcher program" allow "git mv $SCRATCH/fsm/$MVA $SCRATCH/fsm/$MVB" "$SCRATCH/fsm"
if [ -e "$SCRATCH/fsm.sh.ran" ]; then record "repo-named program stayed unrun" ok ran; else record "repo-named program stayed unrun" ok ok; fi

mkrepo "$SCRATCH/usr"
printf '[core]\n\tfsmonitor = %s\n' "$SCRATCH/usr.sh" >"$HOME/.gitconfig"
printf '#!/usr/bin/env bash\ntouch "$0.ran"\nexit 0\n' >"$SCRATCH/usr.sh"
chmod +x "$SCRATCH/usr.sh"
git -C "$SCRATCH/usr" status >/dev/null 2>&1
if [ -e "$SCRATCH/usr.sh.ran" ]; then record "control: plain git status runs the user-config program" ok ok; else record "control: plain git status runs the user-config program" ok none; fi
rm -f "$SCRATCH/usr.sh.ran"
expect "move with a program named in the user git settings" allow "git mv $SCRATCH/usr/$MVA $SCRATCH/usr/$MVB" "$SCRATCH/usr"
if [ -e "$SCRATCH/usr.sh.ran" ]; then record "user-named program stayed unrun" ok ran; else record "user-named program stayed unrun" ok ok; fi
rm -f "$HOME/.gitconfig"

record "inherited GIT_DIR is ignored" allow "$(XENV="GIT_DIR=$SCRATCH/nowhere" run_claude "git mv $SRC $DST" "$R" 0)"

echo "== ordinary bwrap commands answer as before =="
OLD="$SCRATCH/old-guard.sh"
git -C "$REPO_ROOT" show ff8f36f:agent-agnostic/hooks/lane-artifact-shell-guard.sh >"$OLD" 2>/dev/null && chmod +x "$OLD"
for c in "bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --unshare-all bash $R/tests/scope-writes.test.sh" \
         "bwrap --bind / / bash $R/other/plain.sh" \
         "bwrap --ro-bind / / ls /" \
         "bwrap --ro-bind / / bash /x/missing.sh"; do
  record "same answer as the old guard: ${c:0:60}" "$(G="$OLD" run_claude "$c" "$R" 0)" "$(run_claude "$c" "$R" 0)"
done

echo "== each check is needed: a guard copy without it wrongly allows =="
mutant() {
  local name="$1" shift_args=("${@:2}") out="$SCRATCH/mut-$1.sh"
  python3 -I -c '
import sys
src, out = sys.argv[1], sys.argv[2]
pairs = sys.argv[3:]
s = open(src).read()
for old, new in zip(pairs[0::2], pairs[1::2]):
    if s.count(old) != 1:
        sys.exit("pattern not unique: " + old)
    s = s.replace(old, new)
open(out, "w").write(s)
' "$GUARD" "$out" "${shift_args[@]}" || { record "mutant $name builds" ok no; return 1; }
  chmod +x "$out"
  MUT="$out"
}

must_allow() {
  local label="$1" cmd="$2" cwd="${3:-$R}"
  record "without the check, wrongly allowed: $label" allow "$(G="$MUT" run_claude "$cmd" "$cwd" 0)"
}

mutant length 'len(text) > MOVE_LIMIT or ' '' && must_allow "length limit" "git mv $LONG$MVA $MVB" "$R"
mutant dotdot ' or ".." in text' '' && must_allow "dot-dot" "git mv $R/other/../$MVA $DST"
mutant shape 'len(words) == 4 and' 'len(words) >= 4 and' && must_allow "shape: second command" "git mv $SRC $DST && true"
mutant charset 'MOVE_PATH.fullmatch(p)' 'True' && must_allow "path characters: dollar" "git mv $SCRATCH/d\$lar/$MVA $SCRATCH/d\$lar/$MVB" "$SCRATCH/d\$lar"
mutant charset2 'MOVE_PATH.fullmatch(p)' 'True' && must_allow "path characters: tilde" "git -C ~co mv $MVA $MVB" "$SCRATCH/w"
mutant exists 'os.path.lexists(dst_abs)' 'False' && must_allow "existing destination" "git mv $SCRATCH/both/$MVA $SCRATCH/both/$MVB" "$SCRATCH/both"
mutant exists2 'os.path.lexists(dst_abs)' 'False' && must_allow "dangling-link destination" "git mv $SCRATCH/dangling/$MVA $SCRATCH/dangling/$MVB" "$SCRATCH/dangling"
mutant srcreal 'src_real != src_abs or ' '' && must_allow "source through a linked folder" "git mv $SCRATCH/linkdir/alias/hooks/confirm-record.sh $SCRATCH/linkdir/$MVB" "$SCRATCH/linkdir"
mutant dstreal ' or dst_dir != posixpath.dirname(dst_abs)' '' && must_allow "destination through a linked folder" "git mv $SCRATCH/linkdir/$MVA $SCRATCH/linkdir/alias2/hooks/confirm-record.sh" "$SCRATCH/linkdir"
mutant relpair 'posixpath.relpath(src_real, top) != MOVE_FROM or posixpath.relpath(dst_real, top) != MOVE_TO' 'False' && {
  must_allow "exact pair: reverse direction" "git mv $SCRATCH/rev/$MVB $SCRATCH/rev/$MVA" "$SCRATCH/rev"
  must_allow "exact pair: other destination" "git mv $SRC $R/other/hooks/confirm-record.sh"
}
mutant nested 'for folder_real in (dst_dir, base_real):' 'for folder_real in (base_real,):' && must_allow "nested destination checkout" "git mv $SCRATCH/nested/$MVA $SCRATCH/nested/$MVB" "$SCRATCH/nested"
mutant basetop 'for folder_real in (dst_dir, base_real):' 'for folder_real in (dst_dir,):' && must_allow "-C names another checkout" "git -C $SCRATCH/otherbase mv $SRC $DST" /tmp
mutant tracked 'git_out(top, "ls-files", "--error-unmatch", "--", posixpath.relpath(src_real, top)) is None' 'False' && must_allow "untracked source" "git mv $SCRATCH/untracked/$MVA $SCRATCH/untracked/$MVB" "$SCRATCH/untracked"
mutant homeclaude 'if move_within(top, root):' 'if False:' && must_allow "checkout under ~/.claude" "git mv $HOME/.claude/$MVA $HOME/.claude/$MVB" "$HOME/.claude"
mutant homelink 'for root in (home + "/" + sub, os.path.realpath(home + "/" + sub)):' 'for root in (home + "/" + sub,):' && must_allow "checkout behind a ~/.gemini link" "git mv $SCRATCH/gemini-real/$MVA $SCRATCH/gemini-real/$MVB" "$SCRATCH/gemini-real"
mutant excepts 'except Exception:
        mv_paths = None' 'except ZeroDivisionError:
        mv_paths = None' && {
  record "without the catch, git missing is not refused" ok "$(G="$MUT" nogit | sed 's/^2$/refused/;s/^[01]$/ok/')"
}
mutant excepts2 'except Exception:
        mv_paths = None' 'except ZeroDivisionError:
        mv_paths = None' 'MOVE_PATH.fullmatch(p)' 'True' && {
  record "without the catch and the character check, a NUL is not refused" ok "$(G="$MUT" raw_code "'git mv $SRC ' + chr(0) + '$DST'" | sed 's/^2$/refused/;s/^[01]$/ok/')"
  record "without the catch and the character check, broken unicode is not refused" ok "$(G="$MUT" raw_code "'git mv $BADDIR' + chr(0xdcff) + '/$MVA $BADDIR' + chr(0xdcff) + '/$MVB'" | sed 's/^2$/refused/;s/^[01]$/ok/')"
}
mutant gitenv 'if not k.startswith("GIT_")' 'if True' && record "without dropping GIT_ variables, the move is wrongly refused" deny "$(XENV="GIT_DIR=$SCRATCH/nowhere" G="$MUT" run_claude "git mv $SRC $DST" "$R" 0)"

mutant readlimit 'len(cmd) > READ_LIMIT or ' '' && {
  start=$(date +%s%N)
  G="$MUT" raw_code "'git mv $SRC $DST ' + 'x' * 1048576" >/dev/null
  slow_ms=$(( ($(date +%s%N) - start) / 1000000 ))
  [ "$slow_ms" -ge 5000 ] && got=slow || got=fast
  record "without the read limit, one megabyte takes 5 s or more (${slow_ms} ms)" slow "$got"
}

echo
echo "Passed: $TOTAL_PASS  Failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
