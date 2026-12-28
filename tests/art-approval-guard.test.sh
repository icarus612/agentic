#!/usr/bin/env bash
# Contract tests for the art approval recorder and guard (agent-specific/claude/hooks), on real temporary git repos.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
HOOKS=$(flat_hooks claude) || exit 1
GUARD="$HOOKS/art-approval-guard.sh"
REC="$HOOKS/art-approval-record.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT" "$HOOKS"' EXIT
export HOME="$ROOT/home"
mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR CLAUDE_BASE_BRANCH
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
STORE="$HOME/.claude/art-""approvals"
export XDG_CACHE_HOME="$ROOT/cache"

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

OUT=""
ERR=""
CODE=0
run_hook() { # <script> <payload>
  OUT=$(printf '%s' "$2" | "$1" 2>"$ROOT/err")
  CODE=$?
  ERR=$(cat "$ROOT/err")
}

bash_payload() { # <cwd> <command> [agent]
  python3 -c '
import json, sys
p = {"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": sys.argv[1], "tool_input": {"command": sys.argv[2]}}
if len(sys.argv) > 3:
    p.update(agent_id="a1", agent_type=sys.argv[3])
print(json.dumps(p))' "$@"
}

blocks() { # <label> <cwd> <command> <needle> [agent]
  run_hook "$GUARD" "$(bash_payload "$2" "$3" ${5:+"$5"})"
  local listed=""
  local lp
  lp=$(list_path)
  [ -n "$lp" ] && [ -f "$lp" ] && listed=$(cat "$lp")
  if [ "$CODE" = 2 ] && [[ "$ERR"$'\n'"$listed" == *"$4"* ]]; then pass "$1"; else fail "$1" "code=$CODE err=[$ERR]"; fi
}

passes() { # <label> <cwd> <command> [agent]
  run_hook "$GUARD" "$(bash_payload "$2" "$3" ${4:+"$4"})"
  if [ "$CODE" = 0 ] && [ -z "$ERR" ]; then pass "$1"; else fail "$1" "code=$CODE err=[$ERR]"; fi
}

list_path() { printf '%s\n' "$ERR" | sed -n 's/.*art-preview\.py --list \([^ ]*\).*/\1/p' | head -n 1; }
printed_sha() { printf '%s\n' "$ERR" | sed -n 's/.*sha256=\([0-9a-f]\{64\}\)\].*/\1/p' | head -n 1; }

same() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want=[$3] got=[$2]"; fi; }

N=0
# new_repo: prints a clone on branch feature/x, origin/main holding art/old.png, art/pair.png and note.txt
new_repo() {
  local d
  d=$(mktemp -d -p "$ROOT")
  git init -q --bare -b main "$d/origin.git"
  git clone -q "$d/origin.git" "$d/work" 2>/dev/null
  (
    cd "$d/work" || exit 1
    git checkout -q -b main 2>/dev/null
    mkdir art
    printf 'OLD' >art/old.png
    printf 'PAIR' >art/pair.png
    echo text >note.txt
    git add art note.txt
    git commit -qm base
    git push -q origin main 2>/dev/null
    git checkout -q -b feature/x
  )
  printf '%s' "$d/work"
}

commit() { git -C "$1" commit -qm "${2:-work}"; }
art() { N=$((N + 1)); printf 'IMG-%s' "$N" >"$1"; }
stored() { find "$STORE" -name '*.json' 2>/dev/null | wc -l | tr -d ' '; }

# ask_payload <overrides-json> <question> <answer> [<question> <answer>]...; also writes the transcript
ASK=0
ask_payload() {
  ASK=$((ASK + 1))
  mkdir -p "$HOME/.claude/projects/p"
  python3 -c '
import json, sys
tr, use_id, ov = sys.argv[1:4]
qa = list(zip(sys.argv[4::2], sys.argv[5::2]))
ov = json.loads(ov)
asked = {"questions": [{"question": q, "options": [{"label": "Approve art"}, {"label": "Reject"}]} for q, _ in qa]}
if ov.pop("prefilled", False):
    asked["answers"] = dict(qa)
if not ov.pop("unlogged", False):
    with open(tr, "a") as fh:
        fh.write(json.dumps({"type": "assistant", "message": {"role": "assistant", "content": [
            {"type": "tool_use", "id": use_id, "name": "AskUserQuestion", "input": asked}]}}) + "\n")
p = {"hook_event_name": "PostToolUse", "tool_name": "AskUserQuestion", "session_id": "sess-1", "tool_use_id": use_id,
     "tool_input": asked, "tool_response": {"questions": asked["questions"], "answers": dict(qa)}}
p.update(ov)
print(json.dumps(p))' "$HOME/.claude/projects/p/sess-1.jsonl" "toolu_$ASK" "$@"
}

record() { run_hook "$REC" "$1"; }
approve() { # <path>...
  local joined
  joined=$(IFS=,; printf '%s' "$*")
  ASK=$((ASK + 1))
  record "$(ask_payload '{}' "Approve? [art-ok files=$joined]" "Approve art")"
}

echo "--- commit"
W=$(new_repo)
art "$W/art/new.png"
git -C "$W" add art/new.png
blocks "01 unapproved new png blocks on commit" "$W" 'git commit -m x' "$W/art/new.png"
blocks "01b message asks the list question" "$W" 'git commit -m x' "Approve these 1 images? [art-ok manifest="
blocks "01c message sends a subagent back to its caller" "$W" 'git commit -m x' "Return this list to your caller" coder
blocks "01d git -C from elsewhere" "$ROOT" "git -C $W commit -m x" "new.png"
blocks "01e leading cd" "$ROOT" "cd $W && git commit -m x" "new.png"
blocks "01f bash -c" "$ROOT" "bash -c 'cd $W && git commit -m x'" "new.png"
blocks "01g literal variable for the repo" "$ROOT" "R=$W; git -C \"\$R\" commit -m x" "new.png"
blocks "01h heredoc message" "$W" $'git commit -m "$(cat <<\'EOF\'\nit\'s done\nEOF\n)"' "new.png"
blocks "01i commit -F heredoc" "$W" $'git commit -F - <<\'EOF\'\nit\'s done\nEOF' "new.png"
blocks "01j subdirectory cwd" "$W/art" 'git commit -m x' "new.png"
blocks "01k commit inside a substitution" "$W" 'echo "$(git commit -m x)"' "new.png"
passes "01l another file only, by pathspec" "$W" 'git commit -m x -- note.txt'
approve "$W/art/new.png"
passes "02 approved bytes pass on commit" "$W" 'git commit -m x'
printf 'x' >>"$W/art/new.png"
git -C "$W" add art/new.png
blocks "03 one changed byte after approval blocks" "$W" 'git commit -m x' "new.png"

