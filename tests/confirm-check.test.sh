#!/usr/bin/env bash
# Contract tests for the hook-written confirmation recorder and its checker (agent-specific/claude/hooks).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
FLAT=$(flat_hooks claude)
REC="$FLAT/confirm-record.sh"
CHK="$FLAT/confirm-check.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=("$FLAT")
SEQ=0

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

new_run_dir() {
  local d
  d=$(new_scratch)
  echo "x" >"$d/progress-log.md"
  printf '%s' "$d"
}

FAKE_HOME=$(new_scratch)
export HOME="$FAKE_HOME"
unset CLAUDE_CONFIG_DIR

OUT=""
ERR=""
CODE=0
run_rec() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  printf '%s' "$1" | bash "$REC" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

run_check() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  bash "$CHK" "$@" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# payload <session_id> <tool_use_id> <overrides-json> <question> <label> [<question> <label>]...
# overrides: dotted key -> value, null deletes the key.
payload() {
  python3 -c '
import json, sys
sid, tuid, ov = sys.argv[1:4]
rest = sys.argv[4:]
qs = [rest[i] for i in range(0, len(rest), 2)]
ls = [rest[i + 1] for i in range(0, len(rest), 2)]
p = {
    "hook_event_name": "PostToolUse",
    "tool_name": "AskUserQuestion",
    "session_id": sid,
    "tool_use_id": tuid,
    "cwd": "/tmp",
    "tool_input": {"questions": [{"question": q, "header": "Confirm", "options": [{"label": "Approve", "description": "go"}, {"label": "Decline", "description": "stop"}], "multiSelect": False} for q in qs]},
    "tool_response": {"questions": [{"question": q} for q in qs], "answers": dict(zip(qs, ls))},
}
for k, v in json.loads(ov).items():
    parts = k.split(".")
    d = p
    for x in parts[:-1]:
        d = d[x]
    if v is None:
        d.pop(parts[-1], None)
    else:
        d[parts[-1]] = v
print(json.dumps(p))
' "$@"
}

# write_tr <path> <tool_use_id> <question> <label> [clean|prefilled|notooluse]
write_tr() {
  mkdir -p "$(dirname "$1")"
  python3 -c '
import json, sys
path, tuid, q, label = sys.argv[1:5]
mode = sys.argv[5] if len(sys.argv) > 5 else "clean"
noise = {"type": "user", "message": {"role": "user", "content": [{"type": "text", "text": "hello"}]}}
inp = {"questions": [{"question": q, "header": "Confirm", "options": [{"label": "Approve", "description": "go"}], "multiSelect": False}]}
if mode == "prefilled":
    inp["answers"] = {q: label}
use = {
    "type": "assistant",
    "message": {"role": "assistant", "content": [{"type": "text", "text": "asking"}, {"type": "tool_use", "id": tuid, "name": "AskUserQuestion", "input": inp}]},
}
hit = {
    "type": "user",
    "message": {"role": "user", "content": [{"type": "tool_result", "tool_use_id": tuid, "content": "User has answered"}]},
    "toolUseResult": {"questions": [{"question": q}], "answers": {q: label}},
}
lines = [noise] + ([] if mode == "notooluse" else [use]) + [hit]
with open(path, "w") as f:
    f.write("".join(json.dumps(l) + "\n" for l in lines))
' "$@"
}

# edit_record <file> <json-merge>; null deletes a key
edit_record() {
  python3 -c '
import json, sys
path, ov = sys.argv[1:3]
d = json.load(open(path))
for k, v in json.loads(ov).items():
    if v is None:
        d.pop(k, None)
    else:
        d[k] = v
json.dump(d, open(path, "w"))
' "$@"
}

qtext() {
  printf 'Proceed? [confirm action=%s repo=%s branch=%s pr=%s run-dir=%s]' "$1" "$2" "$3" "$4" "$5"
}

dir_listing() {
  find "$1" -mindepth 1 | sort
}

# setup_case: fresh run dir and ids; sets RUN SID TUID ACTION REPO BRANCH PR Q RECPATH
setup_case() {
  SEQ=$((SEQ + 1))
  RUN=$(new_run_dir)
  SID="sess-$SEQ"
  TUID="toolu_$SEQ"
  ACTION="push-pr-finalize"
  REPO="acme/widgets"
  BRANCH="feature/x"
  PR="12"
  Q=$(qtext "$ACTION" "$REPO" "$BRANCH" "$PR" "$RUN")
  RECPATH="$RUN/confirmations/$ACTION.json"
}

