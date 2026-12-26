#!/usr/bin/env bash
# Contract tests for the art approval recorder: files= form and manifest= list form, under a temp HOME.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
HOOKS=$(flat_hooks claude) || exit 1
REC="$HOOKS/art-approval-record.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT" "$HOOKS"' EXIT
export HOME="$ROOT/home"
mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR CLAUDE_BASE_BRANCH
STORE="$HOME/.claude/art-""approvals"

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

stored() { find "$STORE" -name '*.json' 2>/dev/null | wc -l; }
reset_store() { rm -rf "$STORE"; }
msg() { printf '%s\n%s' "$OUT" "$ERR"; }
sha_of() { sha256sum "$1" | cut -d' ' -f1; }

WORK="$ROOT/work"
mkdir -p "$WORK"
mkimg() { # <path> <seed>
  mkdir -p "$(dirname "$1")"
  printf 'img-bytes-%s' "$2" > "$1"
}

ask_list() { # <overrides> <list-path> <sha> [answer]
  ASK=$((ASK + 1))
  record "$(ask_payload "$1" "Approve? [art-ok manifest=$2 sha256=$3]" "${4:-Approve art}")"
}

check() { # <name> <expected-count> <actual-count>
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected $2 stored, got $3"; fi
}

a="$WORK/a.png"; b="$WORK/b.png"; c="$WORK/c.png"
mkimg "$a" 1; mkimg "$b" 2; mkimg "$c" 3

reset_store
LIST="$WORK/list3.txt"
printf '%s\n%s\n%s\n' "$a" "$b" "$c" > "$LIST"
ask_list '{}' "$LIST" "$(sha_of "$LIST")"
check "list of 3 stores 3 records" 3 "$(stored)"
if msg | grep -Eq '3 file'; then pass "list success reports 3 stored"; else fail "list success reports 3 stored" "$(msg)"; fi
[ "$CODE" = 0 ] && pass "list success exits 0" || fail "list success exits 0" "code $CODE"

reset_store
LIST="$WORK/edited.txt"
printf '%s\n%s\n' "$a" "$b" > "$LIST"
HASH=$(sha_of "$LIST")
printf '%s\n' "$c" >> "$LIST"
ask_list '{}' "$LIST" "$HASH"
check "list edited after question stores nothing" 0 "$(stored)"
if msg | grep -q 'edited.txt'; then pass "edited list message names the list"; else fail "edited list message names the list" "$(msg)"; fi
[ "$CODE" = 0 ] && pass "edited list exits 0" || fail "edited list exits 0" "code $CODE"

reset_store
LIST="$WORK/gone.txt"
printf '%s\n' "$a" > "$LIST"
HASH=$(sha_of "$LIST")
rm -f "$LIST"
ask_list '{}' "$LIST" "$HASH"
check "missing list stores nothing" 0 "$(stored)"
if msg | grep -q 'gone.txt'; then pass "missing list message names the list"; else fail "missing list message names the list" "$(msg)"; fi
[ "$CODE" = 0 ] && pass "missing list exits 0" || fail "missing list exits 0" "code $CODE"

reset_store
LIST="$WORK/mixed.txt"
printf '\n%s\n\nrelative/pic.png\n%s\n%s/nope.png\n\n' "$a" "$b" "$WORK" > "$LIST"
ask_list '{}' "$LIST" "$(sha_of "$LIST")"
check "blank lines skipped, bad lines reported, rest stored" 2 "$(stored)"
if msg | grep -q 'relative/pic.png' && msg | grep -q 'nope.png'; then pass "bad lines named in message"; else fail "bad lines named in message" "$(msg)"; fi

LIST="$WORK/good.txt"
printf '%s\n%s\n%s\n' "$a" "$b" "$c" > "$LIST"
HASH=$(sha_of "$LIST")

reset_store
ask_list '{}' "$LIST" "$HASH" "Reject"
check "wrong answer stores nothing" 0 "$(stored)"

reset_store
ask_list '{"agent_id":"sub-1"}' "$LIST" "$HASH"
check "subagent payload stores nothing" 0 "$(stored)"

reset_store
ask_list '{"prefilled":true}' "$LIST" "$HASH"
check "prefilled answer stores nothing" 0 "$(stored)"

reset_store
ask_list '{"unlogged":true}' "$LIST" "$HASH"
check "unlogged question stores nothing" 0 "$(stored)"

reset_store
ASK=$((ASK + 1))
record "$(ask_payload '{}' "Approve? [art-ok manifest=$LIST sha256=$HASH] [art-ok files=$a]" "Approve art")"
check "manifest plus files tag stores nothing" 0 "$(stored)"

reset_store
ASK=$((ASK + 1))
record "$(ask_payload '{}' "Approve? [art-ok manifest=$LIST sha256=$HASH] [art-ok manifest=$LIST sha256=$HASH]" "Approve art")"
check "two manifest tags store nothing" 0 "$(stored)"

reset_store
LIST="$WORK/bad30.txt"
: > "$LIST"
for i in $(seq 1 30); do printf 'bad-%02d.png\n' "$i" >> "$LIST"; done
ask_list '{}' "$LIST" "$(sha_of "$LIST")"
check "30 bad lines store nothing" 0 "$(stored)"
NAMED=$(msg | grep -o 'bad-[0-9][0-9]\.png' | sort -u | wc -l)
if [ "$NAMED" = 20 ]; then pass "30 failures name exactly 20"; else fail "30 failures name exactly 20" "named $NAMED"; fi
if msg | grep -q '30'; then pass "30 failures report total count"; else fail "30 failures report total count" "$(msg)"; fi

reset_store
mkdir -p "$WORK/br]ackets"
LISTP="$WORK/br]ackets/list.txt"
printf '%s\n%s\n' "$a" "$b" > "$LISTP"
ENC="${LISTP//]/%5D}"
ask_list '{}' "$ENC" "$(sha_of "$LISTP")"
check "list path with encoded ] works" 2 "$(stored)"

reset_store
SP="$WORK/with space/pic one.png"
mkimg "$SP" 9
LIST="$WORK/spaces.txt"
printf '%s\n' "$SP" > "$LIST"
ask_list '{}' "$LIST" "$(sha_of "$LIST")"
check "path with spaces in list line works" 1 "$(stored)"

reset_store
ASK=$((ASK + 1))
record "$(ask_payload '{}' "Approve? [art-ok files=$a,$b]" "Approve art")"
check "files= form still stores" 2 "$(stored)"
if [ -z "$OUT" ] && [ -z "$ERR" ]; then pass "files= form silent on success"; else fail "files= form silent on success" "$(msg)"; fi

echo "passed: $TOTAL_PASS failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