W=$(new_repo)
art "$W/x.png"
passes "04 untracked png does not matter to a plain commit" "$W" 'git commit --allow-empty -m x'
blocks "05 git add x.png && git commit" "$W" 'git add x.png && git commit -m x' "$W/x.png"
blocks "05b git add -A" "$W" 'git add -A && git commit -m x' "x.png"
blocks "05c git add . on separate lines" "$W" $'git add .\ngit commit -m x' "x.png"
blocks "05d quoted glob" "$W" "git add '*.png' && git commit -m x" "x.png"
blocks "05e find | xargs git add" "$W" 'find . -name "*.png" | xargs git add && git commit -m x' "x.png"
passes "05f git add of another file" "$W" 'git add note.txt && git commit -m x'
passes "05g git add -u leaves untracked out" "$W" 'git add -u && git commit -m x'
blocks "05h image created by the same command" "$W" 'git add later.png && git commit -m x' "not on disk yet"
blocks "05i image overwritten by the same command" "$W" 'cp /tmp/a.png art/old.png && git add art/old.png && git commit -m x' "also writes an image"
blocks "05j image redirected by the same command" "$W" 'printf 1 > art/old.png; git commit -am x' "also writes an image"
approve "$W/x.png"
passes "05k approved bytes pass with add && commit" "$W" 'git add x.png && git commit -m x'

W=$(new_repo)
art "$W/art/old.png"
blocks "06 commit -am picks up a modified png" "$W" 'git commit -am x' "$W/art/old.png"
run_hook "$GUARD" "$(bash_payload "$W" 'git commit -am x')"
NF=$(list_path)
NF="${NF%.txt}.changed.txt"
if [ -f "$NF" ] && grep -qF "show HEAD:art/old.png" "$NF"; then pass "06b notes file names the original"; else fail "06b notes file names the original" "notes=[$NF]"; fi
blocks "06c commit pathspec" "$W" 'git commit -m x art/old.png' "old.png"
blocks "06d commit --all" "$W" 'git commit --all -m x' "old.png"
passes "06e a message that looks like -a does not stage" "$W" 'git commit --allow-empty -m "-a"'
git -C "$W" checkout -q -- art/old.png

for ext in jpg JPEG gif webp bmp ico svg aseprite ase psd tga sprite.json; do
  art "$W/f.$ext"
  git -C "$W" add "f.$ext"
  blocks "07 type $ext" "$W" 'git commit -m x' "f.$ext"
  git -C "$W" rm -qf "f.$ext"
done
echo '{}' >"$W/plain.json"
git -C "$W" add plain.json
passes "08 non-image commit passes" "$W" 'git commit -m x'
passes "08b non-image command passes" "$W" 'ls art'
passes "08c a mention is not a command" "$W" 'echo "git push then git commit"'

W=$(new_repo)
mkdir "$W/my art"
art "$W/my art/a b.png"
git -C "$W" add "my art/a b.png"
blocks "09 path with spaces blocks" "$W" 'git commit -m x' "$W/my art/a b.png"
approve "$W/my art/a b.png"
passes "09b path with spaces passes once approved" "$W" 'git commit -m x'
art "$W/a,b[1].png"
git -C "$W" add "a,b[1].png"
blocks "09c comma and bracket are listed raw" "$W" 'git commit -m x' "Approve these 1 images? [art-ok manifest="
LF=$(list_path)
if [ -f "$LF" ] && grep -qxF "$W/a,b[1].png" "$LF" && ! grep -qF '%2C' "$LF"; then pass "09c2 list file holds the raw path"; else fail "09c2 list file holds the raw path" "list=[$LF]"; fi
approve "$W/a%2Cb[1%5D.png"
passes "09d the encoded path records" "$W" 'git commit -m x'

W=$(new_repo)
art "$W/art/one.png"
git -C "$W" add art/one.png
run_hook "$GUARD" "$(bash_payload "$W" 'git commit -m x')"
LF=$(list_path)
SUM=$(printed_sha)
if [ "$CODE" = 2 ]; then pass "11 one new image blocks"; else fail "11 one new image blocks" "code=$CODE"; fi
same "11b list file holds exactly the path" "$(cat "$LF" 2>/dev/null)" "$W/art/one.png"
same "11c printed sha256 equals the list bytes" "$SUM" "$(sha256sum "$LF" 2>/dev/null | cut -d' ' -f1)"
if [[ "$ERR" == *"python3 ~/.claude/hooks/art-preview.py --list $LF"* ]]; then pass "11d picture command printed"; else fail "11d picture command printed" "err=[$ERR]"; fi
if [[ "$ERR" != *"files="* ]]; then pass "11e no files= tag in the list form"; else fail "11e no files= tag in the list form" "err=[$ERR]"; fi
if [[ "$ERR" == *"manifest="* && "$ERR" == *"sha256=$SUM]"* ]]; then pass "11f question carries manifest and sha256"; else fail "11f question carries manifest and sha256" "err=[$ERR]"; fi
if [[ "$LF" == "$XDG_CACHE_HOME/art-approval-lists/$SUM.txt" ]]; then pass "11g list lives under the cache dir, named by sha256"; else fail "11g list lives under the cache dir, named by sha256" "list=[$LF]"; fi
if [[ "$LF" != "$STORE"* && -z "$(find "$STORE" -name '*.txt' 2>/dev/null)" ]]; then pass "11h list is not under the approvals store"; else fail "11h list is not under the approvals store" "list=[$LF]"; fi

W=$(new_repo)
mkdir "$W/many"
for i in $(seq 1 60); do art "$W/many/$(printf 'i%02d' "$i").png"; done
git -C "$W" add many
run_hook "$GUARD" "$(bash_payload "$W" 'git commit -m x')"
LF=$(list_path)
SUM=$(printed_sha)
if [ "$CODE" = 2 ] && [[ "$ERR" == *"Approve these 60 images? [art-ok manifest="* ]]; then pass "12 sixty new images ask one list question"; else fail "12 sixty new images ask one list question" "code=$CODE"; fi
same "12b list has sixty lines" "$(wc -l <"$LF" 2>/dev/null | tr -d ' ')" "60"
same "12c list is the sorted paths" "$(cat "$LF" 2>/dev/null)" "$(for i in $(seq 1 60); do printf '%s/many/i%02d.png\n' "$W" "$i"; done | sort)"
same "12d printed sha256 equals the list bytes" "$SUM" "$(sha256sum "$LF" 2>/dev/null | cut -d' ' -f1)"
if [[ "$ERR" == *"art-preview.py --list $LF"* ]]; then pass "12e picture command printed"; else fail "12e picture command printed" "err=[$ERR]"; fi
if [[ "$ERR" != *"many/i01.png"* ]]; then pass "12f no image path in the message"; else fail "12f no image path in the message" "err=[$ERR]"; fi

