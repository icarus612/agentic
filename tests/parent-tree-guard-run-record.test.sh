#!/usr/bin/env bash
# Contract tests for the run-record scan of the main checkout in parent-tree-guard.sh.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
FLAT=$(flat_hooks claude)
GUARD="$FLAT/parent-tree-guard.sh"
RECORDER="$FLAT/dae-run-record.sh"
RT="$REPO_ROOT/agent-agnostic/hooks/resolve-type.sh"
SETUP="$FLAT/workflow-setup.sh"

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=("$FLAT")

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -d "$d" ] && rm -rf "$d"
  done
}
trap cleanup EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

if bash -n "$GUARD" 2>/dev/null; then
  pass "00: bash -n parent-tree-guard.sh"
else
  fail "00: bash -n parent-tree-guard.sh" "syntax error or missing script"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

OUT=""; ERR=""; CODE=0
run_guard() {
  local o e
  o=$(mktemp); e=$(mktemp)
  printf '%s' "$1" | "$GUARD" >"$o" 2>"$e"
  CODE=$?
  OUT=$(cat "$o"); ERR=$(cat "$e")
  rm -f "$o" "$e"
}

bash_payload() {
  python3 -c '
import json, sys
print(json.dumps({"hook_event_name": "PostToolUse", "tool_name": "Bash", "session_id": sys.argv[1],
                  "cwd": sys.argv[2], "tool_input": {"command": "touch x"}, "tool_response": {"stdout": ""}}))
' "$1" "$2"
}

stop_payload() {
  python3 -c '
import json, sys
print(json.dumps({"hook_event_name": "Stop", "session_id": sys.argv[1], "cwd": sys.argv[2],
                  "stop_hook_active": sys.argv[3] == "1"}))
' "$1" "$2" "${3:-0}"
}

record() {
  python3 -c '
import json, sys
cmd, out, sid, cwd = sys.argv[1:5]
print(json.dumps({"tool_name": "Bash", "session_id": sid, "cwd": cwd,
                  "tool_input": {"command": cmd},
                  "tool_response": {"stdout": out, "stderr": "", "interrupted": False, "isImage": False}}))
' "$@" | "$RECORDER" >/dev/null 2>&1
}

SID=""; REPO=""
make_run() {
  local out
  XDG_RUNTIME_DIR=$(new_scratch)
  export XDG_RUNTIME_DIR
  SID="sess-$RANDOM$RANDOM"
  REPO=$(new_scratch)
  git init -q -b main "$REPO"
  printf 'node_modules/\n' >"$REPO/.gitignore"
  printf 'one\n' >"$REPO/tracked.txt"
  printf 'two\n' >"$REPO/b.txt"
  git -C "$REPO" add .gitignore tracked.txt b.txt
  git -C "$REPO" commit -q -m init
  REPO=$(cd "$REPO" && pwd -P)
  printf 'dirty\n' >>"$REPO/tracked.txt"
  printf 'dirty\n' >>"$REPO/b.txt"
  printf 'pre\n' >"$REPO/pre.txt"
  out=$(cd "$REPO" && "$RT" --type feature </dev/null 2>/dev/null)
  record "resolve-type.sh --type feature" "$out" "$SID" "$REPO"
  out=$(cd "$REPO" && "$SETUP" --type feature --name probe --base main 2>/dev/null)
  record "workflow-setup.sh --type feature --name probe --base main""$out" "$SID" "$REPO"
}

make_run
if grep -qxF "REPO=$REPO" "$XDG_RUNTIME_DIR/dae-run/$SID" 2>/dev/null \
  && grep -q '^gitignore-stripped ' "$XDG_RUNTIME_DIR/dae-run/$SID.baseline" 2>/dev/null \
  && grep -qxF '.artifacts/' "$REPO/.gitignore" 2>/dev/null; then
  pass "01 setup: record, baseline and setup's .gitignore append exist"
else
  fail "01 setup: record, baseline and setup's .gitignore append exist" "record=$(cat "$XDG_RUNTIME_DIR/dae-run/$SID" 2>&1) gi=$(cat "$REPO/.gitignore")"
fi

