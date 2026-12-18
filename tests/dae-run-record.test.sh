#!/usr/bin/env bash
# Contract tests for agent-specific/claude/hooks/dae-run-record.sh.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
FLAT=$(flat_hooks claude)
SCRIPT="$FLAT/dae-run-record.sh"
RT="$REPO_ROOT/agent-agnostic/hooks/resolve-type.sh"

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

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

OUT=""
ERR=""
CODE=0
run_hook() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  printf '%s' "$1" | "$SCRIPT" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# payload <command> <tool_response-json> <session> <cwd> [extra-json-object]
payload() {
  python3 -c '
import json, sys
cmd, resp, sid, cwd = sys.argv[1], json.loads(sys.argv[2]), sys.argv[3], sys.argv[4]
extra = json.loads(sys.argv[5]) if len(sys.argv) > 5 else {}
p = {"tool_name": "Bash", "session_id": sid, "cwd": cwd,
     "tool_input": {"command": cmd}, "tool_response": resp}
p.update(extra)
print(json.dumps(p))
' "$@"
}

# resp <stdout-text> -> tool_response JSON object
resp() {
  python3 -c '
import json, sys
print(json.dumps({"stdout": sys.argv[1], "stderr": "", "interrupted": False, "isImage": False}))
' "$1"
}

str_json() {
  python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"
}

REC=""
setup_xdg() {
  XDG_RUNTIME_DIR=$(new_scratch)
  export XDG_RUNTIME_DIR
}

rec_path() { printf '%s/dae-run/%s' "$XDG_RUNTIME_DIR" "$1"; }

has_line() { grep -qxF -- "$2" "$1" 2>/dev/null; }

assert_quiet() {
  local label="$1"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE err=[$ERR]"
    return 1
  fi
  if [ -n "$OUT" ]; then
    fail "$label" "stdout=[$OUT]"
    return 1
  fi
  return 0
}

assert_no_record() {
  local label="$1" sid="$2"
  assert_quiet "$label" || return
  if [ -e "$(rec_path "$sid")" ]; then
    fail "$label" "record exists: $(cat "$(rec_path "$sid")")"
  else
    pass "$label"
  fi
}

mkrepo() {
  local d
  d=$(new_scratch)
  git init -q "$d"
  git -C "$d" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
  printf '%s' "$(cd "$d" && pwd -P)"
}

type_out() {
  (cd "$REPO_ROOT" && "$RT" "$@" </dev/null 2>/dev/null)
}

if bash -n "$SCRIPT" 2>/dev/null; then
  pass "00: bash -n dae-run-record.sh"
else
  fail "00: bash -n dae-run-record.sh" "syntax error or missing script"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

OUT_MAP=$(type_out --type map)
OUT_FEATURE=$(type_out --type feature)
OUT_PROVE=$(type_out --type prove)
for t in MAP FEATURE PROVE; do
  v="OUT_$t"
  if ! printf '%s\n' "${!v}" | grep -q '^TYPE=' || ! printf '%s\n' "${!v}" | grep -q '^PIPELINE='; then
    fail "01: resolve-type.sh --type output has TYPE and PIPELINE ($t)" "out=[${!v}]"
  fi
done

REPO=$(mkrepo)

case_modes() {
  local sid t out mode
  for t in "map:look-only" "feature:building" "prove:look-only"; do
    sid="m-${t%%:*}"
    mode="${t##*:}"
    case "${t%%:*}" in
      map) out="$OUT_MAP" ;;
      feature) out="$OUT_FEATURE" ;;
      prove) out="$OUT_PROVE" ;;
    esac
    setup_xdg
    run_hook "$(payload "$RT --type ${t%%:*}" "$(resp "$out")" "$sid" "$REPO")"
    assert_quiet "02: --type ${t%%:*} runs quietly" || continue
    local f ok=1 l
    f=$(rec_path "$sid")
    if [ ! -f "$f" ]; then
      fail "02: --type ${t%%:*} writes record" "missing $f"
      continue
    fi
    while IFS= read -r l; do
      [ -z "$l" ] && continue
      case "$l" in *=*) has_line "$f" "$l" || ok=0 ;; esac
    done <<<"$out"
    has_line "$f" "MODE=$mode" || ok=0
    has_line "$f" "REPO=$REPO" || ok=0
    if [ "$ok" -eq 1 ]; then
      pass "02: --type ${t%%:*} record has all stdout lines, MODE=$mode, REPO"
    else
      fail "02: --type ${t%%:*} record content" "record=[$(cat "$f")]"
    fi
  done
}
case_modes