W=$(new_repo)
art "$W/nl"$'\n'"x.png"
git -C "$W" add -A
blocks "13 newline path falls back to the files= tag" "$W" 'git commit -m x' "[art-ok files="

W=$(new_repo)
art "$W/art/fb.png"
git -C "$W" add art/fb.png
SAVED_CACHE=$XDG_CACHE_HOME
printf 'x' >"$ROOT/notadir"
export XDG_CACHE_HOME="$ROOT/notadir"
blocks "14 unwritable list folder falls back to the files= tag" "$W" 'git commit -m x' "[art-ok files="
export XDG_CACHE_HOME=$STORE
blocks "14b list path inside the store falls back to the files= tag" "$W" 'git commit -m x' "[art-ok files="
same "14c nothing written into the store" "$(find "$STORE" -name '*.txt' 2>/dev/null | wc -l | tr -d ' ')" "0"
export XDG_CACHE_HOME=$SAVED_CACHE

echo "--- changed-image notes file"
# mk_changed <count> [extra-new-count]: feature branch whose <count> base images (on origin/main) are all modified and staged
mk_changed() {
  local w i
  w=$(new_repo)
  (
    cd "$w" || exit 1
    git checkout -q main
    for i in $(seq 1 "$1"); do printf 'BASE-%s' "$i" >"art/chg$(printf '%02d' "$i").png"; done
    git add art
    git commit -qm base2
    git push -q origin main 2>/dev/null
    git checkout -q feature/x
    git merge -q --ff-only main
  )
  for i in $(seq 1 "$1"); do art "$w/art/chg$(printf '%02d' "$i").png"; done
  for i in $(seq 1 "${2:-0}"); do art "$w/art/brandnew$i.png"; done
  git -C "$w" add -A art
  printf '%s' "$w"
}

SAVED_CACHE=$XDG_CACHE_HOME
export XDG_CACHE_HOME="$ROOT/cache-notes"
W=$(mk_changed 25 3)
run_hook "$GUARD" "$(bash_payload "$W" 'git commit -m x')"
LF=$(list_path)
NF="${LF%.txt}.changed.txt"
if [ "$CODE" = 2 ]; then pass "15 changed plus new images block"; else fail "15 changed plus new images block" "code=$CODE err=[$ERR]"; fi
if [[ -n "$LF" && "$ERR" == *"$NF"* ]]; then pass "15b message names <list sha>.changed.txt beside the list"; else fail "15b message names <list sha>.changed.txt beside the list" "err=[$ERR]"; fi
if [[ "$ERR" == *"Changed or mismatched images (25): the notes are in $NF"* ]]; then pass "15c message carries the count 25 and the notes path"; else fail "15c message carries the count 25 and the notes path" "err=[$ERR]"; fi
if ! printf '%s\n' "$ERR" | grep -qE 'chg[0-9]+\.png \('; then pass "15d message holds no per-image note lines"; else fail "15d message holds no per-image note lines" "err=[$ERR]"; fi
same "15e notes file has 25 lines" "$(wc -l <"$NF" 2>/dev/null | tr -d ' ')" "25"
BADLINES=$(grep -cvE '^.+ \(.+\)$' "$NF" 2>/dev/null)
same "15f every line is <path> (<reason>)" "$BADLINES" "0"
same "15g one line per changed path, sorted" "$(sed -n 's/ (.*)$//p' "$NF" 2>/dev/null)" "$(for i in $(seq 1 25); do printf '%s/art/chg%02d.png\n' "$W" "$i"; done | sort)"
same "15h new paths absent from the notes" "$(grep -c 'brandnew' "$NF" 2>/dev/null)" "0"
same "15i list file still holds all 28 paths" "$(wc -l <"$LF" 2>/dev/null | tr -d ' ')" "28"
same "15j nothing written into the store" "$(find "$STORE" -name '*.changed.txt' 2>/dev/null | wc -l | tr -d ' ')" "0"

W=$(new_repo)
art "$W/art/only-new.png"
git -C "$W" add art/only-new.png
run_hook "$GUARD" "$(bash_payload "$W" 'git commit -m x')"
LF=$(list_path)
if [ "$CODE" = 2 ] && [ -f "$LF" ]; then pass "16 only-new set blocks with a list"; else fail "16 only-new set blocks with a list" "code=$CODE err=[$ERR]"; fi
same "16b no notes file for that list" "$(find "$(dirname "$LF")" -name "$(basename "${LF%.txt}").changed.txt" 2>/dev/null | wc -l | tr -d ' ')" "0"
if [[ "$ERR" != *"Changed or mismatched"* ]]; then pass "16c no Changed or mismatched line"; else fail "16c no Changed or mismatched line" "err=[$ERR]"; fi

W=$(mk_changed 3)
export XDG_CACHE_HOME="$ROOT/notadir"
blocks "17 unwritable cache with changed images gives the files= message" "$W" 'git commit -m x' "[art-ok files="

export XDG_CACHE_HOME="$ROOT/cache-notes2"
W=$(mk_changed 3)
run_hook "$GUARD" "$(bash_payload "$W" 'git commit -m x')"
NF="$(list_path)"
NF="${NF%.txt}.changed.txt"
rm -f "$NF"
mkdir "$NF"
blocks "17b notes write failure gives the files= message" "$W" 'git commit -m x' "[art-ok files="

export XDG_CACHE_HOME="$ROOT/cache-notes3"
W=$(mk_changed 2)
mkdir -p "$W/nlx"
printf 'BASE' >"$W/nlx/q"$'\n'"r.png"
git -C "$W" add -A nlx
git -C "$W" commit -qm nlbase
git -C "$W" push -q origin feature/x:main 2>/dev/null
printf 'CHANGED' >"$W/nlx/q"$'\n'"r.png"
art "$W/art/chg01.png"
git -C "$W" add -A
blocks "18 newline path among changed images gives the files= message" "$W" 'git commit -m x' "[art-ok files="

export XDG_CACHE_HOME=$STORE
W=$(mk_changed 3)
blocks "19 cache inside the store gives the files= message" "$W" 'git commit -m x' "[art-ok files="
same "19b no notes file inside the store" "$(find "$STORE" -name '*.changed.txt' 2>/dev/null | wc -l | tr -d ' ')" "0"
export XDG_CACHE_HOME=$SAVED_CACHE

