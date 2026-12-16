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

mv_of() { echo "git mv $1/$MVA $1/$MVB"; }

R="$SCRATCH/repo"
mkrepo "$R"
MV=$(mv_of "$R")

run_claude() {
  python3 -I -c '
import json, sys
cmd, cwd, builder = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
p = {"hook_event_name": "PreToolUse", "tool_name": "Bash", "tool_input": {"command": cmd}}
if cwd != "-":
    p["cwd"] = cwd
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

echo "== allowed: the one spelling =="
expect "absolute git mv" allow "$MV"
expect "cwd in a subfolder of the checkout" allow "$MV" "$R/other"
expect_builder "builder, own checkout" allow "$MV"

echo "== refused: any other spelling =="
expect "git -C with a doubled space" deny "git -C  mv $MVA $MVB"
expect "git -C with relative paths" deny "git -C $R mv $MVA $MVB"
expect "relative paths" deny "git mv $MVA $MVB"
expect "doubled space after git" deny "git  mv $R/$MVA $R/$MVB"
expect "doubled space after mv" deny "git mv  $R/$MVA $R/$MVB"
expect "doubled space between paths" deny "git mv $R/$MVA  $R/$MVB"
expect "tab between words" deny "$(printf 'git\tmv %s/%s %s/%s' "$R" "$MVA" "$R" "$MVB")"
expect "leading space" deny " $MV"
expect "trailing space" deny "$MV "
expect "trailing newline" deny "$MV
"
expect "second command" deny "$MV && true"
expect "second command after a semicolon" deny "$MV ; ls"
expect "redirect after the move" deny "$MV > $R/other/log"
expect "extra operand" deny "$MV $R/other"
expect "force option" deny "git mv -f $R/$MVA $R/$MVB"
expect "quoted path" deny "git mv '$R/$MVA' $R/$MVB"
expect "dollar in a path" deny "git mv \$HOME/$MVA $R/$MVB"
expect "tilde in a path" deny "git mv ~/$MVA $R/$MVB"
expect "dot-dot in a path" deny "git mv $R/other/../$MVA $R/$MVB"
expect "dot segment in a path" deny "git mv $R/./$MVA $R/./$MVB"
expect "doubled slash in a path" deny "git mv $R//$MVA $R//$MVB"
expect "copy instead of move" deny "cp $R/$MVA $R/$MVB"
expect "link instead of move" deny "ln -s $R/$MVA $R/$MVB"
expect "reverse direction" deny "git mv $R/$MVB $R/$MVA"
expect "to .claude/hooks" deny "git mv $R/$MVA $R/.claude/hooks/confirm-record.sh"
expect "to another hooks folder" deny "git mv $R/$MVA $R/other/hooks/confirm-record.sh"
expect "different destination name" deny "git mv $R/$MVA $R/agent-specific/claude/hooks/other.sh"
expect "different source name" deny "git mv $R/agent-agnostic/hooks/other.sh $R/$MVB"
expect "installed hooks as destination" deny "git mv $R/$MVA $HOME/.claude/hooks/confirm-record.sh"
expect "installed hooks as source" deny "git mv $HOME/.claude/hooks/confirm-record.sh $R/$MVB"
expect_builder "builder, second command" deny "$MV && true"
expect_builder "builder, doubled space" deny "git  mv $R/$MVA $R/$MVB"

echo "== other checkouts and files =="
mkrepo "$SCRATCH/otherbase"
expect "cwd in another checkout" deny "$MV" "$SCRATCH/otherbase"
expect "cwd outside every checkout" deny "$MV" /tmp
expect "no cwd at all" deny "$MV" -
expect "two different checkouts in one command" deny "git mv $R/$MVA $SCRATCH/otherbase/$MVB"

mkrepo "$SCRATCH/untracked"
git -C "$SCRATCH/untracked" rm -q --cached "$MVA"
expect "untracked source" deny "$(mv_of "$SCRATCH/untracked")" "$SCRATCH/untracked"

mkrepo "$SCRATCH/both"
printf 'x\n' >"$SCRATCH/both/$MVB"
expect "onto an existing file" deny "$(mv_of "$SCRATCH/both")" "$SCRATCH/both"

mkrepo "$SCRATCH/dangling"
ln -s /nonexistent "$SCRATCH/dangling/$MVB"
expect "onto a dangling link" deny "$(mv_of "$SCRATCH/dangling")" "$SCRATCH/dangling"

mkrepo "$SCRATCH/linksrc"
rm "$SCRATCH/linksrc/$MVA"
ln -s ../../other/plain.sh "$SCRATCH/linksrc/$MVA"
git -C "$SCRATCH/linksrc" add -A agent-agnostic
expect "link source" deny "$(mv_of "$SCRATCH/linksrc")" "$SCRATCH/linksrc"

mkrepo "$SCRATCH/linkdst"
rm -rf "$SCRATCH/linkdst/agent-specific/claude"
mkdir -p "$SCRATCH/linkdst/claude2/hooks"
ln -s ../claude2 "$SCRATCH/linkdst/agent-specific/claude"
expect "destination folder is a link inside the checkout" deny "$(mv_of "$SCRATCH/linkdst")" "$SCRATCH/linkdst"

mkrepo "$SCRATCH/leave"
mkrepo "$SCRATCH/elsewhere"
rm -rf "$SCRATCH/leave/agent-specific/claude"
ln -s "$SCRATCH/elsewhere/agent-specific/claude" "$SCRATCH/leave/agent-specific/claude"
expect "destination folder is a link leaving the checkout" deny "$(mv_of "$SCRATCH/leave")" "$SCRATCH/leave"

mkrepo "$SCRATCH/linksrcdir"
mv "$SCRATCH/linksrcdir/agent-agnostic" "$SCRATCH/linksrcdir/real-agnostic"
ln -s real-agnostic "$SCRATCH/linksrcdir/agent-agnostic"
expect "source folder is a link" deny "$(mv_of "$SCRATCH/linksrcdir")" "$SCRATCH/linksrcdir"

mkrepo "$SCRATCH/nested"
git -C "$SCRATCH/nested/agent-specific/claude" init -q
expect "destination folder is its own checkout" deny "$(mv_of "$SCRATCH/nested")" "$SCRATCH/nested"

mkrepo "$SCRATCH/sub"
mkdir -p "$SCRATCH/sub/inner/agent-agnostic/hooks" "$SCRATCH/sub/inner/agent-specific/claude/hooks"
cp "$SCRATCH/sub/$MVA" "$SCRATCH/sub/inner/$MVA"
git -C "$SCRATCH/sub" add inner
expect "the pair sits in a subfolder of a checkout" deny "$(mv_of "$SCRATCH/sub/inner")" "$SCRATCH/sub/inner"

mkdir -p "$SCRATCH/plain/agent-agnostic/hooks" "$SCRATCH/plain/agent-specific/claude/hooks"
printf 'x\n' >"$SCRATCH/plain/$MVA"
expect "not inside any checkout" deny "$(mv_of "$SCRATCH/plain")" "$SCRATCH/plain"

mkrepo "$SCRATCH/d\$lar"
expect "literal dollar in the checkout path" deny "$(mv_of "$SCRATCH/d\$lar")" "$SCRATCH/d\$lar"

mkrepo "$SCRATCH/chain"
python3 -I -c '
import os, sys
root = sys.argv[1]
os.rename(root + "/agent-agnostic", root + "/c1200")
os.symlink("c1", root + "/c0")
for i in range(1, 1200):
    os.symlink("c%d" % (i + 1), root + "/c%d" % i)
os.symlink("c0", root + "/agent-agnostic")
' "$SCRATCH/chain" 2>/dev/null

DEEP="$SCRATCH/deep"
for _ in $(seq 1 16); do DEEP="$DEEP/$(printf 'd%.0s' $(seq 1 240))"; done
mkdir -p "$DEEP" 2>/dev/null
mkrepo "$DEEP" 2>/dev/null

echo "== installed hook folders =="
mkrepo "$HOME/.claude"
mkrepo "$SCRATCH/gemini-real"
ln -s "$SCRATCH/gemini-real" "$HOME/.gemini"
expect "checkout under ~/.claude" deny "$(mv_of "$HOME/.claude")" "$HOME/.claude"
expect "checkout behind a ~/.gemini link" deny "$(mv_of "$SCRATCH/gemini-real")" "$SCRATCH/gemini-real"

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
BADMV="'git mv $BADDIR' + chr(0xdcff) + '/$MVA $BADDIR' + chr(0xdcff) + '/$MVB'"
record "broken unicode in a path" 2 "$(raw_code "$BADMV")"
record "NUL in a path" 2 "$(raw_code "'git mv $R/' + chr(0) + '$MVA $R/$MVB'")"
record "source behind a 1200-link chain" 2 "$(raw_code "'$(mv_of "$SCRATCH/chain")'")"

BIN="$SCRATCH/bin"
mkdir -p "$BIN"
ln -s "$(command -v cat)" "$BIN/cat"
ln -s "$(python3 -I -c 'import sys; print(sys.executable)')" "$BIN/python3"
nogit() {
  python3 -I -c '
import json, sys
print(json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": sys.argv[2], "tool_input": {"command": sys.argv[1]}}))
' "$MV" "$R" | env PATH="$BIN" /bin/bash "${G:-$GUARD}" >/dev/null 2>&1
  echo $?
}
record "git missing" 2 "$(nogit)"

echo "== long and huge commands =="
if [ -d "$DEEP/agent-agnostic" ]; then
  expect "valid move in a checkout whose command is over 4096 characters" deny "$(mv_of "$DEEP")" "$DEEP"
else
  echo "FAIL: deep checkout could not be built"; TOTAL_FAIL=$((TOTAL_FAIL + 1))
fi
start=$(date +%s%N)
huge_code=$(raw_code "'$MV ' + 'x' * 1048576")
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
expect "move in a repo that names a watcher program" allow "$(mv_of "$SCRATCH/fsm")" "$SCRATCH/fsm"
if [ -e "$SCRATCH/fsm.sh.ran" ]; then record "repo-named program stayed unrun" ok ran; else record "repo-named program stayed unrun" ok ok; fi

mkrepo "$SCRATCH/usr"
printf '[core]\n\tfsmonitor = %s\n' "$SCRATCH/usr.sh" >"$HOME/.gitconfig"
printf '#!/usr/bin/env bash\ntouch "$0.ran"\nexit 0\n' >"$SCRATCH/usr.sh"
chmod +x "$SCRATCH/usr.sh"
git -C "$SCRATCH/usr" status >/dev/null 2>&1
if [ -e "$SCRATCH/usr.sh.ran" ]; then record "control: plain git status runs the user-config program" ok ok; else record "control: plain git status runs the user-config program" ok none; fi
rm -f "$SCRATCH/usr.sh.ran"
expect "move with a program named in the user git settings" allow "$(mv_of "$SCRATCH/usr")" "$SCRATCH/usr"
if [ -e "$SCRATCH/usr.sh.ran" ]; then record "user-named program stayed unrun" ok ran; else record "user-named program stayed unrun" ok ok; fi
rm -f "$HOME/.gitconfig"

record "inherited GIT_DIR is ignored" allow "$(XENV="GIT_DIR=$SCRATCH/nowhere" run_claude "$MV" "$R" 0)"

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

mutant length 'if len(text) > MOVE_LIMIT:
        return None
' '' && must_allow "length limit" "$(mv_of "$DEEP")" "$DEEP"
mutant shape 'm = MOVE_RE.fullmatch(text)' 'm = MOVE_RE.match(text)' && {
  must_allow "text after the move" "$MV && true"
  must_allow "extra operand" "$MV $R/other"
  must_allow "trailing newline" "$MV
"
}
mutant space1 'r"git mv (/' 'r"git +mv +(/' && {
  must_allow "doubled space after git" "git  mv $R/$MVA $R/$MVB"
  must_allow "doubled space after mv" "git mv  $R/$MVA $R/$MVB"
}
mutant space2 ' (/[A-Za-z0-9_./-]*)/" + re.escape(MOVE_TO)' ' +(/[A-Za-z0-9_./-]*)/" + re.escape(MOVE_TO)' && must_allow "doubled space between paths" "git mv $R/$MVA  $R/$MVB"
mutant tab 'r"git mv (/' 'r"git[ \t]mv (/' && must_allow "tab between words" "$(printf 'git\tmv %s/%s %s/%s' "$R" "$MVA" "$R" "$MVB")"
mutant sametop 'm.group(1) != m.group(2)' 'False' && must_allow "two different checkouts" "git mv $R/$MVA $SCRATCH/otherbase/$MVB"
mutant charset '[A-Za-z0-9_./-]*)/" + re.escape(MOVE_FROM)' '[^ ]*)/" + re.escape(MOVE_FROM)' '[A-Za-z0-9_./-]*)/" + re.escape(MOVE_TO)' '[^ ]*)/" + re.escape(MOVE_TO)' && must_allow "dollar in the checkout path" "$(mv_of "$SCRATCH/d\$lar")" "$SCRATCH/d\$lar"
mutant exists 'os.path.lexists(dst_abs) or ' '' && {
  must_allow "existing destination" "$(mv_of "$SCRATCH/both")" "$SCRATCH/both"
  must_allow "dangling-link destination" "$(mv_of "$SCRATCH/dangling")" "$SCRATCH/dangling"
}
mutant srcreal ' or os.path.realpath(src_abs) != src_abs' '' && must_allow "link source" "$(mv_of "$SCRATCH/linksrc")" "$SCRATCH/linksrc"
mutant dstreal 'os.path.realpath(dst_dir) != dst_dir or ' '' && must_allow "destination folder is a link inside the checkout" "$(mv_of "$SCRATCH/linkdst")" "$SCRATCH/linkdst"
mutant top2 'for folder in (dst_dir, os.path.realpath(vcwd)):' 'for folder in (os.path.realpath(vcwd),):' && must_allow "nested destination checkout" "$(mv_of "$SCRATCH/nested")" "$SCRATCH/nested"
mutant top3 'for folder in (dst_dir, os.path.realpath(vcwd)):' 'for folder in (dst_dir,):' && must_allow "cwd in another checkout" "$MV" "$SCRATCH/otherbase"
mutant tracked 'git_out(top, "ls-files", "--error-unmatch", "--", MOVE_FROM) is None' 'False' && must_allow "untracked source" "$(mv_of "$SCRATCH/untracked")" "$SCRATCH/untracked"
mutant homeclaude 'if move_within(top, root):' 'if False:' && must_allow "checkout under ~/.claude" "$(mv_of "$HOME/.claude")" "$HOME/.claude"
mutant homelink 'for root in (home + "/" + sub, os.path.realpath(home + "/" + sub)):' 'for root in (home + "/" + sub,):' && must_allow "checkout behind a ~/.gemini link" "$(mv_of "$SCRATCH/gemini-real")" "$SCRATCH/gemini-real"
mutant excepts 'except Exception:
        mv_paths = None' 'except ZeroDivisionError:
        mv_paths = None' && record "without the catch, git missing is not refused" ok "$(G="$MUT" nogit | sed 's/^2$/refused/;s/^[01]$/ok/')"
mutant excepts2 'except Exception:
        mv_paths = None' 'except ZeroDivisionError:
        mv_paths = None' '[A-Za-z0-9_./-]*)/" + re.escape(MOVE_FROM)' '[^ ]*)/" + re.escape(MOVE_FROM)' '[A-Za-z0-9_./-]*)/" + re.escape(MOVE_TO)' '[^ ]*)/" + re.escape(MOVE_TO)' && {
  record "without the catch and the character check, broken unicode is not refused" ok "$(G="$MUT" raw_code "$BADMV" | sed 's/^2$/refused/;s/^[01]$/ok/')"
}
mutant gitenv 'if not k.startswith("GIT_")' 'if True' && record "without dropping GIT_ variables, the move is wrongly refused" deny "$(XENV="GIT_DIR=$SCRATCH/nowhere" G="$MUT" run_claude "$MV" "$R" 0)"
mutant readlimit 'len(cmd) > READ_LIMIT or ' '' && {
  start=$(date +%s%N)
  G="$MUT" raw_code "'$MV ' + 'x' * 1048576" >/dev/null
  slow_ms=$(( ($(date +%s%N) - start) / 1000000 ))
  [ "$slow_ms" -ge 5000 ] && got=slow || got=fast
  record "without the read limit, one megabyte takes 5 s or more (${slow_ms} ms)" slow "$got"
}

echo
echo "Passed: $TOTAL_PASS  Failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