# record_ok [label]: record via the real recorder and plant the matching transcript
record_ok() {
  local label="${1:-Approve}"
  run_rec "$(payload "$SID" "$TUID" '{}' "$Q" "$label")"
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" "$label"
}

chk() {
  run_check --run-dir "$RUN" --action "$ACTION" --repo "$REPO" --branch "$BRANCH" --pr "$PR" "$@"
}

has_err() {
  printf '%s\n' "$ERR" | grep -qiF -- "$1"
}

# expect <label> <code> [stderr-substring]...
expect() {
  local label="$1" want="$2" s
  shift 2
  if [ "$CODE" -ne "$want" ]; then
    fail "$label" "want exit $want, got $CODE out=[$OUT] err=[$ERR]"
    return
  fi
  for s in "$@"; do
    if ! has_err "$s"; then
      fail "$label" "stderr lacks [$s]: err=[$ERR]"
      return
    fi
  done
  pass "$label"
}

rec_inert() {
  local label="$1" run="$2" before="$3" after
  after=$(dir_listing "$run")
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "expected exit 0, code=$CODE err=[$ERR]"
  elif [ -n "$OUT" ]; then
    fail "$label" "expected empty stdout, out=[$OUT]"
  elif [ "$before" != "$after" ]; then
    fail "$label" "run dir changed: before=[$before] after=[$after]"
  else
    pass "$label"
  fi
}

# rec_control <label>: unmutated payload in the current case must write the record
rec_control() {
  run_rec "$(payload "$SID" "$TUID" '{}' "$Q" Approve)"
  if [ "$CODE" -eq 0 ] && [ -z "$OUT" ] && [ -f "$RECPATH" ]; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=[$OUT] record exists=$([ -f "$RECPATH" ] && echo yes || echo no)"
  fi
}

if bash -n "$REC" 2>/dev/null && bash -n "$CHK" 2>/dev/null; then
  pass "00: bash -n on recorder and checker"
else
  fail "00: bash -n on recorder and checker" "syntax error or missing script"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

# ---- recorder ----

caseR1() {
  setup_case
  record_ok
  local verdict
  verdict=$(python3 -c '
import json, sys, time
path, run, sid, tuid = sys.argv[1:5]
try:
    d = json.load(open(path))
except Exception as e:
    print("unreadable record: %s" % e)
    sys.exit(0)
want = {"action": "push-pr-finalize", "repo": "acme/widgets", "branch": "feature/x", "pr": "12", "answer": "Approve", "tool_use_id": tuid, "session_id": sid}
errs = []
for k, v in want.items():
    if d.get(k) != v:
        errs.append("%s=%r want %r" % (k, d.get(k), v))
a = d.get("answered_at")
if not isinstance(a, int) or isinstance(a, bool) or abs(time.time() - a) > 30:
    errs.append("answered_at=%r" % (a,))
extra = set(d) - set(want) - {"answered_at"}
if extra:
    errs.append("unexpected keys %s" % sorted(extra))
print("ok" if not errs else "; ".join(errs))
' "$RECPATH" "$RUN" "$SID" "$TUID")
  local listing
  listing=$(ls -A "$RUN/confirmations" 2>&1)
  if [ "$CODE" -ne 0 ] || [ -n "$OUT" ]; then
    fail "R1: approve record written" "code=$CODE out=[$OUT] err=[$ERR]"
  elif [ "$verdict" != "ok" ]; then
    fail "R1: approve record has every field" "$verdict"
  elif [ "$listing" != "push-pr-finalize.json" ]; then
    fail "R1: only the record file remains (no temp files)" "listing=[$listing]"
  else
    pass "R1: approve record has every field, silent, no leftovers"
  fi

  setup_case
  Q=$(qtext open-draft-x acme/widgets feature/x none "$RUN")
  run_rec "$(payload "$SID" "$TUID" '{}' "$Q" Approve)"
  if [ "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["pr"])' "$RUN/confirmations/open-draft-x.json" 2>&1)" = "none" ]; then
    pass "R1b: pr=none recorded as the string none"
  else
    fail "R1b: pr=none recorded as the string none" "code=$CODE err=[$ERR]"
  fi
}
caseR1

caseR2() {
  setup_case
  record_ok Decline
  local ans
  ans=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["answer"])' "$RECPATH" 2>&1)
  if [ "$CODE" -eq 0 ] && [ "$ans" = "Decline" ]; then
    pass "R2: non-approve label still recorded verbatim"
  else
    fail "R2: non-approve label still recorded verbatim" "code=$CODE answer=[$ans]"
  fi
}
caseR2