echo "--- push and PR"
W=$(new_repo)
art "$W/art/new.png"
printf '#!/bin/sh\ncd "%s" && git add -A && git commit -qm scripted\n' "$W" >"$ROOT/script.sh"
passes "10 a script that commits is not seen at commit time" "$W" "sh $ROOT/script.sh"
sh "$ROOT/script.sh"
blocks "10b a scripted commit is caught at push" "$W" 'git push -u origin feature/x' "$W/art/new.png"
blocks "10c caught at push with no refspec" "$W" 'git push' "new.png"
blocks "10d caught at gh pr create" "$W" 'gh pr create --title t --body b' "new.png"
blocks "10e script and push in one command" "$W" "sh $ROOT/script.sh && git push" "as its own command"
blocks "10f push through an unknown directory" "$ROOT" 'git -C "$NOPE" push' "write the path out in full"
git -C "$W" checkout -q main
blocks "10g the named branch is judged, not HEAD" "$W" 'git push origin feature/x' "new.png"
passes "10h deleting a remote branch passes" "$W" 'git push origin --delete feature/x'
git -C "$W" checkout -q feature/x
approve "$W/art/new.png"
passes "11 approved bytes pass on push" "$W" 'git push -u origin feature/x'
passes "11b approved bytes pass on gh pr create" "$W" 'gh pr create --title t --body b'
printf 'x' >>"$W/art/new.png"
git -C "$W" commit -qam redraw
blocks "11c one changed byte blocks on push" "$W" 'git push' "new.png"
git -C "$W" rm -q art/new.png
commit "$W"
passes "11d dropping the image clears the push" "$W" 'git push'

mkdir "$ROOT/bin"
W=$(new_repo)
art "$W/art/new.png"
git -C "$W" add art/new.png
commit "$W"
OID=$(git -C "$W" rev-parse HEAD)
git -C "$W" checkout -q main
printf '#!/bin/sh\necho %s\n' "'{\"headRefOid\":\"$OID\",\"files\":[{\"path\":\"art/new.png\"}]}'" >"$ROOT/bin/gh"
chmod +x "$ROOT/bin/gh"
OLDPATH=$PATH
PATH="$ROOT/bin:$PATH"
blocks "12 gh pr ready judges the named PR" "$W" 'gh pr ready 7 -R o/r' "new.png"
passes "12b gh pr ready --undo passes" "$W" 'gh pr ready 7 --undo'
passes "12c gh pr view passes" "$W" 'gh pr view 7'
printf '#!/bin/sh\necho %s\n' "'{\"headRefOid\":\"${OID//[0-9]/a}\",\"files\":[{\"path\":\"art/new.png\"}]}'" >"$ROOT/bin/gh"
blocks "12d a PR head that is not local blocks when it has images" "$W" 'gh pr ready 7' "not in this checkout"
printf '#!/bin/sh\necho %s\n' "'{\"headRefOid\":\"${OID//[0-9]/a}\",\"files\":[{\"path\":\"a.txt\"}]}'" >"$ROOT/bin/gh"
passes "12e a PR head that is not local passes without images" "$W" 'gh pr ready 7'
PATH=$OLDPATH

echo "--- numbered redirects"
W=$(new_repo)
WT="$W-wt"
git -C "$W" worktree add -q -b feature/wt "$WT" 2>/dev/null
art "$WT/art/new.png"
git -C "$WT" add art/new.png
MSG='feat(assets): import Starter Village 16 and 32 px packs'
blocks "50 exact miss command in a linked worktree" "$WT" "git commit -m \"$MSG\" 2>&1; echo \"exit \$?\"; git diff --cached --name-only | wc -l" "new.png"
blocks "50b 2>/dev/null" "$WT" "git commit -m \"$MSG\" 2>/dev/null" "new.png"
blocks "50c >/dev/null 2>&1" "$WT" "git commit -m \"$MSG\" >/dev/null 2>&1" "new.png"
blocks "50d 2>&1 into a pipe" "$WT" 'git commit -qm x 2>&1 | tail -3' "new.png"
blocks "50e 2> file" "$WT" "git commit -m x 2> $ROOT/errfile" "new.png"
blocks "50f 1>&2" "$WT" 'git commit -m x 1>&2' "new.png"
blocks "50g git -C from elsewhere with 2>&1" "$ROOT" "git -C $WT commit -m x 2>&1" "new.png"
blocks "50h leading cd with 2>&1" "$ROOT" "cd $WT && git commit -m x 2>&1; echo done" "new.png"
blocks "50i the whole stage is judged when the number matches nothing" "$WT" 'git commit -m x 2 >&1' "new.png"
blocks "50j a pathspec that matches nothing checks the whole stage" "$WT" 'git commit -m x -- 2' "new.png"
passes "50k a real pathspec still narrows with 2>&1" "$WT" 'git commit -m x -- note.txt 2>&1'
W2=$(new_repo)
art "$W2/art/new.png"
git -C "$W2" add art/new.png
blocks "50l exact miss command in a main checkout" "$W2" "git commit -m \"$MSG\" 2>&1; echo \"exit \$?\"" "new.png"
approve "$WT/art/new.png"
passes "50m approved bytes pass with 2>&1" "$WT" "git commit -m \"$MSG\" 2>&1"

W3=$(new_repo)
art "$W3/art/old.png"
echo staged >>"$W3/note.txt"
git -C "$W3" add note.txt
passes "52 control: staged set holds no image" "$W3" 'git commit -m x'
blocks "52a spaced redirect keeps the message 2 and the pathspec" "$W3" 'git commit -m 2 >out art/old.png' "old.png"
blocks "52b quoted message and > out keep the pathspec" "$W3" 'git commit -m "2" > out art/old.png' "old.png"
passes "52c the same redirect without the image path passes" "$W3" 'git commit -m 2 >out'
W4=$(new_repo)
art "$W4/art/new.png"
git -C "$W4" add art/new.png
blocks "52d attached 2>&1 after message 2" "$W4" 'git commit -m 2 2>&1' "new.png"
blocks "52e attached 2>&1 after a message ending in a digit" "$W4" 'git commit -m "v2" 2>&1' "new.png"
blocks "52f digits-only word before a spaced redirect" "$W4" 'git commit -m x 2 >&1' "new.png"
echo t >"$W4/2"
git -C "$W4" add 2
passes "52g a real pathspec named 2 narrows before a spaced redirect" "$W4" 'git commit -m x 2 >&1'