run_guard "$(bash_payload "$SID" "$REPO")"
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "02: after setup, nothing flagged (baseline files and setup's .gitignore lines)"
else
  fail "02: after setup, nothing flagged" "code=$CODE err=[$ERR]"
fi

printf 'new\n' >"$REPO/new.txt"
printf 'again\n' >>"$REPO/b.txt"
run_guard "$(bash_payload "$SID" "$REPO")"
if [ "$CODE" -eq 2 ] \
  && printf '%s' "$ERR" | grep -qF "$REPO/new.txt" \
  && printf '%s' "$ERR" | grep -qF "$REPO/b.txt" \
  && ! printf '%s' "$ERR" | grep -qF "$REPO/pre.txt" \
  && ! printf '%s' "$ERR" | grep -qF "$REPO/tracked.txt" \
  && ! printf '%s' "$ERR" | grep -qF "$REPO/.gitignore" \
  && printf '%s' "$ERR" | grep -qF "parent-tree-guard" \
  && printf '%s' "$ERR" | grep -qF "feature" \
  && printf '%s' "$ERR" | grep -qF "builders"; then
  pass "03: a new file and a re-changed baseline file are flagged; untouched baseline files are not"
else
  fail "03: new and re-changed files flagged only" "code=$CODE err=[$ERR]"
fi

run_guard "$(stop_payload "$SID" "$REPO")"
if [ "$CODE" -eq 2 ] && printf '%s' "$ERR" | grep -qF "$REPO/new.txt"; then
  pass "04: Stop also scans the main checkout"
else
  fail "04: Stop also scans the main checkout" "code=$CODE err=[$ERR]"
fi

run_guard "$(stop_payload "$SID" "$REPO" 1)"
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "05: stop_hook_active still exits 0"
else
  fail "05: stop_hook_active still exits 0" "code=$CODE err=[$ERR]"
fi

make_run
printf 'extra-line\n' >>"$REPO/.gitignore"
run_guard "$(bash_payload "$SID" "$REPO")"
if [ "$CODE" -eq 2 ] && printf '%s' "$ERR" | grep -qF "$REPO/.gitignore"; then
  pass "06: an extra unrelated .gitignore line is flagged"
else
  fail "06: an extra unrelated .gitignore line is flagged" "code=$CODE err=[$ERR]"
fi

make_run
printf 'x\n' >"$REPO/.artifacts-sibling.txt"
mkdir -p "$REPO/.artifacts/scratch"
printf 'x\n' >"$REPO/.artifacts/scratch/report.md"
run_guard "$(bash_payload "$SID" "$REPO")"
if [ "$CODE" -eq 2 ] && printf '%s' "$ERR" | grep -qF ".artifacts-sibling.txt" && ! printf '%s' "$ERR" | grep -qF "report.md"; then
  pass "07: files under .artifacts/ are never flagged"
else
  fail "07: files under .artifacts/ are never flagged" "code=$CODE err=[$ERR]"
fi

make_run
printf 'new\n' >"$REPO/new.txt"
rm -f "$XDG_RUNTIME_DIR/dae-run/$SID" "$XDG_RUNTIME_DIR/dae-run/$SID.baseline"
run_guard "$(bash_payload "$SID" "$REPO")"
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "08: no record behaves as today"
else
  fail "08: no record behaves as today" "code=$CODE err=[$ERR]"
fi

make_run
printf 'new\n' >"$REPO/new.txt"
OTHER=$(new_scratch)
git init -q -b main "$OTHER"
git -C "$OTHER" commit -q --allow-empty -m init
OTHER=$(cd "$OTHER" && pwd -P)
printf 'REPO=%s\nTYPE=feature\nPIPELINE=build\nMODE=building\n' "$OTHER" | (
  source "$FLAT/dae-run-detect.sh"
  dae_run_write "$SID"
)
run_guard "$(bash_payload "$SID" "$REPO")"
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "09: a record whose REPO is a different repo leaves this checkout alone"
else
  fail "09: a record whose REPO is a different repo" "code=$CODE err=[$ERR]"
fi

make_run
printf 'new\n' >"$REPO/new.txt"
run_guard "$(bash_payload "bad/../id" "$REPO")"
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "10: an invalid session id means no record"
else
  fail "10: an invalid session id means no record" "code=$CODE err=[$ERR]"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
