#!/usr/bin/env bash
# Contract test for agent-agnostic/skills/review-plan/scripts/validate-plan.sh
# (plan + spec.md sibling). Fixtures are synthetic, in mktemp dirs.
# Usage: bash tests/validate-plan.test.sh   (exit 0 = all passed)

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/skills/review-plan/scripts/validate-plan.sh"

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

OUT=""; ERR=""; CODE=0; COMBINED=""
run_validate() {
  local out_f err_f
  out_f=$(mktemp); err_f=$(mktemp)
  "$SCRIPT" "$@" </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f"); ERR=$(cat "$err_f")
  COMBINED="$OUT
$ERR"
  rm -f "$out_f" "$err_f"
}

fail_count() { printf '%s\n' "$COMBINED" | grep -c '^FAIL:'; }
fail_lines() { printf '%s\n' "$COMBINED" | grep '^FAIL:'; }
has_ok() { printf '%s\n' "$COMBINED" | grep -q '^OK:'; }

if bash -n "$SCRIPT" 2>/dev/null; then
  pass "00: bash -n validate-plan.sh"
else
  fail "00: bash -n validate-plan.sh" "syntax error or missing script"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

# ---------------------------------------------------------------------------
# Fixture pieces. Plan: S1..S3 cited by 1.1, 1.2, 2.1.
# ---------------------------------------------------------------------------
SYLLABUS='## Phase syllabus
- [ ] Phase 1: Alpha
  - [ ] 1.1: First alpha thing
  - [ ] 1.2: Second alpha thing (after: 1.1)
- [ ] Phase 2: Beta
  - [ ] 2.1: First beta thing (after: 1.2)'

# Per-fixture knobs, reset by reset_plan.
reset_plan() {
  P_PREAMBLE_EXTRA=""
  P_SYLLABUS="$SYLLABUS"
  P_S11='- **Specs:** S1'
  P_S12='- **Specs:** S2'
  P_S21='- **Specs:** S3'
  P_PHASE1_EXTRA=""
  P_TAIL_EXTRA=""
  P_SWAP_GOAL=0
}

build_plan() {
  local goal='## Goal & scope
In scope: alpha and beta. Out of scope: everything else.'
  local syl="$P_SYLLABUS"
  local head="# Sample Plan${P_PREAMBLE_EXTRA:+

$P_PREAMBLE_EXTRA}"
  local first="$syl" second="$goal"
  if [ "$P_SWAP_GOAL" -eq 1 ]; then first="$goal"; second="$syl"; fi
  printf '%s\n\n%s\n\n%s\n\n' "$head" "$first" "$second"
  cat <<EOF
## Stack & MAJOR versions
Bash 5, verified from this repo's tooling.

## Conventions to enforce
Keep fixtures minimal.

## Phase 1: Alpha
**1.1: First alpha thing**
Detail. Acceptance: exists. Tests: manual.
$P_S11

**1.2: Second alpha thing**
Detail. Acceptance: exists. Tests: manual.
$P_S12
${P_PHASE1_EXTRA:+
$P_PHASE1_EXTRA
}
## Phase 2: Beta
### 2.1 — First beta thing
Detail. Acceptance: exists. Tests: manual.
$P_S21

## Risks, open questions, decision points
None.
${P_TAIL_EXTRA:+
$P_TAIL_EXTRA
}
## Skill mapping
Not applicable.
EOF
}

ASK_L3='### Ask of record

**09-01-26:** Build the thing exactly as requested, verbatim.'
ASK_L6='###### Ask of record

**09-01-26:** Build the thing exactly as requested, verbatim.'
ASK_UPPER='### ASK OF RECORD

**09-01-26:** Build the thing exactly as requested, verbatim.'
ASK_EMPTY='### Ask of record

'
SPECS_HDR='| ID | Spec | Status |
|----|------|--------|'
ROWS_OK='| S1 | one | `open` |
| S2 | two | met |
| S3 | three | `met` |'
ROUNDS_HDR='| Date | Change | Result |
|------|--------|--------|'
ROUNDS_OK="$ROUNDS_HDR
| 09-01-26 | initial | ok |"