mk_a() {
  local w
  w=$(new_repo)
  mkdir "$w/img2"
  printf 'BASE' >"$w/img2/p.png"
  git -C "$w" add img2
  commit "$w" img2
  printf 'ZZ-A-old' >"$w/art/old.png"
  printf 'ZZ-A-p' >"$w/img2/p.png"
  echo staged >>"$w/note.txt"
  git -C "$w" add note.txt
  printf '%s' "$w"
}
mk_c() {
  local w
  w=$(mk_a)
  printf 'ZZ-C-1' >"$w/a 2>b.png"
  printf 'ZZ-C-2' >"$w/a\"2>b.png"
  printf 'ZZ-C-3' >"$w/a'2>b.png"
  git -C "$w" add -N -- "a 2>b.png" "a\"2>b.png" "a'2>b.png"
  printf '%s' "$w"
}
WA=$(mk_a)
WB=$(new_repo)
printf 'ZZ-B-b' >"$WB/art/b.png"
git -C "$WB" add art/b.png
WC=$(mk_c)
blocks "54 C1 double-quoted pathspec with 2> inside" "$WC" 'git commit -m x "a 2>b.png"' "b.png"
blocks "55 C2 single-quoted pathspec with 2> inside" "$WC" "git commit -m x 'a 2>b.png'" "b.png"
blocks "56 C3 quoted pathspec then a real 2>&1" "$WC" 'git commit -m x "a 2>b.png" 2>&1' "b.png"
blocks "57 C4 ANSI-C quoted pathspec" "$WC" $'git commit -m x $\'a 2>b.png\'' "b.png"
blocks "58 C5 backslash-escaped pathspec" "$WC" 'git commit -m x a\ 2\>b.png' "b.png"
blocks "59 C6 escaped double quote inside double quotes" "$WC" 'git commit -m x "a\"2>b.png"' "b.png"
blocks "60 C7 escaped single quote inside ANSI-C quotes" "$WC" $'git commit -m x $\'a\\\'2>b.png\'' "b.png"
blocks "61 C8 digits glued to a word are not an fd" "$WA" 'git commit -m x img2>&1' "p.png"
blocks "62 C9 digits glued after a closing quote are not an fd" "$WA" 'git commit -m x "img"2>&1' "p.png"
blocks "63a C10 2>&1 before the pathspec" "$WA" 'git commit -m x 2>&1 art/old.png' "old.png"
blocks "63b C10 12>/dev/null" "$WA" 'git commit -m x 12>/dev/null art/old.png' "old.png"
blocks "63c C10 2>>/dev/null" "$WA" 'git commit -m x 2>>/dev/null art/old.png' "old.png"
blocks "63d C10 2>&-" "$WA" 'git commit -m x 2>&- art/old.png' "old.png"
blocks "63e C10 2</dev/null" "$WA" 'git commit -m x 2</dev/null art/old.png' "old.png"
blocks "63f C10 3>&1 4>/dev/null" "$WA" 'git commit -m x 3>&1 4>/dev/null art/old.png' "old.png"
blocks "64 C11 tab before the fd" "$WA" $'git commit -m x\t2>&1 art/old.png' "old.png"
blocks "65 C12 backslash is literal in single quotes" "$WA" $'git commit -m x \'a\\\'2>b.png art/old.png' "b.png"
passes "66 C13 a non-image pathspec after 2>&1 passes" "$WA" 'git commit -m x 2>&1 note.txt'
blocks "67 C14 redirect after -- leaves the whole stage judged" "$WB" 'git commit -m x -- 2>&1' "b.png"
blocks '68a C15 commit inside a substitution with 2>&1' "$WA" 'echo "$(git commit -m x 2>&1 art/old.png)"' "old.png"
blocks '68b C15 commit inside backticks with 2>&1' "$WA" 'echo `git commit -m x 2>&1 art/old.png`' "old.png"
blocks "69 C16 fd right after an open paren" "$WA" '(2>&1 git commit -m x art/old.png)' "old.png"
blocks "70 C17 quoted 2>&1 is a pathspec matching nothing" "$WB" 'git commit -m x "2>&1"' "b.png"
blocks "71 C18 2>&1 then another command" "$WB" 'git commit -m x 2>&1; git status' "b.png"

mk_a2() {
  local w
  w=$(mk_a)
  mkdir "$w/ab2"
  printf 'BASE' >"$w/ab2/p.png"
  git -C "$w" add ab2
  git -C "$w" commit -qm ab2 -- ab2
  printf 'ZZ-A2-p' >"$w/ab2/p.png"
  printf '%s' "$w"
}
mk_c2() {
  local w
  w=$(mk_a2)
  printf 'ZZ-D-1' >"$w/a 2>b.png"
  printf 'ZZ-D-2' >"$w/a\" 2>b.png"
  printf 'ZZ-D-3' >"$w/a\"2>b.png"
  printf 'ZZ-D-4' >"$w/x\"y.png"
  printf 'ZZ-D-5' >"$w/it's.png"
  git -C "$w" add -N -- "a 2>b.png" "a\" 2>b.png" "a\"2>b.png" "x\"y.png" "it's.png"
  printf '%s' "$w"
}
WA2=$(mk_a2)
WC2=$(mk_c2)
blocks "72 R1 adjacent quoted parts join, digit glued" "$WA2" $'git commit -m x "a"\'b\'2>x' "p.png"
blocks "73 R2 adjacent quoted parts join with 2>&1" "$WA2" $'git commit -m x "a"\'b\'2>&1' "p.png"
blocks "74a R3 escaped quote then space in double quotes" "$WC2" 'git commit -m x "a\" 2>b.png"' "b.png"
blocks "74b R3 the same with a trailing 2>&1" "$WC2" 'git commit -m x "a\" 2>b.png" 2>&1' "b.png"
R4CMDS=($'git commit -m x \'x"y.png\'' 'git commit -m x "x\"y.png"' 'git commit -m x x\"y.png')
i=0
for c in "${R4CMDS[@]}"; do
  i=$((i + 1))
  blocks "75$i R4 form $i" "$WC2" "$c" "y.png"
  blocks "75${i}b R4 form $i with trailing 2>&1" "$WC2" "$c 2>&1" "y.png"
done
R5CMDS=($'git commit -m x "it\'s.png"' $'git commit -m x it\\\'s.png' $'git commit -m x \'it\'\\\'\'s.png\'')
i=0
for c in "${R5CMDS[@]}"; do
  i=$((i + 1))
  blocks "76$i R5 form $i" "$WC2" "$c" "s.png"
  blocks "76${i}b R5 form $i with trailing 2>&1" "$WC2" "$c 2>&1" "s.png"