case_baseline() {
  local repo f sid=base1 h
  repo=$(mkrepo)
  echo one >"$repo/tracked.txt"
  git -C "$repo" add tracked.txt
  git -C "$repo" -c user.name=t -c user.email=t@t commit -q -m t
  echo changed >"$repo/tracked.txt"
  echo untracked >"$repo/new.txt"
  setup_xdg
  run_hook "$(payload "$RT --type feature" "$(resp "$OUT_FEATURE")" "$sid" "$repo")"
  f=$(rec_path "$sid").baseline
  if [ ! -f "$f" ]; then
    fail "03: baseline seeded" "missing $f"
    return
  fi
  local ok=1
  h=$(sha256sum "$repo/tracked.txt" | cut -d' ' -f1)
  has_line "$f" "$h $repo/tracked.txt" || ok=0
  h=$(sha256sum "$repo/new.txt" | cut -d' ' -f1)
  has_line "$f" "$h $repo/new.txt" || ok=0
  grep -q '^gitignore-stripped ' "$f" || ok=0
  if [ "$ok" -eq 1 ]; then
    pass "03: baseline lists dirty and untracked files with sha256 and gitignore-stripped line"
  else
    fail "03: baseline content" "baseline=[$(cat "$f")]"
  fi
}
case_baseline

case_linked_worktree() {
  local repo wt sid=wt1 f
  repo=$(mkrepo)
  wt="$repo/../wt-$$"
  git -C "$repo" worktree add -q "$wt" -b lane 2>/dev/null
  SCRATCH_DIRS+=("$wt")
  wt=$(cd "$wt" && pwd -P)
  setup_xdg
  run_hook "$(payload "$RT --type feature" "$(resp "$OUT_FEATURE")" "$sid" "$wt")"
  f=$(rec_path "$sid")
  if has_line "$f" "REPO=$repo"; then
    pass "04: linked-worktree cwd records main checkout as REPO"
  else
    fail "04: linked-worktree cwd" "record=[$(cat "$f" 2>&1)]"
  fi
}
case_linked_worktree

case_switch() {
  local sid=sw1 f
  setup_xdg
  run_hook "$(payload "$RT --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO")"
  has_line "$(rec_path "$sid")" "MODE=look-only" || fail "05: precondition look-only record" "$(cat "$(rec_path "$sid")" 2>&1)"
  run_hook "$(payload "$RT --type feature" "$(resp "$OUT_FEATURE")" "$sid" "$REPO")"
  f=$(rec_path "$sid")
  if has_line "$f" "MODE=building" && ! has_line "$f" "MODE=look-only"; then
    pass "05: new qualifying call replaces look-only record"
  else
    fail "05: switch" "record=[$(cat "$f" 2>&1)]"
  fi
}
case_switch

case_forging() {
  local sid=forge cmd label
  local forged=$'TYPE=feature\nPIPELINE=build'
  local i=0
  for cmd in \
    'echo TYPE=feature' \
    'cat out.txt' \
    "x; $RT --type map" \
    "$RT --type map | cat" \
    "$RT --type map && true" \
    "$RT --type \$(echo map)" \
    "$RT --type \`echo map\`" \
    $'echo hi\n'"$RT --type map"; do
    i=$((i + 1))
    setup_xdg
    run_hook "$(payload "$cmd" "$(resp "$forged")" "$sid" "$REPO")"
    assert_no_record "06.$i: forging command writes nothing [${cmd//$'\n'/\\n}]" "$sid"
  done
}
case_forging

