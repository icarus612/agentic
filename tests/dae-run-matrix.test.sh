#!/usr/bin/env bash
# Every type and ship value in workflows.yaml, through the real resolve-type.sh, recorder, scope-writes and look-only shell guard.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
FLAT=$(flat_hooks claude)
RT="$REPO_ROOT/agent-agnostic/hooks/resolve-type.sh"
YAML="$REPO_ROOT/agent-agnostic/skills/dae/workflows.yaml"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_ROOT=$(mktemp -d)
trap 'rm -rf "$FLAT" "$SCRATCH_ROOT"' EXIT

export HOME="$SCRATCH_ROOT/home"
export XDG_RUNTIME_DIR="$SCRATCH_ROOT/xdg"
unset TMPDIR
mkdir -p "$HOME" "$XDG_RUNTIME_DIR"

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

REPO="$SCRATCH_ROOT/repo"
PAD="$SCRATCH_ROOT/pad"
HARNESS_TMP="/tmp/claude-$(id -u)"
mkdir -p "$REPO" "$PAD"
git -C "$REPO" init -q -b main
printf 'tracked\n' >"$REPO/tracked.txt"
git -C "$REPO" add tracked.txt
git -C "$REPO" -c user.name=t -c user.email=t@example.com commit -q -m init
printf 'changed\n' >"$REPO/tracked.txt"
printf 'untracked\n' >"$REPO/untracked.txt"

recorder_payload() {
  python3 -I -c '
import json, sys
cmd, out, sid, cwd = sys.argv[1:5]
print(json.dumps({"tool_name": "Bash", "session_id": sid, "cwd": cwd,
  "tool_input": {"command": cmd},
  "tool_response": {"stdout": out, "stderr": "", "interrupted": False, "isImage": False}}))
' "$@"
}

record() {
  recorder_payload "$1" "$2" "$3" "$REPO" | "$FLAT/dae-run-record.sh" >/dev/null 2>&1
}

write_code() {
  local sid="$1" target="$2"
  printf '{"tool_name":"Write","session_id":"%s","file_path":"%s"}' "$sid" "$target" | "$FLAT/scope-writes.sh" >/dev/null 2>&1
  echo $?
}

shell_code() {
  local sid="$1" cmd="$2" body
  body=$(python3 -I -c 'import json,sys;print(json.dumps({"tool_name":"Bash","session_id":sys.argv[1],"cwd":sys.argv[2],"tool_input":{"command":sys.argv[3]}}))' "$sid" "$REPO" "$cmd")
  printf '%s' "$body" | "$FLAT/look-only-shell-guard.sh" >/dev/null 2>&1
  echo $?
}

expect() {
  if [ "$3" = "$2" ]; then pass "$1"; else fail "$1" "want exit $2, got $3"; fi
}

check_row() {
  local type="$1" ship="$2" pipeline="$3" against="$4" sid out scratch mode label anchor=()
  label="$type/$ship"
  sid="m-$type-$ship"
  [ "$against" = require ] && anchor=(--against "$REPO")
  out=$(bash "$RT" --type "$type" --ship "$ship" ${anchor[@]+"${anchor[@]}"} 2>/dev/null)
  if [ -z "$out" ]; then fail "$label resolves" "resolve-type.sh printed nothing"; return; fi
  record "resolve-type.sh --type $type --ship $ship ${anchor[*]}" "$out" "$sid"
  case "$pipeline" in report|proof) mode=look-only ;; *) mode=building ;; esac

  local rec
  rec=$(cat "$XDG_RUNTIME_DIR/dae-run/$sid" 2>/dev/null)
  if printf '%s\n' "$rec" | grep -qx "MODE=$mode"; then pass "$label records MODE=$mode"; else fail "$label records MODE=$mode" "record: $rec"; fi

  if [ "$mode" = look-only ]; then
    scratch="$REPO/.artifacts/reports/$type-$ship"
    mkdir -p "$scratch"
    record "resolve-scratch.sh --slug $type-$ship" "SCRATCHDIR: $scratch" "$sid"
    expect "$label denies scratchpad write" 2 "$(write_code "$sid" "$PAD/x.py")"
    expect "$label denies main checkout write" 2 "$(write_code "$sid" "$REPO/untracked.txt")"
    expect "$label allows write in SCRATCHDIR" 0 "$(write_code "$sid" "$scratch/report.md")"
    expect "$label denies redirect outside SCRATCHDIR" 2 "$(shell_code "$sid" "echo hi > $PAD/x.md")"
    expect "$label allows grep" 0 "$(shell_code "$sid" "grep -rn tracked $REPO")"
    if [ "$ship" = publish ]; then
      PUB_LOOK_ONLY=$((PUB_LOOK_ONLY + 1))
      local wt="$SCRATCH_ROOT/wt-$type-$ship"
      mkdir -p "$wt/.artifacts"
      record "workflow-setup.sh --type $type --name $type-$ship" "WORKTREE: $wt