done
blocks "77 R6 dollar double quoted word" "$WC2" 'git commit -m x $"a 2>b.png"' "b.png"
blocks "78 R7 digit glued to an expansion" "$WA2" 'V=img; git commit -m x ${V}2>&1' "p.png"
blocks "79 R8 expansion to 2 then a redirect" "$WB" 'V=2; git commit -m x $V>&1' "b.png"
blocks "80a R9 arithmetic inside the message" "$WA2" 'git commit -m "$((2>1))" art/old.png' "old.png"
blocks "80b R9 spaced arithmetic inside the message" "$WA2" 'git commit -m "$(( 2 > 1 ))" art/old.png' "old.png"
blocks "80c R9 arithmetic as a pathspec" "$WB" 'git commit -m x $((2>1))' "b.png"
blocks "81 R10 double bracket test then commit" "$WA2" '[[ 2 > 1 ]] && git commit -m x art/old.png' "old.png"
blocks "82a R11 brace group with a trailing redirect" "$WA2" '{ git commit -m x art/old.png; } 2>&1' "old.png"
blocks "82b R11 bang negation with a trailing redirect" "$WA2" '! git commit -m x art/old.png 2>&1' "old.png"
blocks "83 R12 assignment glued to a redirect" "$WA2" 'x=2>f git commit -m x art/old.png' "old.png"
blocks "84a R13 fd after an open brace" "$WA2" '{ 2>&1 git commit -m x art/old.png; }' "old.png"
blocks "84b R13 fd after a bang" "$WA2" '! 2>&1 git commit -m x art/old.png' "old.png"
blocks "85a R14 fd right after a semicolon" "$WA2" 'true;2>&1 git commit -m x art/old.png' "old.png"
blocks "85b R14 fd right after &&" "$WA2" 'true&&2>&1 git commit -m x art/old.png' "old.png"
blocks "85c R14 fd right after a pipe" "$WA2" 'true|2>&1 git commit -m x art/old.png' "old.png"
blocks "86 R15 fd starting the second line" "$WA2" $'echo hi\n2>&1 git commit -m x art/old.png' "old.png"
blocks "87a R16 trailing comment" "$WA2" 'git commit -m x art/old.png # 2>&1' "old.png"
blocks "87b R16 comment line before the commit" "$WA2" $'# 2>&1\ngit commit -m x art/old.png' "old.png"
blocks "87c R16 hash inside a word is no comment" "$WA2" 'git commit -m x art/old.png a#b 2>&1' "old.png"
blocks "88a R17 heredoc body is stdin data" "$WA2" $'git commit -F - art/old.png <<EOF\nmsg 2>b.png\nmsg 2>&1\nEOF' "old.png"
blocks "88b R17 dash heredoc with tab indent" "$WA2" $'git commit -F - art/old.png <<-EOF\n\tmsg 2>b.png\n\tmsg 2>&1\n\tEOF' "old.png"
blocks "88c R17 quoted heredoc delimiter" "$WA2" $'git commit -F - art/old.png <<\'EOF\'\nmsg 2>b.png\nmsg 2>&1\nEOF' "old.png"
blocks "89a R18 bash heredoc runs the commit" "$WA2" $'bash <<EOF\ngit commit -m x art/old.png 2>&1\nEOF' "old.png"
blocks "89b R18 sh quoted heredoc runs the commit" "$WA2" $'sh <<\'EOF\'\ngit commit -m x art/old.png 2>&1\nEOF' "old.png"
blocks "90a R19 unterminated single quote fails closed" "$WA2" $'echo \'oops; git commit -m x art/old.png 2>&1' "old.png"
blocks "90b R19 trailing backslash fails closed" "$WA2" $'git commit -m x art/old.png 2>&1 \\' "old.png"
blocks "91a R20 redirect then fd" "$WA2" 'git commit -m x art/old.png >out 2>&1' "old.png"
blocks "91b R20 glued redirects" "$WA2" 'git commit -m x art/old.png >out2>&1' "old.png"
blocks "91c R20 fd then redirect" "$WA2" 'git commit -m x art/old.png 2>&1>out' "old.png"
blocks "91d R20 bare >&2" "$WA2" 'git commit -m x art/old.png >&2' "old.png"
blocks "91e R20 two dup redirects" "$WA2" 'git commit -m x art/old.png 2>&1 1>&2' "old.png"
blocks "92 R21 spaced 2 is a real pathspec" "$WA2" 'git commit -m x art/old.png 2 >&1' "old.png"

W=$(new_repo)
art "$W/art/new.png"
git -C "$W" add art/new.png
git -C "$W" commit -qm img
OID=$(git -C "$W" rev-parse HEAD)
git -C "$W" checkout -q main
GHLOG="$ROOT/gh-args"
printf '#!/bin/sh\necho "$@" >>%s\necho %s\n' "$GHLOG" "'{\"headRefOid\":\"$OID\",\"files\":[{\"path\":\"art/new.png\"}]}'" >"$ROOT/bin/gh"
chmod +x "$ROOT/bin/gh"
PATH="$ROOT/bin:$PATH"
: >"$GHLOG"
blocks "51 gh pr ready 2>&1 judges the branch PR" "$W" 'gh pr ready 2>&1' "new.png"
case "$(cat "$GHLOG")" in
  *"pr view --json"*) pass "51b the PR was viewed with no selector" ;;
  *) fail "51b the PR was viewed with no selector" "log=[$(cat "$GHLOG")]" ;;
esac
: >"$GHLOG"
blocks "53 gh pr ready 7 >/dev/null judges PR 7" "$W" 'gh pr ready 7 >/dev/null' "new.png"
GHSEEN=$(cat "$GHLOG")
if [[ "$GHSEEN" != *"pr view --json"* && "$GHSEEN" == *"pr view 7"* ]]; then pass "53b PR 7 was viewed"; else fail "53b PR 7 was viewed" "log=[$GHSEEN]"; fi
PATH=$OLDPATH

echo "--- allowed without approval"
W=$(new_repo)
git -C "$W" rm -q art/pair.png
passes "13 delete passes on commit" "$W" 'git commit -m x'
git -C "$W" mv art/old.png art/moved.png
cp "$W/art/moved.png" "$W/art/copy.png"
git -C "$W" add art/copy.png
passes "14 rename and copy pass on commit" "$W" 'git commit -m x'
commit "$W"
passes "14b delete, rename and copy pass on push" "$W" 'git push'

W=$(new_repo)
art "$W/art/old.png"
git -C "$W" commit -qam redraw
blocks "15 control: the redraw blocks on push" "$W" 'git push' "old.png"
git -C "$W" checkout -q origin/main -- art/old.png
passes "15b restore from base passes on commit" "$W" 'git commit -m restore'
commit "$W" restore
passes "15c restore from base passes on push" "$W" 'git push'

