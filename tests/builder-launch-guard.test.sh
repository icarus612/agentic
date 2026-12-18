#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/builder-launch-guard.sh.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/builder-launch-guard.sh"
SCRATCH_SH="$REPO_ROOT/agent-agnostic/hooks/resolve-scratch.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
BASE=$(mktemp -d)
trap 'rm -rf "$BASE"' EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

if bash -n "$SCRIPT" 2>/dev/null; then
  pass "00: bash -n builder-launch-guard.sh"
else
  fail "00: bash -n builder-launch-guard.sh" "syntax error or missing script"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

REPO="$BASE/repo"
WT="$BASE/wt"
git init -q "$REPO"
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$REPO" worktree add -q "$WT" -b lane 2>/dev/null
mkdir -p "$WT/.artifacts" "$WT/project-plans/x"
echo x >"$WT/.artifacts/progress-log.md"
echo plan >"$WT/project-plans/x/plan.md"
mkdir -p "$REPO/project-plans/x" "$BASE/plain"
echo plan >"$REPO/project-plans/x/plan.md"

OUT=""; ERR=""; CODE=0
run_hook() {
  local o e
  o=$(mktemp); e=$(mktemp)
  printf '%s' "$1" | "$SCRIPT" >"$o" 2>"$e"
  CODE=$?
  OUT=$(cat "$o"); ERR=$(cat "$e")
  rm -f "$o" "$e"
}

# payload <subagent_type> <prompt> <cwd> [extra-json-object]
payload() {
  python3 -c '
import json, sys
p = {"hook_event_name": "PreToolUse", "tool_name": "Agent",
     "tool_input": {"description": "lane", "prompt": sys.argv[2], "subagent_type": sys.argv[1]},
     "cwd": sys.argv[3]}
if len(sys.argv) > 4:
    p.update(json.loads(sys.argv[4]))
print(json.dumps(p))
' "$@"
}

plan_prompt() { printf 'Build the lane.\nplan: %s/project-plans/x/plan.md\n' "$1"; }
full_prompt() { printf 'lane-id: %s\nrun-dir: %s\n\n%s' "$1" "$2" "$(plan_prompt "$WT")"; }

expect_deny() {
  local label="$1"; shift
  if [ "$CODE" -eq 2 ] && printf '%s' "$ERR" | grep -qF -- "$1"; then
    pass "$label"
  else
    fail "$label" "expected rc 2 naming [$1], code=$CODE err=[$ERR]"
  fi
}
expect_silent() {
  if [ "$CODE" -eq 0 ] && [ -z "$ERR" ] && [ -z "$OUT" ]; then
    pass "$1"
  else
    fail "$1" "expected silent rc 0, code=$CODE out=[$OUT] err=[$ERR]"
  fi
}

run_hook "$(payload builder "$(plan_prompt "$WT")" "$BASE/plain")"
expect_deny "G1: in-run builder prompt with no lane-id/run-dir is denied" "lane-id"
if printf '%s' "$ERR" | grep -qF -- "run-dir:" && printf '%s' "$ERR" | grep -qF -- "build-dispatch.md"; then
  pass "G1b: stderr names both required forms and the template"
else
  fail "G1b: stderr names both required forms and the template" "err=[$ERR]"
fi

run_hook "$(payload builder "$(printf 'run-dir: %s/.artifacts\n%s' "$WT" "$(plan_prompt "$WT")")" "$BASE/plain")"
expect_deny "G2: missing lane-id" "lane-id"

run_hook "$(payload builder "$(printf 'lane-id: l1\n%s' "$(plan_prompt "$WT")")" "$BASE/plain")"
expect_deny "G3: missing run-dir" "run-dir"

run_hook "$(payload builder "$(printf 'lane-id: l1\nrun-dir: .artifacts\n%s' "$(plan_prompt "$WT")")" "$BASE/plain")"
expect_deny "G4: relative run-dir" "run-dir"

for bad in lane1 L1; do
  run_hook "$(payload builder "$(full_prompt "$bad" "$WT/.artifacts")" "$BASE/plain")"
  expect_deny "G5: malformed lane-id [$bad]" "lane-id"
done

run_hook "$(payload builder "$(full_prompt l1 "$BASE/plain")" "$BASE/plain")"
expect_deny "G6: run-dir without progress-log.md" "progress-log.md"

run_hook "$(payload builder "Build the lane." "$WT")"
expect_deny "G7: in a run only by cwd" "lane-id"

run_hook "$(payload builder "$(full_prompt l1 "$WT/.artifacts")" "$WT")"
expect_silent "G8: complete prompt passes"

for st in coder Explore general-purpose planner ""; do
  run_hook "$(payload "$st" "$(plan_prompt "$WT")" "$WT")"
  expect_silent "G9: subagent_type [$st] passes"
done

run_hook "$(payload builder "$(plan_prompt "$BASE/plain")" "$BASE/plain")"
expect_silent "G10: outside a run passes"

run_hook "$(payload builder "$(plan_prompt "$WT")" "$WT" '{"agent_id":"a1"}')"
expect_silent "G11: launch from a subagent passes"

run_hook 'not json {{{'
expect_silent "G12a: garbage input"
run_hook ''
expect_silent "G12b: empty input"
run_hook '[1,2]'
expect_silent "G12c: non-object input"

(cd "$REPO" && "$SCRATCH_SH" --slug g13 --runid r1 >/dev/null 2>&1)
if [ ! -f "$REPO/.artifacts/progress-log.md" ]; then
  fail "G13 setup: resolve-scratch.sh seeded the chat-run marker" "missing"
fi
run_hook "$(payload builder "$(plan_prompt "$REPO")" "$REPO")"
expect_silent "G13: main checkout with a chat-run marker passes"

run_hook "$(payload builder "$(plan_prompt "$WT")" "$WT")"
expect_deny "G13 control: same prompt moved to the linked worktree is denied" "lane-id"

PLANS_BASE=$(mktemp -d)
git -C "$REPO" worktree add -q "$PLANS_BASE/wt2" -b plans-lane 2>/dev/null
mkdir -p "$PLANS_BASE/wt2/.artifacts"
echo x >"$PLANS_BASE/wt2/.artifacts/progress-log.md"
P="$PLANS_BASE/wt2"
launch() { run_hook "$(payload builder "$(printf 'lane-id: l1\nrun-dir: %s/.artifacts\nbuild it' "$P")" "$P")"; }

launch
expect_deny "G14: run with no plans dir at all is denied" "no approved plan"

mkdir -p "$P/project-plans/proposals"
echo plan >"$P/project-plans/proposals/x-01-01-26.md"
launch
expect_deny "G15: run with only a proposal is denied" "no approved plan"
if printf '%s' "$ERR" | grep -qF -- "plan-lifecycle.sh promote"; then
  pass "G15b: the refusal names plan-lifecycle.sh promote"
else
  fail "G15b: the refusal names plan-lifecycle.sh promote" "err=[$ERR]"
fi

mkdir -p "$P/project-plans/completed"
echo plan >"$P/project-plans/completed/x-01-01-26.md"
echo plan >"$P/project-plans/completed/plan.md"
launch
expect_deny "G16: run with only a completed plan is denied" "no approved plan"

mkdir -p "$P/project-plans/x-01-01-26"
echo plan >"$P/project-plans/x-01-01-26/plan.md"
launch
expect_silent "G17: run with a promoted plan passes"

rm -rf "$PLANS_BASE"

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