caseR3() {
  local before
  setup_case
  before=$(dir_listing "$RUN")
  run_rec "$(payload "$SID" "$TUID" '{}' "Proceed with no tag at all?" Approve)"
  rec_inert "R3a: untagged question writes nothing" "$RUN" "$before"
  rec_control "R3a-control: tagged payload in same run dir writes"

  setup_case
  record_ok
  local snap
  snap=$(cat "$RECPATH")
  run_rec "$(payload "$SID" "other_tuid" '{}' "Untagged again" Decline)"
  if [ "$CODE" -eq 0 ] && [ "$(cat "$RECPATH")" = "$snap" ]; then
    pass "R3b: untagged payload never overwrites an existing record"
  else
    fail "R3b: untagged payload never overwrites an existing record" "code=$CODE now=[$(cat "$RECPATH")]"
  fi
}
caseR3

caseR4() {
  local before
  setup_case
  before=$(dir_listing "$RUN")
  run_rec "$(payload "$SID" "$TUID" '{"agent_id":"a123","agent_type":"builder"}' "$Q" Approve)"
  rec_inert "R4a: payload with agent_id writes nothing" "$RUN" "$before"
  run_rec "$(payload "$SID" "$TUID" '{"agent_id":"a123"}' "$Q" Approve)"
  rec_inert "R4b: agent_id alone writes nothing" "$RUN" "$before"
  rec_control "R4-control: same payload without agent_id writes"
}
caseR4

caseR5() {
  local before
  setup_case
  before=$(dir_listing "$RUN")
  run_rec "$(payload "$SID" "$TUID" "{\"tool_input.answers\":{\"$Q\":\"Approve\"}}" "$Q" Approve)"
  rec_control "R5: tool_input.answers present still writes (checker inspects the transcript instead)"
}
caseR5

caseR6() {
  local before q d
  setup_case
  rm -f "$RUN/progress-log.md"
  before=$(dir_listing "$RUN")
  run_rec "$(payload "$SID" "$TUID" '{}' "$Q" Approve)"
  rec_inert "R6a: run-dir without progress-log.md writes nothing" "$RUN" "$before"
  echo x >"$RUN/progress-log.md"
  rec_control "R6a-control: with progress-log.md writes"

  setup_case
  d=$(new_scratch)
  q=$(qtext "$ACTION" "$REPO" "$BRANCH" "$PR" "rel-run")
  mkdir -p "$d/rel-run"
  echo x >"$d/rel-run/progress-log.md"
  before=$(dir_listing "$d")
  cd "$d" || return
  run_rec "$(payload "$SID" "$TUID" '{}' "$q" Approve)"
  cd "$REPO_ROOT" || return
  rec_inert "R6b: relative run-dir writes nothing" "$d" "$before"
}
caseR6

caseR7() {
  local before bad t
  setup_case
  before=$(dir_listing "$RUN")
  local tags=(
    "[confirm action=a1 repo=acme/widgets branch=feature/x pr=none]"
    "[confirm repo=acme/widgets action=a1 branch=feature/x pr=none run-dir=$RUN]"
    "[confirm action=a1 repo=acme/widgets branch=feature/x pr=none run-dir=$RUN"
    "[confirm action=a1 repo=acme/widgets branch=feature/x run-dir=$RUN]"
    "[confirm action=a1 branch=feature/x pr=none run-dir=$RUN]"
  )
  for t in "${tags[@]}"; do
    run_rec "$(payload "$SID" "$TUID" '{}' "Go? $t" Approve)"
    rec_inert "R7a: malformed tag [$t] writes nothing" "$RUN" "$before"
  done
  for bad in Bad_Action 1abc UPPER a_b -x ../x "a b" ""; do
    t=$(qtext "$bad" acme/widgets feature/x none "$RUN")
    run_rec "$(payload "$SID" "$TUID" '{}' "$t" Approve)"
    rec_inert "R7b: action [$bad] fails the pattern, writes nothing" "$RUN" "$before"
  done
  rec_control "R7-control: well-formed tag in same run dir writes"
}
caseR7