# Spec knobs, reset by reset_spec.
reset_spec() {
  S_ASK="$ASK_L3"
  S_SPECS="$SPECS_HDR
$ROWS_OK"
  S_ROUNDS="$ROUNDS_OK"
}

build_spec() {
  printf '# Spec: job\n\n%s\n\n## Specs\n\n%s\n\n## Rounds\n\n%s\n' \
    "$S_ASK" "$S_SPECS" "$S_ROUNDS"
}

# write_fixture <layout>: layout is plan-md | proposal | other.
# Sets PLAN_PATH and FIX_DIR; writes plan and spec at the contract paths.
write_fixture() {
  local layout="${1:-plan-md}" d
  d=$(new_scratch)
  FIX_DIR="$d"
  case "$layout" in
    plan-md)
      PLAN_PATH="$d/plan.md"; SPEC_PATH="$d/spec.md" ;;
    proposal)
      mkdir -p "$d/proposals"
      PLAN_PATH="$d/proposals/feat-01-01-26.md"
      SPEC_PATH="$d/proposals/feat-01-01-26.spec.md" ;;
    other)
      PLAN_PATH="$d/mywork.md"; SPEC_PATH="$d/mywork.spec.md" ;;
  esac
  build_plan >"$PLAN_PATH"
  build_spec >"$SPEC_PATH"
}

# expect_fails <name> <count> [phrase]: run on PLAN_PATH, assert exactly
# <count> FAIL lines, and (if given) that a FAIL line contains <phrase>.
expect_fails() {
  local name="$1" want="$2" phrase="${3:-}"
  run_validate "$PLAN_PATH"
  local got
  got="$(fail_count)"
  if [ "$got" -ne "$want" ]; then
    fail "$name" "want $want FAIL lines, got $got; combined=[$COMBINED]"
    return
  fi
  if [ "$want" -eq 0 ]; then
    if [ "$CODE" -eq 0 ] && has_ok; then pass "$name"
    else fail "$name" "code=$CODE combined=[$COMBINED]"; fi
    return
  fi
  if [ "$CODE" -eq 0 ]; then
    fail "$name" "exit 0 despite FAIL; combined=[$COMBINED]"
    return
  fi
  if [ -n "$phrase" ] && ! fail_lines | grep -qiF -- "$phrase"; then
    fail "$name" "no FAIL line contains [$phrase]; combined=[$COMBINED]"
    return
  fi
  pass "$name"
}

# ---------------------------------------------------------------------------
# Position control
# ---------------------------------------------------------------------------
reset_plan; reset_spec; write_fixture plan-md
expect_fails "P0: valid plan + spec -> exit 0, OK, no FAIL" 0

if printf '%s\n' "$COMBINED" | grep '^INFO:' | grep -qF "spec.md"; then
  pass "P0b: INFO faithfulness line names spec.md"
else
  fail "P0b: INFO faithfulness line names spec.md" "combined=[$COMBINED]"
fi

# ---------------------------------------------------------------------------
# Sibling path mapping (valid fixtures at each layout, plus a missing twin)
# ---------------------------------------------------------------------------
reset_plan; reset_spec; write_fixture proposal
expect_fails "M1: proposals/<id>.md + <id>.spec.md -> valid" 0

reset_plan; reset_spec; write_fixture other
expect_fails "M2: other <x>.md + <x>.spec.md -> valid" 0

reset_plan; reset_spec; write_fixture plan-md
expect_fails "M3: <dir>/plan.md + <dir>/spec.md -> valid" 0

reset_plan; reset_spec; write_fixture plan-md
rm -f "$SPEC_PATH"
build_spec >"$FIX_DIR/plan.spec.md"
expect_fails "M4: plan.md with only plan.spec.md (wrong sibling) -> one FAIL naming spec.md" 1 "spec.md"

reset_plan; reset_spec; write_fixture proposal
rm -f "$SPEC_PATH"
build_spec >"$FIX_DIR/proposals/spec.md"
expect_fails "M5: proposal with spec.md instead of <id>.spec.md -> one FAIL naming <id>.spec.md" 1 "feat-01-01-26.spec.md"