W=$(new_repo)
echo more >>"$W/note.txt"
git -C "$W" commit -qam mine
git -C "$W" checkout -q main
art "$W/art/base.png"
git -C "$W" add art/base.png
commit "$W" "base image"
git -C "$W" push -q origin main 2>/dev/null
git -C "$W" checkout -q feature/x
git -C "$W" merge -q --no-commit --no-ff origin/main >/dev/null 2>&1
passes "16 merge of base with images passes on commit" "$W" 'git commit -m merge'
commit "$W" merge
passes "16b merge of base with images passes on push" "$W" 'git push'
blocks "16c merge and push in one command" "$W" 'git merge other && git push' "as its own command"

echo "--- fails closed"
W=$(new_repo)
art "$W/art/new.png"
git -C "$W" add art/new.png
NOPY="$ROOT/nopy"
mkdir "$NOPY"
for t in bash cat dirname env; do ln -s "$(command -v $t)" "$NOPY/$t"; done
OLDPATH=$PATH
P=$(bash_payload "$W" 'git commit -m x')
PATH=$NOPY
run_hook "$GUARD" "$P"
PATH=$OLDPATH
run_hook_code=$CODE
same "17 no python blocks" "$run_hook_code" 2
rm "$W/.git/objects/$(git -C "$W" rev-parse :art/new.png | sed 's|^..|&/|')"
blocks "17b unreadable image blob blocks" "$W" 'git commit -m x' "could not check"
passes "17c a commit outside any repo is left to git" "$ROOT" 'git commit -m x'
mkdir "$ROOT/plain"
passes "17d an ordinary command outside any repo passes" "$ROOT/plain" 'ls'
P=$(bash_payload "$W" 'ls')
PATH=$NOPY
run_hook "$GUARD" "$P"
PATH=$OLDPATH
same "17e no python lets ls through" "$CODE" 0

echo "--- push when origin/<base> does not resolve"
unresolved_repo() { # <origin-ref-or-empty>: clone whose origin/main is gone
  local w
  w=$(new_repo)
  git -C "$w" branch -dr origin/main >/dev/null
  [ -n "$1" ] && git -C "$w" update-ref "refs/remotes/origin/$1" main
  printf '%s' "$w"
}

W=$(unresolved_repo dev)
echo more >>"$W/note.txt"
git -C "$W" commit -qam text
passes "27 other origin ref: a text-only branch passes on push" "$W" 'git push origin feature/x'
printf 'OLD' >"$W/art/dup.png"
git -C "$W" add art/dup.png
commit "$W"
passes "27e other origin ref: bytes already there pass on push" "$W" 'git push origin feature/x'
art "$W/art/new.png"
git -C "$W" add art/new.png
commit "$W"
blocks "27b other origin ref: a new image blocks on push" "$W" 'git push origin feature/x' "new.png"
blocks "27c other origin ref: a new image blocks on gh pr create" "$W" 'gh pr create --title t --body b' "new.png"
approve "$W/art/new.png"
passes "27d other origin ref: approved bytes pass" "$W" 'git push origin feature/x'

W=$(unresolved_repo "")
echo more >>"$W/note.txt"
git -C "$W" commit -qam text
passes "28 no origin ref: a text-only branch passes on push" "$W" 'git push origin feature/x'
printf 'OLD' >"$W/art/dup.png"
git -C "$W" add art/dup.png
commit "$W"
passes "28d no origin ref: images on local base pass on push" "$W" 'git push origin feature/x'
art "$W/art/new.png"
git -C "$W" add art/new.png
commit "$W"
blocks "28b no origin ref: an image the branch adds blocks" "$W" 'git push origin feature/x' "new.png"
approve "$W/art/new.png"
passes "28c no origin ref: approved bytes pass" "$W" 'git push origin feature/x'

W=$(mktemp -d -p "$ROOT")
git init -q -b main "$W"
mkdir "$W/art"
art "$W/art/first.png"
git -C "$W" add art/first.png
commit "$W" first
blocks "29 first push of the base branch needs approval" "$W" 'git push origin main' "first.png"
approve "$W/art/first.png"
passes "29b first push of the base branch passes once approved" "$W" 'git push origin main'

W=$(new_repo)
art "$W/art/new.png"
git -C "$W" add art/new.png
commit "$W"
git -C "$W" rev-parse --verify -q origin/main >/dev/null 2>&1
OM=$?
git -C "$W" rev-parse --verify -q main >/dev/null 2>&1
LM=$?
git -C "$W" merge-base origin/main HEAD >/dev/null 2>&1
MB=$?
same "30a control: origin/main and local main resolve, merge-base exists" "$OM/$LM/$MB" "0/0/0"
blocks "30 origin/main resolves: a new image still blocks" "$W" 'git push origin feature/x' "new.png"
git -C "$W" rm -q art/new.png
commit "$W"
passes "30b origin/main resolves: dropping it clears the push" "$W" 'git push origin feature/x'

W=$(new_repo)
echo more >>"$W/note.txt"
git -C "$W" commit -qam text
git -C "$W" checkout -q --detach
git -C "$W" rev-parse --verify -q main >/dev/null 2>&1
LM=$?
git -C "$W" rev-parse --verify -q origin/main >/dev/null 2>&1
same "31a control: main and origin/main resolve while detached" "$LM/$?" "0/0"
passes "31 detached HEAD push with no images passes" "$W" 'git push'

D=$(mktemp -d -p "$ROOT")
git init -q --bare -b main "$D/origin.git"
git init -q -b main "$D/seed"
mkdir "$D/seed/art"
printf 'OLD' >"$D/seed/art/old.png"
git -C "$D/seed" add art
commit "$D/seed" seed
git -C "$D/seed" push -q "$D/origin.git" main 2>/dev/null
W="$D/work"
git init -q -b feature/x "$W"
mkdir "$W/art"
printf 'OLD' >"$W/art/same.png"
git -C "$W" add art
commit "$W" mine
git -C "$W" remote add origin "$D/origin.git"
git -C "$W" fetch -q origin 2>/dev/null
git -C "$W" branch -q main origin/main
git -C "$W" merge-base origin/main HEAD >/dev/null 2>&1
MB=$?
git -C "$W" rev-parse --verify -q main >/dev/null 2>&1
MAIN=$?
same "32a control: local main resolves and merge-base exits 1" "$MAIN/$MB" "0/1"
passes "32 unrelated histories: bytes on origin/main pass on push" "$W" 'git push origin feature/x'
art "$W/art/new.png"
git -C "$W" add art/new.png
commit "$W"
blocks "32b unrelated histories: a new image blocks on push" "$W" 'git push origin feature/x' "new.png"