caseR8() {
  local before
  setup_case
  before=$(dir_listing "$RUN")
  run_rec "$(payload "$SID" "$TUID" '{"tool_name":"Bash"}' "$Q" Approve)"
  rec_inert "R8: tool_name Bash writes nothing" "$RUN" "$before"
  rec_control "R8-control: AskUserQuestion writes"
}
caseR8

caseR9() {
  local before
  setup_case
  before=$(dir_listing "$RUN")
  run_rec "$(payload "$SID" "$TUID" '{"tool_response.answers":null}' "$Q" Approve)"
  rec_inert "R9a: tool_response without answers writes nothing" "$RUN" "$before"
  run_rec "$(payload "$SID" "$TUID" '{"tool_response.questions":null}' "$Q" Approve)"
  rec_inert "R9b: tool_response without questions writes nothing" "$RUN" "$before"
  run_rec "$(payload "$SID" "$TUID" '{"tool_response.answers":{"some other question":"Approve"}}' "$Q" Approve)"
  rec_inert "R9c: no answer keyed by the tagged question text writes nothing" "$RUN" "$before"
  run_rec "$(payload "$SID" "$TUID" '{"tool_response":"plain string"}' "$Q" Approve)"
  rec_inert "R9d: string tool_response writes nothing" "$RUN" "$before"
  rec_control "R9-control: full tool_response writes"
}
caseR9

caseR10() {
  local q1 q2
  setup_case
  q1=$(qtext act-one acme/widgets feature/x none "$RUN")
  q2=$(qtext act-two acme/widgets feature/x 7 "$RUN")
  run_rec "$(payload "$SID" "$TUID" '{}' "$q1" Approve "$q2" Decline)"
  local a1 a2
  a1=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["action"], d["pr"], d["answer"])' "$RUN/confirmations/act-one.json" 2>&1)
  a2=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["action"], d["pr"], d["answer"])' "$RUN/confirmations/act-two.json" 2>&1)
  if [ "$CODE" -eq 0 ] && [ "$a1" = "act-one none Approve" ] && [ "$a2" = "act-two 7 Decline" ]; then
    pass "R10: two tagged questions produce two records"
  else
    fail "R10: two tagged questions produce two records" "code=$CODE a1=[$a1] a2=[$a2]"
  fi
}
caseR10

caseR11() {
  local ra rb
  setup_case
  record_ok
  ra=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d.pop("answered_at"); print(json.dumps(d, sort_keys=True))' "$RECPATH" 2>&1)
  rm -f "$RECPATH"
  run_rec "$(payload "$SID" "$TUID" '{"tool_response.annotations":{}}' "$Q" Approve)"
  rb=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d.pop("answered_at"); print(json.dumps(d, sort_keys=True))' "$RECPATH" 2>&1)
  if [ "$CODE" -eq 0 ] && [ -n "$ra" ] && [ "$ra" = "$rb" ] && ! printf '%s' "$rb" | grep -q annotations; then
    pass "R11: extra annotations key tolerated, same record as without"
  else
    fail "R11: extra annotations key tolerated, same record as without" "code=$CODE a=[$ra] b=[$rb]"
  fi
}
caseR11