reset_plan; reset_spec; write_fixture other
rm -f "$SPEC_PATH"
build_spec >"$FIX_DIR/spec.md"
expect_fails "M6: other <x>.md with spec.md instead of <x>.spec.md -> one FAIL naming <x>.spec.md" 1 "mywork.spec.md"

# ---------------------------------------------------------------------------
# Missing spec
# ---------------------------------------------------------------------------
reset_plan; reset_spec; write_fixture plan-md
rm -f "$SPEC_PATH"
expect_fails "X1: missing spec -> exactly one FAIL naming expected path" 1 "spec.md"
reset_plan; reset_spec; write_fixture plan-md
expect_fails "X1-twin: spec present -> valid" 0

# ---------------------------------------------------------------------------
# Spec Ask of record
# ---------------------------------------------------------------------------
reset_plan; reset_spec; S_ASK="$ASK_EMPTY"; write_fixture plan-md
expect_fails "A1: empty spec Ask of record -> exactly one FAIL" 1

reset_plan; reset_spec; S_ASK=""; write_fixture plan-md
expect_fails "A2: no Ask of record heading in spec -> exactly one FAIL" 1

reset_plan; reset_spec; S_ASK="$ASK_L6"; write_fixture plan-md
expect_fails "A3: level-6 Ask of record heading accepted" 0

reset_plan; reset_spec; S_ASK="$ASK_UPPER"; write_fixture plan-md
expect_fails "A4: heading case-insensitive (ASK OF RECORD) accepted" 0

# ---------------------------------------------------------------------------
# Spec table
# ---------------------------------------------------------------------------
reset_plan; reset_spec; S_SPECS="$ROWS_OK"; write_fixture plan-md
expect_fails "T1: Specs table without header row -> exactly one FAIL" 1
reset_plan; reset_spec; write_fixture plan-md
expect_fails "T1-twin: header present -> valid" 0

reset_plan; reset_spec
S_SPECS="$SPECS_HDR
| S1 | one | open |
| S2 | two | done |
| S3 | three | met |"
write_fixture plan-md
expect_fails "T2: status 'done' -> exactly one FAIL" 1 "done"
reset_plan; reset_spec
S_SPECS="$SPECS_HDR
| S1 | one | open |
| S2 | two | met |
| S3 | three | met |"
write_fixture plan-md
expect_fails "T2-twin: status 'met' -> valid" 0