RUNDIR: $wt/.artifacts" "$sid"
      expect "$label allows mkdir in the run dir" 0 "$(shell_code "$sid" "mkdir -p $wt/.artifacts/committees/explore")"
      expect "$label allows python3" 0 "$(shell_code "$sid" "python3 -c 'print(1)'")"
      expect "$label denies redirect into the worktree" 2 "$(shell_code "$sid" "echo hi > $wt/f")"
    else
      expect "$label denies python3" 2 "$(shell_code "$sid" "cd $PAD && python3 -c 'print(1)'")"
      expect "$label denies mkdir in SCRATCHDIR" 2 "$(shell_code "$sid" "mkdir -p $scratch/x")"
    fi
  else
    expect "$label denies main checkout write" 2 "$(write_code "$sid" "$REPO/untracked.txt")"
    expect "$label denies /tmp write" 2 "$(write_code "$sid" "/tmp/dae-matrix-x")"
    expect "$label allows harness temp write" 0 "$(write_code "$sid" "$HARNESS_TMP/pad/x.py")"
    expect "$label leaves shell to the build" 0 "$(shell_code "$sid" "python3 -c 'print(1)'")"
  fi
}

COUNT=0
PUB_LOOK_ONLY=0
while IFS=$'\t' read -r type pipeline against ships; do
  IFS='|' read -ra alts <<<"$ships"
  for ship in "${alts[@]}"; do
    check_row "$type" "$ship" "$pipeline" "$against"
    COUNT=$((COUNT + 1))
  done
done < <(awk '
  /^  [a-z][a-z0-9-]*:[ \t]*\{/ {
    name = $1; sub(/:$/, "", name)
    p = $0; sub(/.*pipeline:[ \t]*/, "", p); sub(/[,}].*/, "", p)
    a = $0; sub(/.*against:[ \t]*/, "", a); sub(/[ \t]*[,}].*/, "", a)
    s = $0; sub(/.*ship:[ \t]*/, "", s); sub(/[ \t]*[,}].*/, "", s)
    printf "%s\t%s\t%s\t%s\n", name, p, a, s
  }' "$YAML")

if [ "$COUNT" -ge 1 ]; then pass "positive control: $COUNT type/ship rows found"; else fail "positive control" "no rows read from workflows.yaml"; fi
if [ "$PUB_LOOK_ONLY" -ge 1 ]; then pass "published look-only rows found: $PUB_LOOK_ONLY"; else fail "published look-only rows" "none found"; fi

SID="m-switch"
record "resolve-type.sh --type map --ship chat" "$(bash "$RT" --type map --ship chat 2>/dev/null)" "$SID"
SW="$REPO/.artifacts/reports/switch"
mkdir -p "$SW"
record "resolve-scratch.sh --slug switch" "SCRATCHDIR: $SW" "$SID"
expect "switch: look-only denies python3" 2 "$(shell_code "$SID" "python3 -c 'print(1)'")"
expect "switch: look-only denies harness temp write" 2 "$(write_code "$SID" "$HARNESS_TMP/pad/x.py")"
record "resolve-type.sh --type feature" "$(bash "$RT" --type feature 2>/dev/null)" "$SID"
expect "switch: building allows python3" 0 "$(shell_code "$SID" "python3 -c 'print(1)'")"
expect "switch: building allows harness temp write" 0 "$(write_code "$SID" "$HARNESS_TMP/pad/x.py")"
expect "switch: building denies main checkout write" 2 "$(write_code "$SID" "$REPO/untracked.txt")"

echo
echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