caseR12() {
  local before
  setup_case
  before=$(dir_listing "$RUN")
  run_rec "$(payload "" "$TUID" '{}' "$Q" Approve)"
  rec_inert "R12a: empty session_id writes nothing" "$RUN" "$before"
  run_rec "$(payload "$SID" "$TUID" '{"session_id":null}' "$Q" Approve)"
  rec_inert "R12b: missing session_id writes nothing" "$RUN" "$before"
  run_rec "$(payload "$SID" "" '{}' "$Q" Approve)"
  rec_inert "R12c: empty tool_use_id writes nothing" "$RUN" "$before"
  run_rec "$(payload "$SID" "$TUID" '{"tool_use_id":null}' "$Q" Approve)"
  rec_inert "R12d: missing tool_use_id writes nothing" "$RUN" "$before"
  run_rec 'not json at all {{{'
  rec_inert "R12e: garbage stdin writes nothing, exit 0" "$RUN" "$before"
  run_rec ''
  rec_inert "R12f: empty stdin writes nothing, exit 0" "$RUN" "$before"
  run_rec '[1,2,3]'
  rec_inert "R12g: non-object JSON writes nothing, exit 0" "$RUN" "$before"
  rec_control "R12-control: complete payload writes"
}
caseR12

# ---- checker ----

caseK1() {
  setup_case
  record_ok
  chk
  expect "K1: matching record and transcript passes" 0
  if [ -f "$RECPATH" ]; then
    pass "K1b: record stays without --consume"
  else
    fail "K1b: record stays without --consume" "record deleted"
  fi
  chk
  expect "K1c: second check without --consume still passes" 0

  setup_case
  record_ok "Approve (Recommended)"
  chk
  expect "K1d: Approve (Recommended) passes" 0
}
caseK1

caseK2() {
  setup_case
  record_ok
  chk --consume
  expect "K2a: --consume passes the first time" 0
  if [ ! -e "$RECPATH" ]; then
    pass "K2b: --consume deletes the record"
  else
    fail "K2b: --consume deletes the record" "record still present"
  fi
  chk --consume
  expect "K2c: second --consume refuses, record gone" 1 "no confirmation record" "consumed"
}
caseK2

caseK3() {
  setup_case
  record_ok
  edit_record "$RECPATH" "{\"answered_at\": $(($(date +%s) - 2000))}"
  chk
  expect "K3a: old answered_at expires under default max-age" 1 "expired"
  chk --max-age 5000
  expect "K3b: control, same record passes with a larger --max-age" 0

  setup_case
  record_ok
  edit_record "$RECPATH" "{\"answered_at\": $(($(date +%s) - 100))}"
  chk --max-age 50
  expect "K3c: --max-age 50 refuses a 100s old record" 1 "expired"
  chk --max-age 200
  expect "K3d: --max-age 200 accepts a 100s old record" 0

  setup_case
  record_ok
  edit_record "$RECPATH" "{\"answered_at\": $(($(date +%s) + 3600))}"
  chk
  expect "K3e: answered_at far in the future refuses" 1 "expired"
}
caseK3

caseK4() {
  setup_case
  record_ok Decline
  chk
  expect "K4a: non-approve answer refuses" 1 "not approved"
  setup_case
  record_ok "Approve it"
  chk
  expect "K4b: near-miss label refuses" 1 "not approved"
}
caseK4

caseK5() {
  setup_case
  record_ok
  edit_record "$RECPATH" '{"action":"some-other-action"}'
  chk
  expect "K5: record action differing from --action refuses naming action" 1 "action" "mismatch"
}
caseK5

caseK6() {
  setup_case
  record_ok
  run_check --run-dir "$RUN" --action "$ACTION" --repo other/repo --branch "$BRANCH" --pr "$PR"
  expect "K6: repo mismatch refuses naming repo" 1 "repo" "mismatch"
}
caseK6

caseK7() {
  setup_case
  record_ok
  run_check --run-dir "$RUN" --action "$ACTION" --repo "$REPO" --branch feature/other --pr "$PR"
  expect "K7: branch mismatch refuses naming branch" 1 "branch" "mismatch"
}
caseK7

caseK8() {
  setup_case
  record_ok
  run_check --run-dir "$RUN" --action "$ACTION" --repo "$REPO" --branch "$BRANCH" --pr 13
  expect "K8a: pr mismatch (13 vs 12) refuses naming pr" 1 "pr" "mismatch"
  run_check --run-dir "$RUN" --action "$ACTION" --repo "$REPO" --branch "$BRANCH" --pr none
  expect "K8b: pr none vs 12 refuses" 1 "pr" "mismatch"
}
caseK8