reset_plan; reset_spec
S_SPECS="$SPECS_HDR
| S1 | one | open |
| S2 | two | \`met |
| S3 | three | met |"
write_fixture plan-md
expect_fails "T3: lone-backtick status -> exactly one FAIL" 1
reset_plan; reset_spec
S_SPECS="$SPECS_HDR
| S1 | one | open |
| S2 | two | \`met\` |
| S3 | three | met |"
write_fixture plan-md
expect_fails "T3-twin: balanced-backtick status -> valid" 0

reset_plan; reset_spec
S_SPECS="$SPECS_HDR
| S1 | one | \`open\` |
| S2 | two | \`OPEN, user to pick\` |
| S3 | three | OPEN, user to pick |"
write_fixture plan-md
expect_fails "T4: bare and backticked 'OPEN, user to pick' and 'open' accepted" 0

reset_plan; reset_spec
S_SPECS="$SPECS_HDR
| S1 | one | open |
| S2 | two | met |
| S3 | three | dropped |"
write_fixture plan-md
expect_fails "D1: dropped row with no Rounds row naming it -> exactly one FAIL" 1 "S3"
reset_plan; reset_spec
S_SPECS="$SPECS_HDR
| S1 | one | open |
| S2 | two | met |
| S3 | three | \`dropped\` |"
S_ROUNDS="$ROUNDS_OK
| 09-02-26 | S3 dropped: out of scope | ok |"
write_fixture plan-md
expect_fails "D1-twin: dropped row with Rounds row naming S3 -> valid" 0

reset_plan; reset_spec
S_SPECS="$SPECS_HDR
$ROWS_OK
| S2 | duplicate | open |"
write_fixture plan-md
expect_fails "I1: duplicate spec ID -> exactly one FAIL" 1 "S2"
reset_plan; reset_spec; write_fixture plan-md
expect_fails "I1-twin: unique IDs -> valid" 0

reset_plan; reset_spec; S_ROUNDS=""; write_fixture plan-md
expect_fails "R1: no Rounds table header -> exactly one FAIL" 1
reset_plan; reset_spec; write_fixture plan-md
expect_fails "R1-twin: Rounds header present -> valid" 0

# ---------------------------------------------------------------------------
# Plan-side: ask lives in spec; citations; coverage
# ---------------------------------------------------------------------------
reset_plan; reset_spec
P_PREAMBLE_EXTRA='### Ask of record

**09-01-26:** Build the thing.'
write_fixture plan-md
expect_fails "N1: Ask of record heading in plan -> exactly one FAIL" 1
reset_plan; reset_spec; write_fixture plan-md
expect_fails "N1-twin: no ask heading in plan -> valid" 0

reset_plan; reset_spec; P_S11='- **Specs:** S1, S2'; P_S12=""; write_fixture plan-md
expect_fails "C1: detail block without Specs: line -> exactly one FAIL" 1 "1.2"
reset_plan; reset_spec; write_fixture plan-md
expect_fails "C1-twin: all blocks have Specs: -> valid" 0

reset_plan; reset_spec; P_S21='- **Specs:** S3, S9'; write_fixture plan-md
expect_fails "C2: cited unknown ID S9 -> exactly one FAIL" 1 "S9"
reset_plan; reset_spec; P_S21='- **Specs:** S3, S2'; write_fixture plan-md
expect_fails "C2-twin: cited IDs all exist -> valid" 0

reset_plan; reset_spec
S_SPECS="$SPECS_HDR
$ROWS_OK
| S4 | four | open |"
write_fixture plan-md
expect_fails "V1: uncited spec S4 -> exactly one FAIL" 1 "S4"
reset_plan; reset_spec
S_SPECS="$SPECS_HDR
$ROWS_OK
| S4 | four | open |"
P_TAIL_EXTRA='Not planned: S4 — deferred, out of scope.'
write_fixture plan-md
expect_fails "V1-twin: S4 on a Not planned: line -> valid" 0

reset_plan; reset_spec
S_SPECS="$SPECS_HDR
$ROWS_OK
| S12 | twelve | open |"
P_TAIL_EXTRA='Not planned: S12 — reason.'
write_fixture plan-md
expect_fails "V2: multi-digit ID S12 on Not planned: line -> valid" 0

# ---------------------------------------------------------------------------
# Regression: checks 1-5 (each otherwise-valid fixture, one mutation)
# ---------------------------------------------------------------------------
reset_plan; reset_spec; P_SWAP_GOAL=1; write_fixture plan-md
expect_fails "K1: syllabus not first section -> FAIL" 1 "syllabus"

reset_plan; reset_spec
P_SYLLABUS="$SYLLABUS
- [ ] Phase 3: Gamma"
write_fixture plan-md
expect_fails "K2: phase with no subphase -> FAIL" 1 "Phase 3"

reset_plan; reset_spec
P_SYLLABUS='## Phase syllabus
- [ ] Phase 1: Alpha
  - [ ] 1.1: First alpha thing
  - [ ] 1.2: Second alpha thing (after: 1.1)
  - [ ] 1.3: Orphan checkbox
- [ ] Phase 2: Beta
  - [ ] 2.1: First beta thing (after: 1.2)'
write_fixture plan-md
expect_fails "K3: syllabus checkbox with no detail block -> FAIL" 1 "1.3"

reset_plan; reset_spec
P_PHASE1_EXTRA='**1.4: Orphan detail**
No syllabus entry.
- **Specs:** S1'
write_fixture plan-md
expect_fails "K4: detail block with no syllabus checkbox -> FAIL" 1 "1.4"

reset_plan; reset_spec
P_SYLLABUS='## Phase syllabus
- [ ] Phase 1: Alpha
  - [ ] 1.1: First alpha thing
  - [ ] 1.2: Second alpha thing (after: 9.9)
- [ ] Phase 2: Beta
  - [ ] 2.1: First beta thing (after: 1.2)'
write_fixture plan-md
expect_fails "K5: (after:) names nonexistent id -> FAIL" 1 "9.9"

reset_plan; reset_spec
P_SYLLABUS='## Phase syllabus
- [ ] Phase 1: Alpha
  - [ ] 1.1: First alpha thing (after: 1.2)
  - [ ] 1.2: Second alpha thing (after: 1.1)
- [ ] Phase 2: Beta
  - [ ] 2.1: First beta thing (after: 1.2)'
write_fixture plan-md
expect_fails "K6: dependency cycle -> FAIL" 1

# ---------------------------------------------------------------------------
# Check 12: hook-editing plans need a pre-syllabus WARNING block
# ---------------------------------------------------------------------------
HOOK_S11='- **Files:** `agent-agnostic/hooks/foo.sh`
- **Specs:** S1'
HOOK_S21='- **Files:** `agent-specific/claude/settings.json`
- **Specs:** S3'
WARN_BOTH='> [!WARNING]
> This plan edits hooks: subphases 1.1, 2.1'
WARN_ONE='> [!WARNING]
> This plan edits hooks: subphases 1.1'
WARN_BAD='> [!WARNING]
> This plan edits hooks: subphases 1.1, 2.1, 9.9'

reset_plan; reset_spec; P_S11="$HOOK_S11"; write_fixture plan-md
expect_fails "H1: hook-editing plan without WARNING block -> FAIL" 1 "1.1"

reset_plan; reset_spec; P_S11="$HOOK_S11"; P_S21="$HOOK_S21"
P_PREAMBLE_EXTRA="$WARN_BOTH"; write_fixture plan-md
expect_fails "H2: hook + settings.json subphases, block lists both -> valid" 0

reset_plan; reset_spec; P_S11="$HOOK_S11"; P_S21="$HOOK_S21"
P_PREAMBLE_EXTRA="$WARN_BAD"; write_fixture plan-md
expect_fails "H3: block names nonexistent 9.9 -> FAIL" 1 "9.9"

reset_plan; reset_spec; P_S11="$HOOK_S11"; P_S21="$HOOK_S21"
P_PREAMBLE_EXTRA="$WARN_ONE"; write_fixture plan-md
expect_fails "H4: block omits hook-editing subphase 2.1 -> FAIL" 1 "2.1"

reset_plan; reset_spec; write_fixture plan-md
expect_fails "H5: no hook edits, no block -> valid" 0

REAL_PLAN="$REPO_ROOT/../backlog-triage/project-plans/backlog-triage-12-14-26/plan.md"
if [ -f "$REAL_PLAN" ]; then
  run_validate "$REAL_PLAN"
  if [ "$CODE" -eq 0 ] && [ "$(fail_count)" -eq 0 ]; then
    pass "H6: real backlog-triage plan validates"
  else
    fail "H6: real backlog-triage plan validates" "code=$CODE combined=[$COMBINED]"
  fi
fi

# ---------------------------------------------------------------------------
# Usage errors
# ---------------------------------------------------------------------------
run_validate
if [ "$CODE" -ne 0 ] && printf '%s\n' "$COMBINED" | grep -qF "usage: validate-plan.sh <plan-file>"; then
  pass "U1: no argument -> usage line"
else
  fail "U1: no argument -> usage line" "code=$CODE combined=[$COMBINED]"
fi

d=$(new_scratch)
run_validate "$d/no-such-plan.md"
if [ "$CODE" -ne 0 ] && printf '%s\n' "$COMBINED" | grep -qF "FAIL: plan file not found: $d/no-such-plan.md"; then
  pass "U2: missing plan file -> FAIL: plan file not found"
else
  fail "U2: missing plan file -> FAIL: plan file not found" "code=$CODE combined=[$COMBINED]"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