echo "--- recorder"
rm -rf "$STORE"
W=$(new_repo)
art "$W/a.png"
art "$W/b.png"
Q="Ok? [art-ok files=$W/a.png]"
record "$(ask_payload '{"agent_id":"a1"}' "$Q" "Approve art")"
same "18 a subagent payload records nothing" "$(stored)" 0
for answer in "Reject" "approve art" "Approve" "Approve art, but smaller" "Approve art "; do
  record "$(ask_payload '{}' "$Q" "$answer")"
  same "19 answer [$answer] records nothing" "$(stored)" 0
done
ASK=100
record "$(ask_payload '{"prefilled":true}' "$Q" "Approve art")"
same "20 a model-filled answer records nothing" "$(stored)" 0
ASK=200
record "$(ask_payload '{"unlogged":true}' "$Q" "Approve art")"
same "20b a payload with no transcript entry records nothing" "$(stored)" 0
[[ "$OUT" == *"nothing stored"* ]] && pass "20c it says so" || fail "20c it says so" "$OUT"
ASK=300
record "$(ask_payload '{}' "Plain question" "Approve art")"
same "21 an untagged question records nothing" "$(stored)" 0
ASK=400
record "$(ask_payload '{}' "$Q" "Approve art" "Other? [art-ok files=$W/b.png]" "Reject")"
same "22 multi-question call stores only the approved one" "$(stored)" 1
SHA=$(sha256sum "$W/a.png" | cut -d' ' -f1)
python3 -c '
import json, sys
r = json.load(open(sys.argv[1]))
assert r["sha256"] == sys.argv[2] and r["path"] == sys.argv[3] and r["session_id"] == "sess-1"
assert r["tool_use_id"] and r["approved_at"] > 0' "$STORE/$SHA.json" "$SHA" "$W/a.png" \
  && pass "22b record fields" || fail "22b record fields" "$(ls "$STORE")"
ASK=500
record "$(ask_payload '{}' "Both? [art-ok files=$W/b.png,$W/gone.png]" "Approve art")"
same "23 two files, one missing: the real one is stored" "$(stored)" 2
[[ "$OUT" == *"gone.png"* ]] && pass "23b the missing one is named" || fail "23b the missing one is named" "$OUT"
same "23c recorder exits 0" "$CODE" 0

echo "--- end to end: question, picture, approval, pass"
rm -rf "$STORE"
PREVIEW="$REPO_ROOT/agent-agnostic/hooks/art-preview.py"
png() { # <path> <seed>
  python3 -c '
import struct, sys, zlib
def chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
seed = int(sys.argv[2]) % 256
row = b"\x00" + bytes([seed, 40, 90, 255]) * 4
data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 4, 4, 8, 6, 0, 0, 0)) \
    + chunk(b"IDAT", zlib.compress(row * 4)) + chunk(b"IEND", b"")
open(sys.argv[1], "wb").write(data)' "$1" "$2"
}
W=$(new_repo)
mkdir "$W/e2e"
for i in 1 2 3 4 5; do png "$W/e2e/s$i.png" "$i"; done
git -C "$W" add e2e
blocks "40 five new images block" "$W" 'git commit -m x' "Approve these 5 images? [art-ok manifest="
LF=$(list_path)
QUESTION=$(printf '%s\n' "$ERR" | sed -n 's/^\(Approve these 5 images? \[art-ok manifest=[^]]*\]\)$/\1/p' | head -n 1)
PICOUT=$(python3 "$PREVIEW" --list "$LF" --out-dir "$ROOT/pics" 2>/dev/null)
same "40b picture output starts with chat" "$(printf '%s\n' "$PICOUT" | sed -n 1p)" "chat"
PIC=$(printf '%s\n' "$PICOUT" | sed -n 2p)
if [ -n "$PIC" ] && [ -f "$PIC" ] && [ "$(printf '%s\n' "$PICOUT" | wc -l | tr -d ' ')" = 2 ]; then pass "40c the one printed picture exists"; else fail "40c the one printed picture exists" "out=[$PICOUT]"; fi
if [ -n "$QUESTION" ]; then pass "40d printed question found"; else fail "40d printed question found" "err=[$ERR]"; fi
ASK=$((ASK + 1))
record "$(ask_payload '{}' "$QUESTION" "Approve art")"
same "40e recorder stored all five" "$(stored)" 5
passes "41 the same commit passes after the list approval" "$W" 'git commit -m x'
png "$W/e2e/s3.png" 77
git -C "$W" add e2e
blocks "42 one changed image blocks again" "$W" 'git commit -m x' "Approve these 1 images? [art-ok manifest="
LF2=$(list_path)
same "42b the new list holds only the changed image" "$(cat "$LF2" 2>/dev/null)" "$W/e2e/s3.png"

echo "--- store protection"
NAME="art-""approvals"
RECNAME="art-""approval-record"
shell() { # <want> <label> <command>
  run_hook "$GUARD" "$(bash_payload "$W" "$3")"
  same "$2" "$CODE" "$1"
}
shell 2 "24 redirect into the store" "echo {} > ~/.claude/$NAME/x.json"
shell 2 "24b cp into the store" "cp x.json ~/.claude/$NAME/"
shell 2 "24c python one-liner" "python3 -c 'open(\"$STORE/x\",\"w\")'"
shell 2 "24d direct recorder run" "echo '{}' | ~/.claude/hooks/$RECNAME.sh"
printf 'mkdir -p ~/.claude/%s\n' "$NAME" >"$ROOT/forge.sh"
shell 2 "24e script that names the store" "bash $ROOT/forge.sh"
shell 0 "25 ls is allowed" "ls -l ~/.claude/$NAME"
shell 0 "25b cat is allowed" "cat ~/.claude/$NAME/x.json"
shell 0 "25c git add of the recorder is allowed" "git add agent-specific/claude/hooks/$RECNAME.sh"
write_tool() { # <want> <label> <tool> <path>
  run_hook "$GUARD" "$(python3 -c 'import json,sys; print(json.dumps({"tool_name": sys.argv[1], "cwd": "/tmp", "tool_input": {"file_path": sys.argv[2]}}))' "$3" "$4")"
  same "$2" "$CODE" "$1"
}
write_tool 2 "26 Write into the store" Write "$STORE/x.json"
write_tool 2 "26b Edit in the store" Edit "$STORE/x.json"
ln -s "$STORE" "$ROOT/link"
write_tool 2 "26b2 Write through a symlink" Write "$ROOT/link/x.txt"
write_tool 0 "26c control: Write elsewhere" Write "$ROOT/elsewhere.json"

echo
echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