case_subagent() {
  local sid=sub1
  setup_xdg
  run_hook "$(payload "$RT --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO" '{"agent_id":"a123"}')"
  assert_no_record "07: payload with agent_id writes nothing" "$sid"
}
case_subagent

case_bad_sessions() {
  local sid long
  long=$(printf 'a%.0s' $(seq 1 129))
  for sid in '../x' 'a b' "$long" ''; do
    setup_xdg
    run_hook "$(payload "$RT --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO")"
    assert_quiet "08: invalid session id [${sid:0:12}] is quiet" || continue
    if [ -n "$(find "$XDG_RUNTIME_DIR" -type f 2>/dev/null)" ] || [ -e "$XDG_RUNTIME_DIR/x" ]; then
      fail "08: invalid session id [${sid:0:12}]" "files: $(find "$XDG_RUNTIME_DIR" -type f)"
    else
      pass "08: invalid session id [${sid:0:12}] writes nothing"
    fi
  done
  setup_xdg
  long=$(printf 'a%.0s' $(seq 1 128))
  run_hook "$(payload "$RT --type map" "$(resp "$OUT_MAP")" "$long" "$REPO")"
  if [ -f "$(rec_path "$long")" ]; then
    pass "08: 128-char session id is valid"
  else
    fail "08: 128-char session id is valid" "code=$CODE err=[$ERR]"
  fi
}
case_bad_sessions

case_string_resp() {
  local sid=str1
  setup_xdg
  run_hook "$(payload "$RT --type map" "$(str_json "$OUT_MAP")" "$sid" "$REPO")"
  assert_quiet "09: string tool_response" || return
  if has_line "$(rec_path "$sid")" "MODE=look-only"; then
    pass "09: string tool_response is read as stdout"
  else
    fail "09: string tool_response" "record=[$(cat "$(rec_path "$sid")" 2>&1)]"
  fi
}
case_string_resp

case_no_stdout() {
  local sid=nos1 r label i=0
  for r in '{"stderr":"","interrupted":false}' '{"stdout":5}' '{"stdout":null}' '{"stdout":["TYPE=map"]}' 'null' '{}'; do
    i=$((i + 1))
    setup_xdg
    run_hook "$(payload "$RT --type map" "$r" "$sid" "$REPO")"
    if [ "$CODE" -eq 1 ] && printf '%s' "$ERR" | grep -qF -- "dae-run-record: no stdout in the Bash tool_response; run not recorded" && [ -z "$OUT" ] && [ ! -e "$(rec_path "$sid")" ]; then
      pass "10.$i: no stdout string ($r) -> exit 1 with message"
    else
      fail "10.$i: no stdout string ($r)" "code=$CODE out=[$OUT] err=[$ERR]"
    fi
  done
  setup_xdg
  run_hook "$(payload "echo hi" '{"stderr":""}' "$sid" "$REPO")"
  if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
    pass "10.x: unrelated command without stdout stays silent exit 0"
  else
    fail "10.x: unrelated command without stdout" "code=$CODE err=[$ERR]"
  fi
}
case_no_stdout

case_prefix() {
  local sid=pre1
  setup_xdg
  run_hook "$(payload "/some/dir/resolve-type.sh --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO")"
  if has_line "$(rec_path "$sid")" "MODE=look-only"; then
    pass "11a: path-prefixed resolve-type.sh records"
  else
    fail "11a: path-prefixed call" "code=$CODE err=[$ERR]"
  fi
  setup_xdg
  run_hook "$(payload "./not-resolve-type.sh --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO")"
  assert_no_record "11b: ./not-resolve-type.sh does not record" "$sid"
  setup_xdg
  run_hook "$(payload "/some/dir/resolve-type.sh.bak --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO")"
  assert_no_record "11c: resolve-type.sh.bak does not record" "$sid"
}
case_prefix