caseK9() {
  setup_case
  record_ok
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "toolu_different" "$Q" Approve
  chk
  expect "K9a: transcript lacking the tool_use_id refuses" 1 "transcript"

  setup_case
  record_ok
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" Decline
  chk
  expect "K9b: transcript with a different answer refuses" 1 "not in transcript"

  setup_case
  record_ok
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$(qtext "$ACTION" "$REPO" other-branch "$PR" "$RUN")" Approve
  chk
  expect "K9c: transcript answer for a different tag refuses" 1 "not in transcript"

  setup_case
  record_ok
  chk
  expect "K9-control: untampered transcript passes" 0
}
caseK9

caseK10() {
  setup_case
  chk
  expect "K10: no record refuses" 1 "no confirmation record" "consumed"
}
caseK10

caseK11() {
  setup_case
  record_ok
  printf '{not valid json' >"$RECPATH"
  chk
  expect "K11a: invalid JSON refuses saying invalid" 1 "invalid"
  printf '[1,2]' >"$RECPATH"
  chk
  expect "K11b: non-object JSON refuses (fail closed)" 1
  record_ok
  edit_record "$RECPATH" '{"answered_at":null}'
  chk
  expect "K11c: missing answered_at refuses (fail closed)" 1
  record_ok
  edit_record "$RECPATH" '{"tool_use_id":null}'
  chk
  expect "K11d: missing tool_use_id refuses (fail closed)" 1
  record_ok
  chk
  expect "K11-control: freshly recorded valid record passes" 0
}
caseK11

caseK12() {
  setup_case
  ACTION="comment-pr"
  RECPATH="$RUN/confirmations/$ACTION.json"
  Q=$(qtext "$ACTION" "$REPO" "$BRANCH" "$PR" "$RUN")
  record_ok
  chk
  expect "K12a: --action comment-pr passes" 0
  record_ok Decline
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" Decline
  chk
  expect "K12b: --action comment-pr refuses a non-approve" 1 "not approved"
  rm -f "$RECPATH"
  chk
  expect "K12c: --action comment-pr with no record refuses" 1 "no confirmation record"
}
caseK12

caseK13() {
  local planted
  setup_case
  record_ok
  planted=$(new_scratch)/planted.jsonl
  write_tr "$planted" "$TUID" "$Q" Approve
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "toolu_other" "$Q" Approve
  edit_record "$RECPATH" "{\"transcript_path\": \"$planted\"}"
  chk
  expect "K13a: record transcript_path is ignored, real transcript lacks the id" 1 "transcript"
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" Approve
  chk
  expect "K13b: control, real transcript with the id passes despite the extra field" 0
}
caseK13

caseK14() {
  setup_case
  record_ok
  write_tr "$HOME/.claude/projects/q/$SID.jsonl" "$TUID" "$Q" Approve
  chk
  expect "K14a: two transcripts for one session refuse as ambiguous" 1 "ambiguous transcript"
  rm -f "$HOME/.claude/projects/q/$SID.jsonl"
  chk
  expect "K14b: control, one transcript passes" 0
}
caseK14

caseK15() {
  setup_case
  record_ok
  write_tr "$HOME/.claude/projects/x.jsonl" "$TUID" "$Q" Approve
  edit_record "$RECPATH" '{"session_id":"../x"}'
  chk
  expect "K15a: session_id ../x refuses before any glob" 1

  setup_case
  record_ok
  write_tr "$HOME/.claude/projects/p/other-$SID.jsonl" "$TUID" "$Q" Approve
  rm -f "$HOME/.claude/projects/p/$SID.jsonl"
  edit_record "$RECPATH" '{"session_id":"*"}'
  chk
  expect "K15b: session_id * refuses before any glob" 1

  setup_case
  record_ok
  edit_record "$RECPATH" '{"session_id":"a b"}'
  chk
  expect "K15c: session_id with a space refuses" 1

  setup_case
  record_ok
  chk
  expect "K15-control: valid session_id passes" 0
}
caseK15

caseK16() {
  setup_case
  record_ok
  rm -f "$HOME/.claude/projects/p/$SID.jsonl"
  chk
  expect "K16: no transcript refuses naming transcript" 1 "transcript"
}
caseK16

