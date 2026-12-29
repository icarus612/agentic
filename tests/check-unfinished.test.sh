#!/usr/bin/env bash
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/skills/review-pr/scripts/check-unfinished.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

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

OUT=""; CODE=0
run_check() {
  OUT=$(bash "$SCRIPT" "$@" </dev/null 2>&1)
  CODE=$?
}

has_line() { printf '%s\n' "$OUT" | grep -qE "$1"; }
last_line() { printf '%s\n' "$OUT" | tail -n 1; }
fail_count() { printf '%s\n' "$OUT" | grep -c '^FAIL:'; }

expect() {
  local name="$1" want_code="$2"
  shift 2
  local p
  if [ "$CODE" -ne "$want_code" ]; then
    fail "$name" "exit $CODE, wanted $want_code; out: $OUT"
    return
  fi
  for p in "$@"; do
    if ! has_line "$p"; then
      fail "$name" "missing /$p/; out: $OUT"
      return
    fi
  done
  pass "$name"
}

expect_absent() {
  local name="$1" p="$2"
  if has_line "$p"; then
    fail "$name" "unexpected /$p/; out: $OUT"
  else
    pass "$name"
  fi
}

DEFAULT_ASK='**12-01-26** — Build the widget and keep the old export format working.'

# write_spec <plan-dir> <specs-rows> <rounds-rows> [ask-text]
write_spec() {
  local dir="$1" specs="$2" rounds="$3" ask="${4:-$DEFAULT_ASK}"
  mkdir -p "$dir"
  {
    printf '# Spec: x\n\n### Ask of record\n\n%s\n\n' "$ask"
    printf '## Specs\n\n| ID | Spec | Status |\n|----|------|--------|\n'
    [ -n "$specs" ] && printf '%s\n' "$specs"
    printf '\n## Rounds\n\n| Date | Change | Result |\n|------|--------|--------|\n'
    [ -n "$rounds" ] && printf '%s\n' "$rounds"
  } >"$dir/spec.md"
}

# mk_plan <specs-rows> <rounds-rows> [ask-text]; sets ROOT, PLAN, PROPS
mk_plan() {
  ROOT=$(new_scratch)
  PLAN="$ROOT/plans/my-plan-12-16-26"
  PROPS="$ROOT/plans/proposals"
  mkdir -p "$PROPS"
  write_spec "$PLAN" "$1" "$2" "${3:-$DEFAULT_ASK}"
}

tree_sum() {
  (cd "$1" && find . | sort && find . -type f -print0 | sort -z | xargs -0 md5sum) | md5sum
}

if bash -n "$SCRIPT" 2>/dev/null; then
  pass "00: bash -n check-unfinished.sh"
else
  fail "00: bash -n check-unfinished.sh" "syntax error or missing"
fi

# 01 no dropped row
mk_plan '| S1 | Do a | `met` |
| S2 | Do b | `open` |' ''
run_check "$PLAN"
expect "01: no dropped row" 0 '^OK: 0 dropped, 0 saved, 0 declined$'

# 02 saved in standing file
mk_plan '| S1 | Do a | `dropped` |' ''
printf -- '- thing\n  Saved from: my-plan-12-16-26 S1\n' >"$PROPS/unfinished-items.md"
run_check "$PLAN"
expect "02: saved in standing unfinished-items.md" 0 '^SAVED: S1 .*unfinished-items\.md' '^OK: 1 dropped, 1 saved, 0 declined$'

# 03 saved in a proposal
mk_plan '| S1 | Do a | `dropped` |' ''
printf '# other proposal\n\nSaved from: my-plan-12-16-26 S1\n' >"$PROPS/other-thing-12-16-26.md"
run_check "$PLAN"
expect "03: saved in a proposal" 0 '^SAVED: S1 .*other-thing-12-16-26\.md' '^OK: 1 dropped, 1 saved, 0 declined$'

# 04 saved in known-issues file
mk_plan '| S1 | Do a | `dropped` |' ''
KI="$ROOT/known-issues.md"
printf '## Known\n- bug. Saved from: my-plan-12-16-26 S1\n' >"$KI"
run_check "$PLAN" "$KI"
expect "04: saved in known-issues file" 0 '^SAVED: S1 .*known-issues\.md' '^OK: 1 dropped, 1 saved, 0 declined$'

# 05 dropped and saved nowhere
mk_plan '| S1 | Do a | `dropped` |' ''
run_check "$PLAN"
expect "05: dropped, saved nowhere" 1 '^FAIL: S1 was dropped but is not saved anywhere'
if [ "$(fail_count)" -ge 1 ]; then pass "05b: FAIL printed"; else fail "05b: FAIL printed" "$OUT"; fi

# 06 two dropped, one saved
mk_plan '| S1 | Do a | `dropped` |
| S2 | Do b | `dropped` |' ''
printf 'Saved from: my-plan-12-16-26 S1\n' >"$PROPS/unfinished-items.md"
run_check "$PLAN"
expect "06: two dropped, one saved" 1 '^SAVED: S1 ' '^FAIL: S2 was dropped but is not saved anywhere'
expect_absent "06b: S1 not named in FAIL" '^FAIL: S1 '

# 07 S1 vs S10
mk_plan '| S1 | Do a | `dropped` |' ''
printf 'Saved from: my-plan-12-16-26 S10\n' >"$PROPS/unfinished-items.md"
run_check "$PLAN"
expect "07: S10 line does not satisfy S1" 1 '^FAIL: S1 was dropped but is not saved anywhere'