case_nogit() {
  local sid=ng1 d f
  d=$(new_scratch)
  d=$(cd "$d" && pwd -P)
  setup_xdg
  run_hook "$(payload "$RT --type map" "$(resp "$OUT_MAP")" "$sid" "$d")"
  f=$(rec_path "$sid")
  if [ -f "$f" ] && has_line "$f" "MODE=look-only" && ! grep -q '^REPO=' "$f" && [ ! -e "$f.baseline" ]; then
    pass "12: no-git cwd records without REPO or baseline"
  else
    fail "12: no-git cwd" "code=$CODE record=[$(cat "$f" 2>&1)] baseline=$([ -e "$f.baseline" ] && echo yes || echo no)"
  fi
}
case_nogit

case_scratch() {
  local sid=sc1 f
  setup_xdg
  run_hook "$(payload "$RT --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO")"
  run_hook "$(payload "resolve-scratch.sh --slug x" "$(resp $'SCRATCHDIR: /tmp/scratch-one')" "$sid" "$REPO")"
  f=$(rec_path "$sid")
  if has_line "$f" "SCRATCHDIR=/tmp/scratch-one" && has_line "$f" "MODE=look-only" && has_line "$f" "REPO=$REPO"; then
    pass "13a: resolve-scratch.sh sets SCRATCHDIR and keeps other lines"
  else
    fail "13a: SCRATCHDIR set" "record=[$(cat "$f" 2>&1)]"
  fi
  run_hook "$(payload "$FLAT/resolve-scratch.sh --slug y" "$(resp $'SCRATCHDIR: /tmp/scratch-two')" "$sid" "$REPO")"
  if has_line "$f" "SCRATCHDIR=/tmp/scratch-two" && ! has_line "$f" "SCRATCHDIR=/tmp/scratch-one" && [ "$(grep -c '^SCRATCHDIR=' "$f")" -eq 1 ]; then
    pass "13b: second resolve-scratch.sh replaces SCRATCHDIR"
  else
    fail "13b: SCRATCHDIR replace" "record=[$(cat "$f" 2>&1)]"
  fi
  setup_xdg
  run_hook "$(payload "resolve-scratch.sh --slug x" "$(resp $'SCRATCHDIR: /tmp/scratch-one')" "nosuch" "$REPO")"
  assert_no_record "13c: resolve-scratch.sh without record writes nothing" "nosuch"
}
case_scratch

case_workflow_setup() {
  local sid=ws1 f out
  out=$'RUNDIR: /w/x/.artifacts\nWORKTREE: /w/x\nBRANCH: feature/x'
  setup_xdg
  run_hook "$(payload "workflow-setup.sh --type feature --name x" "$(resp "$out")" "$sid" "$REPO")"
  assert_no_record "14a: workflow-setup.sh without record writes nothing" "$sid"
  run_hook "$(payload "$RT --type feature" "$(resp "$OUT_FEATURE")" "$sid" "$REPO")"
  run_hook "$(payload "$FLAT/workflow-setup.sh --type feature --name x" "$(resp "$out")" "$sid" "$REPO")"
  f=$(rec_path "$sid")
  if has_line "$f" "WORKTREE=/w/x" && has_line "$f" "MODE=building" && has_line "$f" "REPO=$REPO"; then
    pass "14b: workflow-setup.sh stores WORKTREE and keeps others"
  else
    fail "14b: WORKTREE stored" "record=[$(cat "$f" 2>&1)]"
  fi
  run_hook "$(payload "workflow-setup.sh --x" "$(resp 'WORKTREE: /w/y')" "$sid" "$REPO")"
  if has_line "$f" "WORKTREE=/w/y" && ! has_line "$f" "WORKTREE=/w/x"; then
    pass "14c: output without RUNDIR line falls back to the WORKTREE line"
  else
    fail "14c: WORKTREE fallback" "record=[$(cat "$f" 2>&1)]"
  fi
  run_hook "$(payload "workflow-setup.sh --x" "$(resp 'BRANCH: feature/z')" "$sid" "$REPO")"
  if has_line "$f" "WORKTREE=/w/y" && has_line "$f" "MODE=building"; then
    pass "14d: output with neither RUNDIR nor WORKTREE line leaves record unchanged"
  else
    fail "14d: record unchanged" "record=[$(cat "$f" 2>&1)]"
  fi
}
case_workflow_setup