caseKcfg() {
  local cfg saved_home
  setup_case
  record_ok
  rm -f "$HOME/.claude/projects/p/$SID.jsonl"
  cfg=$(new_scratch)
  write_tr "$cfg/projects/p/$SID.jsonl" "$TUID" "$Q" Approve
  CLAUDE_CONFIG_DIR="$cfg" chk
  expect "Kcfg-a: CLAUDE_CONFIG_DIR transcript root is used, K1 passes" 0

  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" Approve
  rm -rf "$cfg/projects"
  mkdir -p "$cfg/projects"
  CLAUDE_CONFIG_DIR="$cfg" chk
  expect "Kcfg-b: with CLAUDE_CONFIG_DIR set, the HOME transcript is not consulted" 1 "transcript"
  chk
  expect "Kcfg-c: control, CLAUDE_CONFIG_DIR unset uses HOME and passes" 0
}
caseKcfg

caseKargs() {
  setup_case
  record_ok
  run_check --action "$ACTION" --repo "$REPO" --branch "$BRANCH" --pr "$PR"
  expect "Kargs-a: missing --run-dir refuses" 1
  run_check --run-dir "$RUN" --repo "$REPO" --branch "$BRANCH" --pr "$PR"
  expect "Kargs-b: missing --action refuses" 1
  run_check --run-dir "$RUN" --action "$ACTION" --branch "$BRANCH" --pr "$PR"
  expect "Kargs-c: missing --repo refuses" 1
  run_check --run-dir "$RUN" --action "$ACTION" --repo "$REPO" --pr "$PR"
  expect "Kargs-d: missing --branch refuses" 1
  run_check --run-dir "$RUN" --action "$ACTION" --repo "$REPO" --branch "$BRANCH"
  expect "Kargs-e: missing --pr refuses" 1
  run_check --run-dir "relative/run" --action "$ACTION" --repo "$REPO" --branch "$BRANCH" --pr "$PR"
  expect "Kargs-f: relative --run-dir refuses" 1
  run_check --run-dir "$RUN" --action "../x" --repo "$REPO" --branch "$BRANCH" --pr "$PR"
  expect "Kargs-g: action violating the pattern refuses" 1
  run_check --run-dir "$RUN" --action "$ACTION" --repo "$REPO" --branch "$BRANCH" --pr "$PR" --bogus
  expect "Kargs-h: unknown flag refuses" 1
  chk
  expect "Kargs-control: complete valid args pass" 0
}
caseKargs

# ---- tool_use input check ----

caseT1() {
  setup_case
  record_ok
  chk
  expect "T1a: tool_use input without answers and matching result passes" 0

  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" Approve prefilled
  chk
  expect "T1b: tool_use input carrying answers refuses" 1 "confirm-check: refused"
  chk --consume
  expect "T1c: prefilled refusal also holds with --consume" 1 "confirm-check: refused"
  if [ -f "$RECPATH" ]; then
    pass "T1d: refused check does not consume the record"
  else
    fail "T1d: refused check does not consume the record" "record deleted"
  fi

  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" Approve clean
  chk
  expect "T1-control: clean tool_use passes again" 0
}
caseT1

caseT2() {
  setup_case
  record_ok
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" Approve notooluse
  chk
  expect "T2a: no tool_use entry in transcript refuses" 1
  chk --consume
  expect "T2b: no tool_use entry refuses with --consume" 1
  if [ -f "$RECPATH" ]; then
    pass "T2c: refusal leaves the record in place"
  else
    fail "T2c: refusal leaves the record in place" "record deleted"
  fi
  write_tr "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q" Approve clean
  chk
  expect "T2-control: with tool_use entry passes" 0
}
caseT2

caseT3() {
  setup_case
  record_ok
  python3 -c '
import json, sys
path, tuid, q = sys.argv[1:4]
use = {"type": "assistant", "message": {"role": "assistant", "content": [{"type": "tool_use", "id": "toolu_other", "name": "AskUserQuestion", "input": {"questions": [{"question": q}]}}]}}
with open(path) as f:
    lines = [l for l in f.read().splitlines() if l]
lines = [l for l in lines if "\"type\": \"assistant\"" not in l]
lines.insert(1, json.dumps(use))
with open(path, "w") as f:
    f.write("\n".join(lines) + "\n")
' "$HOME/.claude/projects/p/$SID.jsonl" "$TUID" "$Q"
  chk
  expect "T3: tool_use with a different id does not satisfy the check" 1
}
caseT3

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