# 08 other plan id
mk_plan '| S1 | Do a | `dropped` |' ''
printf 'Saved from: another-plan-01-01-26 S1\n' >"$PROPS/unfinished-items.md"
run_check "$PLAN"
expect "08: other plan id does not satisfy" 1 '^FAIL: S1 was dropped but is not saved anywhere'

# 09 declined, quote in ask
mk_plan '| S1 | Do a | `dropped` |' '| 12-02-26 | S1 dropped: declined: "keep the old export format" | ok |'
run_check "$PLAN"
expect "09: quote in ask passes" 0 '^DECLINED: S1$' '^OK: 1 dropped, 0 saved, 1 declined$'

# 10 declined, quote not in ask
mk_plan '| S1 | Do a | `dropped` |' '| 12-02-26 | S1 dropped: declined: "ship it on mars" | ok |'
run_check "$PLAN"
expect "10: quote not in ask fails" 1 '^FAIL: S1 was dropped but is not saved anywhere'

# 11 quote spanning a line break in the ask
mk_plan '| S1 | Do a | `dropped` |' '| 12-02-26 | S1 dropped: declined: "keep the old export format" | ok |' '**12-01-26** — Build the widget and keep the
old   export
format working.'
run_check "$PLAN"
expect "11: quote spanning line break passes" 0 '^DECLINED: S1$' '^OK: 1 dropped, 0 saved, 1 declined$'

# 12 plain reason without declined:
mk_plan '| S1 | Do a | `dropped` |' '| 12-02-26 | S1 dropped: not needed anymore | ok |'
run_check "$PLAN"
expect "12: plain reason fails" 1 '^FAIL: S1 was dropped but is not saved anywhere'

# 13 no spec.md
ROOT=$(new_scratch)
mkdir -p "$ROOT/plans/my-plan-12-16-26" "$ROOT/plans/proposals"
run_check "$ROOT/plans/my-plan-12-16-26"
expect "13: no spec.md" 0 '^INFO: no spec\.md, check by hand'

# 14 missing folder
ROOT=$(new_scratch)
run_check "$ROOT/plans/nope-12-16-26"
expect "14: missing folder" 1 '^FAIL:'

# 15 spec with no rows
mk_plan '' ''
run_check "$PLAN"
expect "15: spec with no S rows" 1 '^FAIL:'

# 16 folder unchanged
mk_plan '| S1 | Do a | `dropped` |
| S2 | Do b | `dropped` |' '| 12-02-26 | S2 dropped: declined: "keep the old export format" | ok |'
printf 'Saved from: my-plan-12-16-26 S1\n' >"$PROPS/unfinished-items.md"
before=$(tree_sum "$ROOT")
run_check "$PLAN"
after=$(tree_sum "$ROOT")
if [ "$before" = "$after" ] && [ "$CODE" -eq 0 ]; then
  pass "16: folder unchanged after run"
else
  fail "16: folder unchanged after run" "code=$CODE same=$([ "$before" = "$after" ] && echo y || echo n); out: $OUT"
fi

# 17 backticked and unbackticked dropped
mk_plan '| S1 | Do a | `dropped` |
| S2 | Do b | dropped |
| S3 | Do c | `met` |' ''
printf 'Saved from: my-plan-12-16-26 S1\nSaved from: my-plan-12-16-26 S2\n' >"$PROPS/unfinished-items.md"
run_check "$PLAN"
expect "17: backticked and bare dropped both recognized" 0 '^SAVED: S1 ' '^SAVED: S2 ' '^OK: 2 dropped, 2 saved, 0 declined$'

HEAD_ASK='**12-01-26** — Intro line.
# Ask: title
Build the widget and keep the old export format working.'

# 18 quote below an inner heading
mk_plan '| S1 | Do a | `dropped` |' '| 12-02-26 | S1 dropped: declined: "keep the old export format" | ok |' "$HEAD_ASK"
run_check "$PLAN"
expect "18: quote below inner # heading passes" 0 '^DECLINED: S1$' '^OK: 1 dropped, 0 saved, 1 declined$'

# 19 quote below a ## sub heading
mk_plan '| S1 | Do a | `dropped` |' '| 12-02-26 | S1 dropped: declined: "keep the old export format" | ok |' '**12-01-26** — Intro line.
# Ask: title
First part of the ask.
## Sub
Build the widget and keep the old export format working.'
run_check "$PLAN"
expect "19: quote below ## sub heading passes" 0 '^DECLINED: S1$' '^OK: 1 dropped, 0 saved, 1 declined$'

# 20 inner headings, quote not in ask
mk_plan '| S1 | Do a | `dropped` |' '| 12-02-26 | S1 dropped: declined: "ship it on mars" | ok |' '**12-01-26** — Intro line.
# Ask: title
First part.
## Sub
Build the widget and keep the old export format working.'
run_check "$PLAN"
expect "20: inner headings, quote not in ask fails" 1 '^FAIL: S1 was dropped but is not saved anywhere'

# 21 quote only in the Specs table row text
mk_plan '| S1 | Must ship it on mars | `dropped` |' '| 12-02-26 | S1 dropped: declined: "ship it on mars" | ok |'
run_check "$PLAN"
expect "21: quote only in Specs row fails" 1 '^FAIL: S1 was dropped but is not saved anywhere'

# 22 quote only in another Rounds row's text
mk_plan '| S1 | Do a | `dropped` |' '| 12-01-26 | planned to ship it on mars | ok |
| 12-02-26 | S1 dropped: declined: "ship it on mars" | ok |'
run_check "$PLAN"
expect "22: quote only in other Rounds text fails" 1 '^FAIL: S1 was dropped but is not saved anywhere'

echo
echo "passed: $TOTAL_PASS, failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