case_end() {
  local sid=end1 f
  setup_xdg
  run_hook "$(payload "$RT --type feature" "$(resp "$OUT_FEATURE")" "$sid" "$REPO")"
  run_hook "$(payload "$RT --end" "$(resp 'END=1')" "$sid" "$REPO")"
  f=$(rec_path "$sid")
  if [ -f "$f" ]; then
    pass "15a: building record without WORKTREE survives --end"
  else
    fail "15a: building record without WORKTREE survives --end" "code=$CODE err=[$ERR]"
  fi
  run_hook "$(payload "workflow-setup.sh --type feature --name x" "$(resp $'RUNDIR: /w/x/.artifacts\nWORKTREE: /w/x')" "$sid" "$REPO")"
  run_hook "$(payload "$RT --end" "$(resp 'END=1')" "$sid" "$REPO")"
  if assert_quiet "15b: --end quiet"; then
    if [ ! -e "$f" ] && [ ! -e "$f.baseline" ]; then
      pass "15b: building record with WORKTREE removed with baseline on --end"
    else
      fail "15b: --end removal" "record=$([ -e "$f" ] && echo yes || echo no) baseline=$([ -e "$f.baseline" ] && echo yes || echo no)"
    fi
  fi

  setup_xdg
  run_hook "$(payload "$RT --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO")"
  run_hook "$(payload "workflow-setup.sh --x" "$(resp $'RUNDIR: /w/x/.artifacts\nWORKTREE: /w/x')" "$sid" "$REPO")"
  run_hook "$(payload "$RT --end" "$(resp 'END=1')" "$sid" "$REPO")"
  if [ -f "$(rec_path "$sid")" ] && has_line "$(rec_path "$sid")" "MODE=look-only"; then
    pass "15c: look-only record stays after --end"
  else
    fail "15c: look-only record stays" "code=$CODE err=[$ERR]"
  fi
}
case_end

case_garbage() {
  local sid=g1 p i=0
  for p in 'not json {{{' '' '{}' '[1,2]' '{"tool_name":"Bash"' '{"tool_name":"Bash","tool_input":"x","tool_response":5}'; do
    i=$((i + 1))
    setup_xdg
    run_hook "$p"
    if [ "$CODE" -eq 0 ] && [ -z "$OUT" ] && [ -z "$ERR" ] && [ -z "$(find "$XDG_RUNTIME_DIR" -type f 2>/dev/null)" ]; then
      pass "16.$i: garbage input fails open silently"
    else
      fail "16.$i: garbage input" "code=$CODE out=[$OUT] err=[$ERR]"
    fi
  done
}
case_garbage

case_not_bash() {
  local sid=nb1
  setup_xdg
  run_hook "$(payload "$RT --type map" "$(resp "$OUT_MAP")" "$sid" "$REPO" '{"tool_name":"Read"}')"
  assert_no_record "17: non-Bash tool_name writes nothing" "$sid"
}
case_not_bash

case_missing_lines() {
  local sid=ml1
  setup_xdg
  run_hook "$(payload "$RT --type map" "$(resp 'TYPE=map')" "$sid" "$REPO")"
  assert_no_record "18a: stdout without PIPELINE writes nothing" "$sid"
  setup_xdg
  run_hook "$(payload "$RT --type map" "$(resp 'PIPELINE=report')" "$sid" "$REPO")"
  assert_no_record "18b: stdout without TYPE writes nothing" "$sid"
}
case_missing_lines

case_never_exit_2() {
  local bad=0 p
  setup_xdg
  for p in "$(payload "$RT --type map" '{}' s "$REPO")" 'garbage' "$(payload "$RT --type map" "$(resp "$OUT_MAP")" '../x' "$REPO")"; do
    run_hook "$p"
    [ "$CODE" -eq 2 ] && bad=1
  done
  if [ "$bad" -eq 0 ]; then
    pass "19: never exits 2"
  else
    fail "19: never exits 2" "saw exit 2"
  fi
}
case_never_exit_2

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
