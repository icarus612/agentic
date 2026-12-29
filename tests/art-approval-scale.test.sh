#!/usr/bin/env bash
# Scale test for the art approval guard and recorder: 100,000 new images, limits from the plan's S5-S7.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
HOOKS=$(flat_hooks claude) || exit 1
GUARD="$HOOKS/art-approval-guard.sh"
REC="$HOOKS/art-approval-record.sh"

COUNT=100000
GUARD_LIMIT=30
RECORD_LIMIT=60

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
ELAPSED=0
run_hook() { # <script> <payload>
  local t0 t1
  t0=$(date +%s.%N)
  OUT=$(printf '%s' "$2" | "$1" 2>"$ROOT/err")
  CODE=$?
  t1=$(date +%s.%N)
  ELAPSED=$(python3 -c 'import sys; print(round(float(sys.argv[2]) - float(sys.argv[1]), 1))' "$t0" "$t1")
  ERR=$(head -c 4000 "$ROOT/err")
}

under() { # <label> <seconds> <limit>
  if python3 -c 'import sys; sys.exit(0 if float(sys.argv[1]) < float(sys.argv[2]) else 1)' "$2" "$3"; then
    pass "$1 in ${2}s (limit ${3}s)"
  else
    fail "$1" "took ${2}s, limit ${3}s"
  fi
}

bash_payload() { # <cwd> <command>
  python3 -c '
import json, sys
print(json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": sys.argv[1], "tool_input": {"command": sys.argv[2]}}))' "$@"
}

echo "cores: $(nproc)"
echo "files: $COUNT"

d="$ROOT/repo"
git init -q --bare -b main "$d.git"
git clone -q "$d.git" "$d" 2>/dev/null
git -C "$d" checkout -q -b main 2>/dev/null
echo text >"$d/note.txt"
git -C "$d" add note.txt
git -C "$d" commit -qm base
git -C "$d" push -q origin main 2>/dev/null
git -C "$d" checkout -q -b feature/x

python3 -c '
import os, sys
root, count = sys.argv[1], int(sys.argv[2])
for g in range(count // 1000):
    folder = os.path.join(root, "art", "g%03d" % g)
    os.makedirs(folder)
    for i in range(1000):
        n = g * 1000 + i
        with open(os.path.join(folder, "s%06d.png" % n), "wb") as fh:
            fh.write(b"IMG-%d-" % n + b"x" * 4000)' "$d" "$COUNT"
git -C "$d" add art

run_hook "$GUARD" "$(bash_payload "$d" 'git commit -m x')"
echo "guard commit verdict: ${ELAPSED}s, exit $CODE"
if [ "$CODE" = 2 ] && [[ "$ERR" == *"$COUNT images are blocked"* ]]; then pass "commit verdict blocks all $COUNT"; else fail "commit verdict blocks all $COUNT" "code=$CODE err=[${ERR:0:300}]"; fi
under "guard commit verdict" "$ELAPSED" "$GUARD_LIMIT"

git -C "$d" commit -qm images

run_hook "$GUARD" "$(bash_payload "$d" 'git push origin feature/x')"
echo "guard push verdict: ${ELAPSED}s, exit $CODE"
if [ "$CODE" = 2 ] && [[ "$ERR" == *"$COUNT images are blocked"* ]]; then pass "push verdict blocks all $COUNT"; else fail "push verdict blocks all $COUNT" "code=$CODE err=[${ERR:0:300}]"; fi
under "guard push verdict" "$ELAPSED" "$GUARD_LIMIT"

LIST=$(printf '%s\n' "$ERR" | sed -n 's/.*art-preview\.py --list \([^ ]*\).*/\1/p' | head -n 1)
QUESTION=$(printf '%s\n' "$ERR" | sed -n 's/^\(Approve these [0-9]* images? \[art-ok manifest=[^]]*\]\)$/\1/p' | head -n 1)
same_count=$(wc -l <"$LIST" 2>/dev/null | tr -d ' ')
if [ "$same_count" = "$COUNT" ]; then pass "list holds $COUNT lines"; else fail "list holds $COUNT lines" "lines=[$same_count]"; fi

mkdir -p "$HOME/.claude/projects/p"
python3 -c '
import json, sys
tr, question = sys.argv[1:3]
asked = {"questions": [{"question": question, "options": [{"label": "Approve art"}, {"label": "Reject"}]}]}
with open(tr, "a") as fh:
    fh.write(json.dumps({"type": "assistant", "message": {"role": "assistant", "content": [
        {"type": "tool_use", "id": "toolu_1", "name": "AskUserQuestion", "input": asked}]}}) + "\n")
print(json.dumps({"hook_event_name": "PostToolUse", "tool_name": "AskUserQuestion", "session_id": "sess-1",
                  "tool_use_id": "toolu_1", "tool_input": asked,
                  "tool_response": {"questions": asked["questions"], "answers": {question: "Approve art"}}}))' \
  "$HOME/.claude/projects/p/sess-1.jsonl" "$QUESTION" >"$ROOT/ask.json"

run_hook "$REC" "$(cat "$ROOT/ask.json")"
echo "recorder, $COUNT-line list: ${ELAPSED}s, exit $CODE"
STORED=$(find "$STORE" -name '*.json' | wc -l | tr -d ' ')
if [ "$STORED" = "$COUNT" ]; then pass "recorder stored $COUNT records"; else fail "recorder stored $COUNT records" "stored=$STORED out=[${OUT:0:300}]"; fi
under "recorder on the list" "$ELAPSED" "$RECORD_LIMIT"

run_hook "$GUARD" "$(bash_payload "$d" 'git push origin feature/x')"
echo "guard push verdict after approval: ${ELAPSED}s, exit $CODE"
if [ "$CODE" = 0 ] && [ -z "$ERR" ]; then pass "push passes: every image was approved"; else fail "push passes: every image was approved" "code=$CODE err=[${ERR:0:300}]"; fi
under "guard push verdict after approval" "$ELAPSED" "$GUARD_LIMIT"

echo
echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" = 0 ]
