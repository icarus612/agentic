#!/usr/bin/env bash
# plan-lifecycle.test.sh
#
# SYNOPSIS
#   bash tests/plan-lifecycle.test.sh
#
# DESCRIPTION
#   Blind contract test for agent-agnostic/hooks/plan-lifecycle.sh, written from
#   the contract text alone (contracts/l2.md, Packet 1 + Packet 1t). Builds a
#   throwaway git-tracked fixture tree under mktemp, exercises every
#   subcommand's guards and success paths, and asserts on exit codes,
#   stdout/stderr contents, and filesystem/git state. Never reads the script
#   under test's source.
#
# EXIT CODES
#   0  every case passed
#   1  at least one case failed (or the bash -n sanity precondition failed)
#
# Runnable with no arguments from any working directory.

set -uo pipefail

# ---------------------------------------------------------------------------
# Locate the script under test relative to this file's own location.
# ---------------------------------------------------------------------------
SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/agent-agnostic/hooks/plan-lifecycle.sh"

# ---------------------------------------------------------------------------
# Bookkeeping
# ---------------------------------------------------------------------------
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

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

# run_script <args...> -- invokes $SCRIPT, sets globals OUT / ERR / CODE.
OUT=""
ERR=""
CODE=0
run_script() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  "$SCRIPT" "$@" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# tree_fingerprint <dir> -- structure + content fingerprint for dry-run checks.
tree_fingerprint() {
  local dir="$1"
  { find "$dir" -mindepth 1 | LC_ALL=C sort; find "$dir" -type f -exec md5sum {} \; | LC_ALL=C sort; } | md5sum | awk '{print $1}'
}

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

# ---------------------------------------------------------------------------
# Fixture builders
# ---------------------------------------------------------------------------

# build_full_fixture <dir> -- the required fixture tree from the contract,
# git-init'd and committed so git mv/git rm are exercised for real.
build_full_fixture() {
  local dir="$1" pd
  pd="$dir/project-plans"
  mkdir -p "$pd/proposals" "$pd/completed"

  # promote-a + sibling
  cat >"$pd/proposals/promote-a-01-01-26.md" <<'EOF'
# Promote A Plan

## Phase syllabus
- [ ] Phase 1: Something
  - [ ] 1.1: First subphase
EOF
  cat >"$pd/proposals/promote-a-01-01-26.plan-review.md" <<'EOF'
# Plan review for Promote A

verdict: tentative
next: proceed

Some review text.
EOF

  # complete-b: all subphases checked
  mkdir -p "$pd/complete-b-01-01-26"
  cat >"$pd/complete-b-01-01-26/plan.md" <<'EOF'
# Complete B Plan

## Phase syllabus
- [x] Phase 1: Something
  - [x] 1.1: First subphase
  - [done] 1.2: Second subphase

## Phase 1: Something
Detail text.
EOF

  # incomplete-c: one unchecked subphase
  mkdir -p "$pd/incomplete-c-01-01-26"
  cat >"$pd/incomplete-c-01-01-26/plan.md" <<'EOF'
# Incomplete C Plan

## Phase syllabus
- [ ] Phase 1: Something
  - [x] 1.1: First subphase
  - [ ] 1.2: Second subphase

## Phase 1: Something
Detail text.
EOF

  # alldropped-d: every subphase dropped, zero shipped
  mkdir -p "$pd/alldropped-d-01-01-26"
  cat >"$pd/alldropped-d-01-01-26/plan.md" <<'EOF'
# All Dropped D Plan

## Phase syllabus
- [dropped] Phase 1: Something
  - [dropped] 1.1: First subphase
  - [dropped] 1.2: Second subphase

## Phase 1: Something
Detail text.
EOF

  # alldropped-with-one-e: same shape, one [x] among the drops
  mkdir -p "$pd/alldropped-with-one-e-01-01-26"
  cat >"$pd/alldropped-with-one-e-01-01-26/plan.md" <<'EOF'
# All Dropped With One E Plan

## Phase syllabus
- [dropped] Phase 1: Something
  - [dropped] 1.1: First subphase
  - [x] 1.2: Second subphase
  - [dropped] 1.3: Third subphase

## Phase 1: Something
Detail text.
EOF

  # diagnose-f: no syllabus checkbox lines at all
  mkdir -p "$pd/diagnose-f-01-01-26"
  cat >"$pd/diagnose-f-01-01-26/plan.md" <<'EOF'
# Diagnose F Report

## Findings
Prose only, no syllabus checkboxes here. This is a diagnose-shaped report.
EOF

  # completed/archived-g: pre-existing archived plan
  cat >"$pd/completed/archived-g-01-01-26.md" <<'EOF'
# Archived G Plan

## Phase syllabus
- [x] Phase 1: Something
  - [x] 1.1: First subphase

## Phase 1: Something
Detail text.
EOF

  # successor-names-h: mentions superseded-i-01-01-26
  cat >"$pd/proposals/successor-names-h-01-01-26.md" <<'EOF'
# Successor Names H

This plan supersedes superseded-i-01-01-26 with a new approach.
EOF

  # successor-silent-j: mentions no plan-id at all
  cat >"$pd/proposals/successor-silent-j-01-01-26.md" <<'EOF'
# Successor Silent J

This document does not mention any prior plan by name.
EOF

  # supersede targets
  cat >"$pd/proposals/superseded-i-01-01-26.md" <<'EOF'
# Superseded I Plan

This proposal is being superseded.
EOF
  cat >"$pd/proposals/superseded-k-01-01-26.md" <<'EOF'
# Superseded K Plan

This proposal's successor never names it.
EOF

  # layout violation #1: loose file at plans-dir root
  cat >"$pd/stray-notes.md" <<'EOF'
Stray notes that should not be here.
EOF

  # layout violation #2: plan-id-shaped dir with an unrecognized extra file
  mkdir -p "$pd/stray-plan-l-01-01-26"
  cat >"$pd/stray-plan-l-01-01-26/plan.md" <<'EOF'
# Stray Plan L

Just a plan.
EOF
  cat >"$pd/stray-plan-l-01-01-26/notes.txt" <<'EOF'
Unexpected extra file that does not belong in a plan dir.
EOF

  git -C "$dir" init -q
  git -C "$dir" config user.email "plan-lifecycle-test@example.com"
  git -C "$dir" config user.name "plan-lifecycle-test"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m fixture
}

# build_legacy_fixture <dir> -- flat legacy layout, no proposals/completed.
build_legacy_fixture() {
  local dir="$1" pd
  pd="$dir/project-plans"
  mkdir -p "$pd"
  cat >"$pd/legacy-a-01-01-26.md" <<'EOF'
# Legacy A Plan (flat layout)
EOF
  cat >"$pd/legacy-b-02-02-26.md" <<'EOF'
# Legacy B Plan (flat layout)
EOF
}

# build_clean_fixture <dir> -- fully conformant tree.
build_clean_fixture() {
  local dir="$1" pd
  pd="$dir/project-plans"
  mkdir -p "$pd/proposals" "$pd/completed" "$pd/good-plan-01-01-26"
  cat >"$pd/good-plan-01-01-26/plan.md" <<'EOF'
# Good Plan

## Phase syllabus
- [x] Phase 1: Something
  - [x] 1.1: First subphase

## Phase 1: Something
Detail text.
EOF
}

# build_dupe_fixture <dir> -- same plan-id present in both proposals/ and
# completed/ simultaneously (plan AC5, third layout-violation scenario).
build_dupe_fixture() {
  local dir="$1" pd
  pd="$dir/project-plans"
  mkdir -p "$pd/proposals" "$pd/completed"
  cat >"$pd/proposals/dupe-a-01-01-26.md" <<'EOF'
# Dupe A Plan (proposals copy)
EOF
  cat >"$pd/completed/dupe-a-01-01-26.md" <<'EOF'
# Dupe A Plan (completed copy)
EOF
}

# build_adopt_fixture <dir> -- fixture tree for the `adopt` subcommand
# (contract l5.md, Packet 1t), git-init'd and committed so `explored_at`
# derivation (git log -1 -- <source>) has real history to read.
build_adopt_fixture() {
  local dir="$1" pd
  pd="$dir/project-plans"
  mkdir -p "$pd"

  # gated-src: qualifying gate record -- last round is ready/proceed.
  mkdir -p "$pd/gated-src-01-01-26"
  cat >"$pd/gated-src-01-01-26/plan.md" <<'EOF'
# Gated Src Plan

## Phase syllabus
- [ ] Phase 1: Do the thing
  - [ ] 1.1: First subphase

## Phase 1: Do the thing
Detail text for subphase 1.1.
EOF
  cat >"$pd/gated-src-01-01-26/plan-review.md" <<'EOF'
# Plan review for Gated Src

## Round 1 — 08-01-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 0
```

## Round 2 — 08-02-26

```
verdict: ready
next: proceed
blocking: 0
non-blocking: 0
```
EOF

  # ungated-src: same plan shape, no review record beside it at all.
  mkdir -p "$pd/ungated-src-01-01-26"
  cat >"$pd/ungated-src-01-01-26/plan.md" <<'EOF'
# Ungated Src Plan

## Phase syllabus
- [ ] Phase 1: Do the thing
  - [ ] 1.1: First subphase

## Phase 1: Do the thing
Detail text for subphase 1.1.
EOF

  # rejected-src: a valid (schema-passing) review record whose last round is
  # a rejection -- must NOT count as a qualifying gate approval.
  mkdir -p "$pd/rejected-src-01-01-26"
  cat >"$pd/rejected-src-01-01-26/plan.md" <<'EOF'
# Rejected Src Plan

## Phase syllabus
- [ ] Phase 1: Do the thing
  - [ ] 1.1: First subphase

## Phase 1: Do the thing
Detail text for subphase 1.1.
EOF
  cat >"$pd/rejected-src-01-01-26/plan-review.md" <<'EOF'
# Plan review for Rejected Src

## Round 1 — 08-01-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 0
```

- [blocking] something is fundamentally broken
EOF

  # anchored-src: leading front-matter with an anchors: block (two items)
  # plus one unrelated top-level key, above a plan-format body. No review
  # record beside it -- callers exercising this fixture must pass
  # --assume-gated to get past the gate guard.
  mkdir -p "$pd/anchored-src-01-01-26"
  cat >"$pd/anchored-src-01-01-26/plan.md" <<'EOF'
---
owner: someone-else
anchors:
  - anchor-one
  - anchor-two
---
# Anchored Src Plan

## Phase syllabus
- [ ] Phase 1: Do the thing
  - [ ] 1.1: First subphase

## Phase 1: Do the thing
Detail text for subphase 1.1.
EOF

  git -C "$dir" init -q
  git -C "$dir" config user.email "plan-lifecycle-test@example.com"
  git -C "$dir" config user.name "plan-lifecycle-test"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m "adopt fixture"
}

# build_f2_fixture <dir> -- fixture for the F2 regression (contract l3.md,
# Packet 2): archive on a plan dir where git mv/git rm removes the dir's
# LAST entry before remove_empty_dir runs against it. Two plan dirs, same
# shape (plan.md, all-checked syllabus, plus plan-review.md and
# code-review.md so removal of the last entry is exercised):
#   - f2-tracked-01-01-26   -- created and populated BEFORE the commit, so
#                              all three files are git-tracked and
#                              archive's git mv/git rm path runs for real.
#   - f2-untracked-01-01-26 -- created AFTER the commit, so nothing in it
#                              is tracked and archive falls back to plain
#                              mv/rm instead.
build_f2_fixture() {
  local dir="$1" pd
  pd="$dir/project-plans"
  mkdir -p "$pd/proposals" "$pd/completed"

  # f2-tracked: plan.md + two records, populated before the commit below.
  mkdir -p "$pd/f2-tracked-01-01-26"
  cat >"$pd/f2-tracked-01-01-26/plan.md" <<'EOF'
# F2 Tracked Plan

## Phase syllabus
- [x] Phase 1: Something
  - [x] 1.1: First subphase
  - [done] 1.2: Second subphase

## Phase 1: Something
Detail text.
EOF
  cat >"$pd/f2-tracked-01-01-26/plan-review.md" <<'EOF'
# Plan review for F2 Tracked

Some review text.
EOF
  cat >"$pd/f2-tracked-01-01-26/code-review.md" <<'EOF'
# Code review for F2 Tracked

Some review text.
EOF

  git -C "$dir" init -q
  git -C "$dir" config user.email "plan-lifecycle-test@example.com"
  git -C "$dir" config user.name "plan-lifecycle-test"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m fixture

  # f2-untracked: same shape, populated AFTER the commit -- untracked.
  mkdir -p "$pd/f2-untracked-01-01-26"
  cat >"$pd/f2-untracked-01-01-26/plan.md" <<'EOF'
# F2 Untracked Plan

## Phase syllabus
- [x] Phase 1: Something
  - [x] 1.1: First subphase
  - [done] 1.2: Second subphase

## Phase 1: Something
Detail text.
EOF
  cat >"$pd/f2-untracked-01-01-26/plan-review.md" <<'EOF'
# Plan review for F2 Untracked

Some review text.
EOF
  cat >"$pd/f2-untracked-01-01-26/code-review.md" <<'EOF'
# Code review for F2 Untracked

Some review text.
EOF
}

# ---------------------------------------------------------------------------
# Case 1: bash -n sanity precondition
# ---------------------------------------------------------------------------
if bash -n "$SCRIPT" 2>/tmp/plan-lifecycle-syntax-err.$$; then
  pass "01: bash -n \$SCRIPT exits 0 (AC1)"
else
  syntax_err=$(cat /tmp/plan-lifecycle-syntax-err.$$ 2>/dev/null)
  rm -f /tmp/plan-lifecycle-syntax-err.$$
  fail "01: bash -n \$SCRIPT exits 0 (AC1)" "syntax error: $syntax_err"
  echo "01 failed: nothing else can be trusted, stopping."
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
rm -f /tmp/plan-lifecycle-syntax-err.$$

# ---------------------------------------------------------------------------
# Main fixture tree: cases 2-14 run sequentially against the same tree,
# each case depending only on state left behind by the ones before it.
# ---------------------------------------------------------------------------
scratch=$(new_scratch)
plans_dir="$scratch/project-plans"
build_full_fixture "$scratch"

common_flags=(--root "$scratch" --plans-dir "$plans_dir")

# --- Case 02: promote with a .plan-review.md sibling (AC4) -----------------
run_script promote "$plans_dir/proposals/promote-a-01-01-26.md" "${common_flags[@]}"
expected_out="$plans_dir/promote-a-01-01-26/plan.md"
if [ "$CODE" -eq 0 ] \
   && [ "$OUT" = "$expected_out" ] \
   && [ -f "$plans_dir/promote-a-01-01-26/plan.md" ] \
   && [ -f "$plans_dir/promote-a-01-01-26/plan-review.md" ] \
   && [ ! -e "$plans_dir/proposals/promote-a-01-01-26.md" ] \
   && [ ! -e "$plans_dir/proposals/promote-a-01-01-26.plan-review.md" ]; then
  pass "02: promote with plan-review sibling moves both, prints exact path (AC4)"
else
  fail "02: promote with plan-review sibling moves both, prints exact path (AC4)" \
    "code=$CODE out=[$OUT] expected_out=[$expected_out] err=[$ERR]"
fi

# --- Case 03: promote again on the now-consumed source (guard) -------------
run_script promote "$plans_dir/proposals/promote-a-01-01-26.md" "${common_flags[@]}"
if [ "$CODE" -ne 0 ]; then
  pass "03: promote on an already-consumed source exits nonzero"
else
  fail "03: promote on an already-consumed source exits nonzero" "code=$CODE out=[$OUT]"
fi

# --- Case 04: archive a fully-shipped plan (AC1 baseline) ------------------
run_script archive "$plans_dir/complete-b-01-01-26" "${common_flags[@]}"
if [ "$CODE" -eq 0 ] \
   && [ -f "$plans_dir/completed/complete-b-01-01-26.md" ] \
   && [ ! -e "$plans_dir/complete-b-01-01-26" ]; then
  pass "04: archive a fully-shipped plan succeeds and moves plan.md to completed/"
else
  fail "04: archive a fully-shipped plan succeeds and moves plan.md to completed/" \
    "code=$CODE out=[$OUT] err=[$ERR]"
fi

# --- Case 05: archive refuses an unfinished plan (AC2) ----------------------
before_sum=$(md5sum "$plans_dir/incomplete-c-01-01-26/plan.md" | awk '{print $1}')
run_script archive "$plans_dir/incomplete-c-01-01-26" "${common_flags[@]}"
after_ok=0
if [ -f "$plans_dir/incomplete-c-01-01-26/plan.md" ]; then
  after_sum=$(md5sum "$plans_dir/incomplete-c-01-01-26/plan.md" | awk '{print $1}')
  [ "$before_sum" = "$after_sum" ] && after_ok=1
fi
if [ "$CODE" -ne 0 ] && printf '%s' "$ERR" | grep -q 'supersede' && [ "$after_ok" -eq 1 ]; then
  pass "05: archive refuses an unfinished plan, stderr names supersede, dir unchanged (AC2)"
else
  fail "05: archive refuses an unfinished plan, stderr names supersede, dir unchanged (AC2)" \
    "code=$CODE err=[$ERR] after_ok=$after_ok"
fi

# --- Case 06: archive refuses an all-dropped plan (AC2b, first half) -------
before_sum=$(md5sum "$plans_dir/alldropped-d-01-01-26/plan.md" | awk '{print $1}')
run_script archive "$plans_dir/alldropped-d-01-01-26" "${common_flags[@]}"
after_ok=0
if [ -f "$plans_dir/alldropped-d-01-01-26/plan.md" ]; then
  after_sum=$(md5sum "$plans_dir/alldropped-d-01-01-26/plan.md" | awk '{print $1}')
  [ "$before_sum" = "$after_sum" ] && after_ok=1
fi
if [ "$CODE" -ne 0 ] && printf '%s' "$ERR" | grep -q 'supersede' && [ "$after_ok" -eq 1 ]; then
  pass "06: archive refuses an all-dropped plan, stderr names supersede, dir unchanged (AC2b)"
else
  fail "06: archive refuses an all-dropped plan, stderr names supersede, dir unchanged (AC2b)" \
    "code=$CODE err=[$ERR] after_ok=$after_ok"
fi

# --- Case 07: archive succeeds when one subphase shipped among drops (AC2b, second half) ---
run_script archive "$plans_dir/alldropped-with-one-e-01-01-26" "${common_flags[@]}"
if [ "$CODE" -eq 0 ] && [ -f "$plans_dir/completed/alldropped-with-one-e-01-01-26.md" ]; then
  pass "07: archive succeeds when one subphase shipped among all-dropped plan (AC2b)"
else
  fail "07: archive succeeds when one subphase shipped among all-dropped plan (AC2b)" \
    "code=$CODE out=[$OUT] err=[$ERR]"
fi

# --- Case 08: --force-incomplete bypasses the completeness guard (AC3) -----
reason="known gap, ok to ship without X"
run_script archive "$plans_dir/incomplete-c-01-01-26" --force-incomplete "$reason" "${common_flags[@]}"
second_line=""
if [ -f "$plans_dir/completed/incomplete-c-01-01-26.md" ]; then
  second_line=$(sed -n '2p' "$plans_dir/completed/incomplete-c-01-01-26.md")
fi
if [ "$CODE" -eq 0 ] \
   && [ -f "$plans_dir/completed/incomplete-c-01-01-26.md" ] \
   && [ "$second_line" = "> Archived incomplete: $reason" ]; then
  pass "08: archive --force-incomplete succeeds, second line records the reason verbatim (AC3)"
else
  fail "08: archive --force-incomplete succeeds, second line records the reason verbatim (AC3)" \
    "code=$CODE second_line=[$second_line] err=[$ERR]"
fi

# --- Case 09: archive a diagnose-shaped plan with no syllabus lines --------
run_script archive "$plans_dir/diagnose-f-01-01-26" "${common_flags[@]}"
if [ "$CODE" -eq 0 ] && [ -f "$plans_dir/completed/diagnose-f-01-01-26.md" ]; then
  pass "09: archive a diagnose-shaped plan (no syllabus lines) skips completeness guard, succeeds"
else
  fail "09: archive a diagnose-shaped plan (no syllabus lines) skips completeness guard, succeeds" \
    "code=$CODE out=[$OUT] err=[$ERR]"
fi

# --- Case 10: supersede succeeds when successor names the plan-id (AC4b) ---
run_script supersede "$plans_dir/proposals/superseded-i-01-01-26.md" --by "$plans_dir/proposals/successor-names-h-01-01-26.md" "${common_flags[@]}"
superseded_dir_count=$(find "$scratch" -type d -name 'superseded' | wc -l | tr -d ' ')
if [ "$CODE" -eq 0 ] \
   && [ ! -e "$plans_dir/proposals/superseded-i-01-01-26.md" ] \
   && [ "$superseded_dir_count" -eq 0 ]; then
  pass "10: supersede deletes the target when the successor names its plan-id, no superseded/ dir (AC4b)"
else
  fail "10: supersede deletes the target when the successor names its plan-id, no superseded/ dir (AC4b)" \
    "code=$CODE err=[$ERR] superseded_dir_count=$superseded_dir_count"
fi

# --- Case 11: supersede refuses when the successor never names the plan-id (AC4b) ---
run_script supersede "$plans_dir/proposals/superseded-k-01-01-26.md" --by "$plans_dir/proposals/successor-silent-j-01-01-26.md" "${common_flags[@]}"
if [ "$CODE" -ne 0 ] && [ -f "$plans_dir/proposals/superseded-k-01-01-26.md" ]; then
  pass "11: supersede refuses when the successor never names the target plan-id, target intact (AC4b)"
else
  fail "11: supersede refuses when the successor never names the target plan-id, target intact (AC4b)" \
    "code=$CODE err=[$ERR]"
fi

# --- Case 12: supersede refuses a completed target ---------------------------
run_script supersede "$plans_dir/completed/archived-g-01-01-26.md" --by "$plans_dir/proposals/successor-names-h-01-01-26.md" "${common_flags[@]}"
if [ "$CODE" -ne 0 ] && [ -f "$plans_dir/completed/archived-g-01-01-26.md" ]; then
  pass "12: supersede refuses a target under completed/, file intact"
else
  fail "12: supersede refuses a target under completed/, file intact" \
    "code=$CODE err=[$ERR]"
fi

# --- Case 13: reopen a completed plan -----------------------------------------
run_script reopen "$plans_dir/completed/archived-g-01-01-26.md" "${common_flags[@]}"
if [ "$CODE" -eq 0 ] \
   && [ -f "$plans_dir/archived-g-01-01-26/plan.md" ] \
   && [ ! -e "$plans_dir/completed/archived-g-01-01-26.md" ]; then
  pass "13: reopen moves completed/<slug>.md back to <slug>/plan.md"
else
  fail "13: reopen moves completed/<slug>.md back to <slug>/plan.md" \
    "code=$CODE out=[$OUT] err=[$ERR]"
fi

# --- Case 14: check flags both surviving layout violations (AC5) -----------
run_script check "${common_flags[@]}"
if [ "$CODE" -ne 0 ] \
   && printf '%s\n' "$OUT" | grep '^FAIL:' | grep -q 'stray-notes.md' \
   && printf '%s\n' "$OUT" | grep '^FAIL:' | grep -q 'stray-plan-l-01-01-26' \
   && printf '%s\n' "$OUT" | grep '^FAIL:' | grep -q 'notes.txt'; then
  pass "14: check flags a loose root file and a stray file inside a plan dir (AC5)"
else
  fail "14: check flags a loose root file and a stray file inside a plan dir (AC5)" \
    "code=$CODE out=[$OUT]"
fi

# ---------------------------------------------------------------------------
# Case 15: legacy flat layout -- one FAIL per loose file, no advisory severity (AC5/D5)
# ---------------------------------------------------------------------------
legacy_scratch=$(new_scratch)
legacy_plans_dir="$legacy_scratch/project-plans"
build_legacy_fixture "$legacy_scratch"
run_script check --root "$legacy_scratch" --plans-dir "$legacy_plans_dir"
fail_count=$(printf '%s\n' "$OUT" | grep -c '^FAIL:' || true)
if [ "$CODE" -ne 0 ] && [ "$fail_count" -eq 2 ]; then
  pass "15: check on a flat legacy layout fails with one FAIL per loose file, no advisory severity (AC5/D5)"
else
  fail "15: check on a flat legacy layout fails with one FAIL per loose file, no advisory severity (AC5/D5)" \
    "code=$CODE fail_count=$fail_count out=[$OUT]"
fi

# ---------------------------------------------------------------------------
# Case 16: fully-conformant tree -- exit 0, OK line, zero FAIL lines
# ---------------------------------------------------------------------------
clean_scratch=$(new_scratch)
clean_plans_dir="$clean_scratch/project-plans"
build_clean_fixture "$clean_scratch"
run_script check --root "$clean_scratch" --plans-dir "$clean_plans_dir"
fail_count=$(printf '%s\n' "$OUT" | grep -c '^FAIL:' || true)
ok_count=$(printf '%s\n' "$OUT" | grep -c '^OK:' || true)
if [ "$CODE" -eq 0 ] && [ "$fail_count" -eq 0 ] && [ "$ok_count" -ge 1 ]; then
  pass "16: check on a fully-conformant tree exits 0 with an OK line and zero FAIL lines"
else
  fail "16: check on a fully-conformant tree exits 0 with an OK line and zero FAIL lines" \
    "code=$CODE fail_count=$fail_count ok_count=$ok_count out=[$OUT]"
fi

# ---------------------------------------------------------------------------
# Case 17: --dry-run is a no-op on disk for every mutating subcommand (AC6)
# ---------------------------------------------------------------------------
dryrun_scratch_a=$(new_scratch)
dryrun_plans_dir_a="$dryrun_scratch_a/project-plans"
build_full_fixture "$dryrun_scratch_a"
fp_before=$(tree_fingerprint "$dryrun_plans_dir_a")
run_script promote "$dryrun_plans_dir_a/proposals/promote-a-01-01-26.md" --dry-run --root "$dryrun_scratch_a" --plans-dir "$dryrun_plans_dir_a"
fp_after=$(tree_fingerprint "$dryrun_plans_dir_a")
if [ "$CODE" -eq 0 ] && [ "$fp_before" = "$fp_after" ]; then
  pass "17a: promote --dry-run makes zero filesystem changes, exit 0 (AC6)"
else
  fail "17a: promote --dry-run makes zero filesystem changes, exit 0 (AC6)" \
    "code=$CODE fp_before=$fp_before fp_after=$fp_after out=[$OUT]"
fi

dryrun_scratch_b=$(new_scratch)
dryrun_plans_dir_b="$dryrun_scratch_b/project-plans"
build_full_fixture "$dryrun_scratch_b"
fp_before=$(tree_fingerprint "$dryrun_plans_dir_b")
run_script archive "$dryrun_plans_dir_b/complete-b-01-01-26" --dry-run --root "$dryrun_scratch_b" --plans-dir "$dryrun_plans_dir_b"
fp_after=$(tree_fingerprint "$dryrun_plans_dir_b")
if [ "$CODE" -eq 0 ] && [ "$fp_before" = "$fp_after" ]; then
  pass "17b: archive --dry-run makes zero filesystem changes, exit 0 (AC6)"
else
  fail "17b: archive --dry-run makes zero filesystem changes, exit 0 (AC6)" \
    "code=$CODE fp_before=$fp_before fp_after=$fp_after out=[$OUT]"
fi

# ---------------------------------------------------------------------------
# Case 18: static check -- no --force/-f on git/rm, no git commit/push, no rm -rf (AC7)
# ---------------------------------------------------------------------------
static_hits=$(grep -vE '^\s*#' "$SCRIPT" | grep -vE -- '--force-incomplete' \
  | grep -nE -- '(--force\b)|(\brm -rf\b)|(\bgit +[a-zA-Z-]+ [^#]*-f\b)|(\brm -f\b)|(\bgit push\b)|(--amend)|(--no-verify)' || true)
commit_hits=$(grep -vE '^\s*#' "$SCRIPT" | grep -cE '\bgit( +-C +[^ ]+)? +commit\b' || true)
commit_flag_refs=$(grep -vE '^\s*#' "$SCRIPT" | grep -c -- '--commit' || true)
if [ -z "$static_hits" ] && { [ "$commit_hits" -eq 0 ] || [ "$commit_flag_refs" -gt 0 ]; }; then
  pass "18: no --force/rm -rf/git push/--amend; git commit appears only alongside the --commit flag (AC7)"
else
  fail "18: no --force/rm -rf/git push/--amend; git commit appears only alongside the --commit flag (AC7)" "hits: $static_hits commit_hits=$commit_hits commit_flag_refs=$commit_flag_refs"
fi

# ---------------------------------------------------------------------------
# Case 19: check flags the same plan-id present in both proposals/ and
# completed/ simultaneously, exit nonzero (plan AC5, third scenario)
# ---------------------------------------------------------------------------
dupe_scratch=$(new_scratch)
dupe_plans_dir="$dupe_scratch/project-plans"
build_dupe_fixture "$dupe_scratch"
run_script check --root "$dupe_scratch" --plans-dir "$dupe_plans_dir"
if [ "$CODE" -ne 0 ] \
   && printf '%s\n' "$OUT" | grep '^FAIL:' | grep -q 'dupe-a-01-01-26'; then
  pass "19: check flags the same plan-id in both proposals/ and completed/ (plan AC5)"
else
  fail "19: check flags the same plan-id in both proposals/ and completed/ (plan AC5)" \
    "code=$CODE out=[$OUT]"
fi

# ---------------------------------------------------------------------------
# adopt fixtures: a dedicated scratch tree, git-init'd and committed, shared
# across cases 20-30 (each mutation targets a fresh --as destination so the
# shared state stays legible); cases 31-35 use their own isolated scratch
# trees where the case needs a clean run-dir or a controlled git history.
# ---------------------------------------------------------------------------
adopt_scratch=$(new_scratch)
adopt_plans_dir="$adopt_scratch/project-plans"
adopt_run_dir="$adopt_scratch/.artifacts"
build_adopt_fixture "$adopt_scratch"
mkdir -p "$adopt_run_dir"
adopt_common_flags=(--root "$adopt_scratch" --plans-dir "$adopt_plans_dir")

# baseline md5s of every source plan.md, captured before case 20 runs (A5,
# checked by case 27 after cases 20-26 have all run against this tree).
gated_md5_before=$(md5sum "$adopt_plans_dir/gated-src-01-01-26/plan.md" | awk '{print $1}')
ungated_md5_before=$(md5sum "$adopt_plans_dir/ungated-src-01-01-26/plan.md" | awk '{print $1}')
rejected_md5_before=$(md5sum "$adopt_plans_dir/rejected-src-01-01-26/plan.md" | awk '{print $1}')
anchored_md5_before=$(md5sum "$adopt_plans_dir/anchored-src-01-01-26/plan.md" | awk '{print $1}')

# --- Case 20: adopt a gated source (A2) -------------------------------------
run_script adopt "$adopt_plans_dir/gated-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" "${adopt_common_flags[@]}"
gated_dest_dir="$adopt_plans_dir/gated-src-$(date +%m-%d-%y)"
gated_front=""
[ -f "$gated_dest_dir/plan.md" ] && gated_front=$(sed -n '1,20p' "$gated_dest_dir/plan.md")
if [ "$CODE" -eq 0 ] \
   && [ "$OUT" = "$gated_dest_dir/plan.md" ] \
   && [ -f "$gated_dest_dir/plan.md" ] \
   && printf '%s' "$gated_front" | grep -q 'adopted: true' \
   && printf '%s' "$gated_front" | grep -q 'source_run: gated-src-01-01-26' \
   && printf '%s' "$gated_front" | grep -q 'explored_at:' \
   && printf '%s' "$gated_front" | grep -q 'source_gate_verdict:.*ready' \
   && printf '%s' "$gated_front" | grep -q 'source_gate_verdict:.*plan-review'; then
  pass "20: adopt a gated source succeeds, stdout is exactly the dest path, front matter carries provenance (A2)"
else
  fail "20: adopt a gated source succeeds, stdout is exactly the dest path, front matter carries provenance (A2)" \
    "code=$CODE out=[$OUT] err=[$ERR] expected=[$gated_dest_dir/plan.md] front=[$gated_front]"
fi

# --- Case 21: the adopted body survives (A2) --------------------------------
first_heading=""
[ -f "$gated_dest_dir/plan.md" ] && first_heading=$(grep -m1 -E '^## ' "$gated_dest_dir/plan.md")
if [ "$first_heading" = "## Phase syllabus" ] \
   && grep -qF '1.1: First subphase' "$gated_dest_dir/plan.md" \
   && grep -qF 'Detail text for subphase 1.1.' "$gated_dest_dir/plan.md"; then
  pass "21: adopted body keeps ## Phase syllabus as first heading, subphase detail block verbatim (A2)"
else
  fail "21: adopted body keeps ## Phase syllabus as first heading, subphase detail block verbatim (A2)" \
    "first_heading=[$first_heading]"
fi

# --- Case 22: provenance reaches the progress log (A7) ----------------------
progress_log="$adopt_run_dir/progress-log.md"
if [ -f "$progress_log" ] \
   && grep -q '^## Plan provenance (adopted)$' "$progress_log" \
   && grep -q 'source run: gated-src-01-01-26' "$progress_log" \
   && grep -q 'explored_at:' "$progress_log"; then
  pass "22: progress log carries the plan provenance section naming the source run and explored_at (A7)"
else
  fail "22: progress log carries the plan provenance section naming the source run and explored_at (A7)" \
    "exists=$([ -f "$progress_log" ] && echo yes || echo no) content=[$(cat "$progress_log" 2>/dev/null)]"
fi

# --- Case 23: ungated source refuses (A3) -----------------------------------
ungated_dest_dir="$adopt_plans_dir/ungated-src-$(date +%m-%d-%y)"
run_script adopt "$adopt_plans_dir/ungated-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" "${adopt_common_flags[@]}"
if [ "$CODE" -ne 0 ] \
   && printf '%s' "$ERR" | grep -q 'no recorded gate approval' \
   && printf '%s' "$ERR" | grep -q -- '--assume-gated' \
   && [ ! -e "$ungated_dest_dir" ]; then
  pass "23: adopt of an ungated source refuses, stderr names the confirm, no destination created (A3)"
else
  fail "23: adopt of an ungated source refuses, stderr names the confirm, no destination created (A3)" \
    "code=$CODE err=[$ERR] dest_exists=$([ -e "$ungated_dest_dir" ] && echo yes || echo no)"
fi

# --- Case 24: a rejected record does not count as approval (A3) ------------
rejected_dest_dir="$adopt_plans_dir/rejected-src-$(date +%m-%d-%y)"
run_script adopt "$adopt_plans_dir/rejected-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" "${adopt_common_flags[@]}"
if [ "$CODE" -ne 0 ] \
   && printf '%s' "$ERR" | grep -q 'no recorded gate approval' \
   && printf '%s' "$ERR" | grep -q -- '--assume-gated' \
   && [ ! -e "$rejected_dest_dir" ]; then
  pass "24: a rejected plan-review record does not qualify as approval, same refusal as an ungated source (A3)"
else
  fail "24: a rejected plan-review record does not qualify as approval, same refusal as an ungated source (A3)" \
    "code=$CODE err=[$ERR] dest_exists=$([ -e "$rejected_dest_dir" ] && echo yes || echo no)"
fi

# --- Case 25: --assume-gated unblocks it (A4) -------------------------------
assume_reason="ops approved this out of band"
run_script adopt "$adopt_plans_dir/ungated-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" --assume-gated "$assume_reason" "${adopt_common_flags[@]}"
ungated_front=""
[ -f "$ungated_dest_dir/plan.md" ] && ungated_front=$(sed -n '1,20p' "$ungated_dest_dir/plan.md")
if [ "$CODE" -eq 0 ] \
   && [ -f "$ungated_dest_dir/plan.md" ] \
   && printf '%s' "$ungated_front" | grep -q "source_gate_verdict:.*none-on-record" \
   && printf '%s' "$ungated_front" | grep -qF "$assume_reason"; then
  pass "25: --assume-gated <reason> unblocks adoption, destination records none-on-record and the reason verbatim (A4)"
else
  fail "25: --assume-gated <reason> unblocks adoption, destination records none-on-record and the reason verbatim (A4)" \
    "code=$CODE err=[$ERR] front=[$ungated_front]"
fi

# --- Case 26: --assume-gated with an empty reason ---------------------------
run_script adopt "$adopt_plans_dir/rejected-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" --assume-gated "" "${adopt_common_flags[@]}"
if [ "$CODE" -ne 0 ] \
   && printf '%s' "$ERR" | grep -q 'non-empty reason' \
   && [ ! -e "$rejected_dest_dir" ]; then
  pass "26: --assume-gated with an empty reason is refused, nothing created"
else
  fail "26: --assume-gated with an empty reason is refused, nothing created" \
    "code=$CODE err=[$ERR] dest_exists=$([ -e "$rejected_dest_dir" ] && echo yes || echo no)"
fi

# --- Case 27: source is never moved or mutated across cases 20-26 (A5) -----
gated_md5_after=$(md5sum "$adopt_plans_dir/gated-src-01-01-26/plan.md" | awk '{print $1}')
ungated_md5_after=$(md5sum "$adopt_plans_dir/ungated-src-01-01-26/plan.md" | awk '{print $1}')
rejected_md5_after=$(md5sum "$adopt_plans_dir/rejected-src-01-01-26/plan.md" | awk '{print $1}')
anchored_md5_after=$(md5sum "$adopt_plans_dir/anchored-src-01-01-26/plan.md" | awk '{print $1}')
if [ "$gated_md5_before" = "$gated_md5_after" ] \
   && [ "$ungated_md5_before" = "$ungated_md5_after" ] \
   && [ "$rejected_md5_before" = "$rejected_md5_after" ] \
   && [ "$anchored_md5_before" = "$anchored_md5_after" ] \
   && [ -f "$adopt_plans_dir/gated-src-01-01-26/plan.md" ] \
   && [ -f "$adopt_plans_dir/ungated-src-01-01-26/plan.md" ] \
   && [ -f "$adopt_plans_dir/rejected-src-01-01-26/plan.md" ] \
   && [ -f "$adopt_plans_dir/anchored-src-01-01-26/plan.md" ]; then
  pass "27: source plan.md files are never moved or mutated across cases 20-26 (A5)"
else
  fail "27: source plan.md files are never moved or mutated across cases 20-26 (A5)" \
    "gated=$gated_md5_before/$gated_md5_after ungated=$ungated_md5_before/$ungated_md5_after rejected=$rejected_md5_before/$rejected_md5_after anchored=$anchored_md5_before/$anchored_md5_after"
fi

# --- Case 28: anchors inherited in order (A6) -------------------------------
run_script adopt "$adopt_plans_dir/anchored-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" --assume-gated "no review record for this fixture" --as "anchored-dest-01-01-26" "${adopt_common_flags[@]}"
anchored_dest="$adopt_plans_dir/anchored-dest-01-01-26/plan.md"
anchored_front=""
fence_count=0
if [ -f "$anchored_dest" ]; then
  anchored_front=$(awk 'BEGIN{c=0} /^---$/{c++; print; if (c==2) exit; next} {print}' "$anchored_dest")
  fence_count=$(grep -cE '^---$' "$anchored_dest")
fi
anchor_one_line=$(printf '%s\n' "$anchored_front" | grep -n 'anchor-one' | head -1 | cut -d: -f1)
anchor_two_line=$(printf '%s\n' "$anchored_front" | grep -n 'anchor-two' | head -1 | cut -d: -f1)
if [ "$CODE" -eq 0 ] \
   && [ -n "$anchor_one_line" ] && [ -n "$anchor_two_line" ] \
   && [ "$anchor_one_line" -lt "$anchor_two_line" ] \
   && printf '%s' "$anchored_front" | grep -q 'owner: someone-else' \
   && [ "$fence_count" -eq 2 ]; then
  pass "28: anchors inherited from source front matter in order, unrelated top-level key carried through, one fence pair (A6)"
else
  fail "28: anchors inherited from source front matter in order, unrelated top-level key carried through, one fence pair (A6)" \
    "code=$CODE err=[$ERR] fence_count=$fence_count front=[$anchored_front]"
fi

# --- Case 29: --anchors overrides (A6) --------------------------------------
run_script adopt "$adopt_plans_dir/gated-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" --anchors "a,b" --as "anchors-override-01-01-26" "${adopt_common_flags[@]}"
override_dest="$adopt_plans_dir/anchors-override-01-01-26/plan.md"
override_front=""
[ -f "$override_dest" ] && override_front=$(awk 'BEGIN{c=0} /^---$/{c++; print; if (c==2) exit; next} {print}' "$override_dest")
a_line=$(printf '%s\n' "$override_front" | grep -nE '^[[:space:]]*-[[:space:]]*a[[:space:]]*$' | head -1 | cut -d: -f1)
b_line=$(printf '%s\n' "$override_front" | grep -nE '^[[:space:]]*-[[:space:]]*b[[:space:]]*$' | head -1 | cut -d: -f1)
if [ "$CODE" -eq 0 ] && [ -n "$a_line" ] && [ -n "$b_line" ] && [ "$a_line" -lt "$b_line" ]; then
  pass "29: --anchors a,b overrides a source with no anchors, both present in the order given (A6)"
else
  fail "29: --anchors a,b overrides a source with no anchors, both present in the order given (A6)" \
    "code=$CODE err=[$ERR] front=[$override_front]"
fi

# --- Case 30: no anchors anywhere yields anchors: none (A6) ----------------
run_script adopt "$adopt_plans_dir/gated-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" --as "no-anchors-01-01-26" "${adopt_common_flags[@]}"
none_dest="$adopt_plans_dir/no-anchors-01-01-26/plan.md"
if [ "$CODE" -eq 0 ] && [ -f "$none_dest" ] && grep -qE '^anchors: none$' "$none_dest"; then
  pass "30: no anchors in the source and none passed via --anchors yields the explicit line 'anchors: none' (A6)"
else
  fail "30: no anchors in the source and none passed via --anchors yields the explicit line 'anchors: none' (A6)" \
    "code=$CODE err=[$ERR]"
fi

# --- Case 31: --run-dir is required (usage) ---------------------------------
run_script adopt "$adopt_plans_dir/gated-src-01-01-26/plan.md" --as "no-run-dir-01-01-26" "${adopt_common_flags[@]}"
if [ "$CODE" -ne 0 ] && [ ! -e "$adopt_plans_dir/no-run-dir-01-01-26" ]; then
  pass "31: adopt with no --run-dir exits non-zero and creates nothing"
else
  fail "31: adopt with no --run-dir exits non-zero and creates nothing" \
    "code=$CODE err=[$ERR] dest_exists=$([ -e "$adopt_plans_dir/no-run-dir-01-01-26" ] && echo yes || echo no)"
fi

# --- Case 32: destination collision -----------------------------------------
run_script adopt "$adopt_plans_dir/gated-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" --as "collide-target-01-01-26" "${adopt_common_flags[@]}"
collide_first_code=$CODE
collide_dest="$adopt_plans_dir/collide-target-01-01-26/plan.md"
collide_first_md5=""
[ -f "$collide_dest" ] && collide_first_md5=$(md5sum "$collide_dest" | awk '{print $1}')
run_script adopt "$adopt_plans_dir/gated-src-01-01-26/plan.md" --run-dir "$adopt_run_dir" --as "collide-target-01-01-26" "${adopt_common_flags[@]}"
collide_second_md5=""
[ -f "$collide_dest" ] && collide_second_md5=$(md5sum "$collide_dest" | awk '{print $1}')
if [ "$collide_first_code" -eq 0 ] && [ "$CODE" -ne 0 ] \
   && [ -n "$collide_first_md5" ] && [ "$collide_first_md5" = "$collide_second_md5" ]; then
  pass "32: adopting the same source into an existing --as destination refuses on the second attempt, first destination unchanged"
else
  fail "32: adopting the same source into an existing --as destination refuses on the second attempt, first destination unchanged" \
    "first_code=$collide_first_code code=$CODE first_md5=$collide_first_md5 second_md5=$collide_second_md5 err=[$ERR]"
fi

# --- Case 33: adopt --dry-run makes zero filesystem changes (A8) -----------
dryrun_adopt_scratch=$(new_scratch)
dryrun_adopt_plans_dir="$dryrun_adopt_scratch/project-plans"
dryrun_adopt_run_dir="$dryrun_adopt_scratch/.artifacts"
build_adopt_fixture "$dryrun_adopt_scratch"
mkdir -p "$dryrun_adopt_run_dir"
fp_before=$(tree_fingerprint "$dryrun_adopt_plans_dir")
run_script adopt "$dryrun_adopt_plans_dir/gated-src-01-01-26/plan.md" --run-dir "$dryrun_adopt_run_dir" --dry-run --root "$dryrun_adopt_scratch" --plans-dir "$dryrun_adopt_plans_dir"
fp_after=$(tree_fingerprint "$dryrun_adopt_plans_dir")
if [ "$CODE" -eq 0 ] && [ "$fp_before" = "$fp_after" ] && [ ! -f "$dryrun_adopt_run_dir/progress-log.md" ]; then
  pass "33: adopt --dry-run makes zero filesystem changes, creates no progress log, exit 0 (A8)"
else
  fail "33: adopt --dry-run makes zero filesystem changes, creates no progress log, exit 0 (A8)" \
    "code=$CODE fp_before=$fp_before fp_after=$fp_after out=[$OUT] err=[$ERR]"
fi

# --- Case 34: provenance section is replaced, not appended (A7) ------------
replace_scratch=$(new_scratch)
replace_plans_dir="$replace_scratch/project-plans"
replace_run_dir="$replace_scratch/.artifacts"
build_adopt_fixture "$replace_scratch"
mkdir -p "$replace_run_dir"
run_script adopt "$replace_plans_dir/gated-src-01-01-26/plan.md" --run-dir "$replace_run_dir" --as "replace-first-01-01-26" --root "$replace_scratch" --plans-dir "$replace_plans_dir"
replace_first_code=$CODE
run_script adopt "$replace_plans_dir/ungated-src-01-01-26/plan.md" --run-dir "$replace_run_dir" --as "replace-second-01-01-26" --assume-gated "second adopt for replace test" --root "$replace_scratch" --plans-dir "$replace_plans_dir"
replace_heading_count=0
[ -f "$replace_run_dir/progress-log.md" ] && replace_heading_count=$(grep -cE '^## Plan provenance \(adopted\)$' "$replace_run_dir/progress-log.md" || true)
if [ "$replace_first_code" -eq 0 ] && [ "$CODE" -eq 0 ] \
   && [ "$replace_heading_count" -eq 1 ] \
   && grep -q 'source run: ungated-src-01-01-26' "$replace_run_dir/progress-log.md"; then
  pass "34: two successive adopts (different --as) against the same --run-dir leave exactly one provenance heading (A7)"
else
  fail "34: two successive adopts (different --as) against the same --run-dir leave exactly one provenance heading (A7)" \
    "first_code=$replace_first_code code=$CODE heading_count=$replace_heading_count err=[$ERR]"
fi

# --- Case 35: changed-file recording ----------------------------------------
changed_scratch=$(new_scratch)
changed_plans_dir="$changed_scratch/project-plans"
changed_run_dir="$changed_scratch/.artifacts"
build_adopt_fixture "$changed_scratch"
mkdir -p "$changed_run_dir"
echo "post-adoption-source change" >"$changed_scratch/extra-tracked-file.txt"
git -C "$changed_scratch" add -A
git -C "$changed_scratch" commit -q -m "advance history past the source's own commit"
run_script adopt "$changed_plans_dir/gated-src-01-01-26/plan.md" --run-dir "$changed_run_dir" --root "$changed_scratch" --plans-dir "$changed_plans_dir"
changed_line=""
[ -f "$changed_run_dir/progress-log.md" ] && changed_line=$(grep -E '^- changed since explored_at:' "$changed_run_dir/progress-log.md" || true)
if [ "$CODE" -eq 0 ] && [ -n "$changed_line" ] && printf '%s' "$changed_line" | grep -qE '[0-9]|unknown'; then
  pass "35: progress log records a 'changed since explored_at' line carrying a count or 'unknown'"
else
  fail "35: progress log records a 'changed since explored_at' line carrying a count or 'unknown'" \
    "code=$CODE changed_line=[$changed_line] err=[$ERR]"
fi

# ---------------------------------------------------------------------------
# F2 fixtures: a dedicated scratch tree exercising the git-tracked vs
# untracked removal paths that trigger the remove_empty_dir defect (F2) --
# archive removing a plan dir's last entry before the rmdir step runs.
# ---------------------------------------------------------------------------
f2_scratch=$(new_scratch)
f2_plans_dir="$f2_scratch/project-plans"
build_f2_fixture "$f2_scratch"

# ---------------------------------------------------------------------------
# Case 36: archive on a fully git-tracked plan dir -- the F2 regression
# ---------------------------------------------------------------------------
run_script archive "$f2_plans_dir/f2-tracked-01-01-26" --root "$f2_scratch" --plans-dir "$f2_plans_dir"
expected_archived="archived: $f2_plans_dir/f2-tracked-01-01-26/plan.md -> $f2_plans_dir/completed/f2-tracked-01-01-26.md"
expected_removed_1="removed: $f2_plans_dir/f2-tracked-01-01-26/plan-review.md"
expected_removed_2="removed: $f2_plans_dir/f2-tracked-01-01-26/code-review.md"
archived_line_ok=0
printf '%s\n' "$OUT" | grep -Fqx "$expected_archived" && archived_line_ok=1
removed_1_ok=0
printf '%s\n' "$OUT" | grep -Fqx "$expected_removed_1" && removed_1_ok=1
removed_2_ok=0
printf '%s\n' "$OUT" | grep -Fqx "$expected_removed_2" && removed_2_ok=1
err_no_rmdir_failed=0
printf '%s' "$ERR" | grep -q 'rmdir failed' || err_no_rmdir_failed=1
if [ "$CODE" -eq 0 ] \
   && [ "$archived_line_ok" -eq 1 ] \
   && [ "$removed_1_ok" -eq 1 ] \
   && [ "$removed_2_ok" -eq 1 ] \
   && [ "$err_no_rmdir_failed" -eq 1 ] \
   && [ -z "$ERR" ] \
   && [ -f "$f2_plans_dir/completed/f2-tracked-01-01-26.md" ] \
   && [ ! -e "$f2_plans_dir/f2-tracked-01-01-26" ]; then
  pass "36: archive on a fully git-tracked plan dir exits 0, no rmdir-failed lie, stderr empty (F2)"
else
  fail "36: archive on a fully git-tracked plan dir exits 0, no rmdir-failed lie, stderr empty (F2)" \
    "code=$CODE out=[$OUT] err=[$ERR]"
fi

# ---------------------------------------------------------------------------
# Case 37: archive on an untracked plan dir -- the mv/rm fallback path
# ---------------------------------------------------------------------------
run_script archive "$f2_plans_dir/f2-untracked-01-01-26" --root "$f2_scratch" --plans-dir "$f2_plans_dir"
expected_archived_u="archived: $f2_plans_dir/f2-untracked-01-01-26/plan.md -> $f2_plans_dir/completed/f2-untracked-01-01-26.md"
expected_removed_u1="removed: $f2_plans_dir/f2-untracked-01-01-26/plan-review.md"
expected_removed_u2="removed: $f2_plans_dir/f2-untracked-01-01-26/code-review.md"
archived_line_u_ok=0
printf '%s\n' "$OUT" | grep -Fqx "$expected_archived_u" && archived_line_u_ok=1
removed_u1_ok=0
printf '%s\n' "$OUT" | grep -Fqx "$expected_removed_u1" && removed_u1_ok=1
removed_u2_ok=0
printf '%s\n' "$OUT" | grep -Fqx "$expected_removed_u2" && removed_u2_ok=1
err_no_rmdir_failed_u=0
printf '%s' "$ERR" | grep -q 'rmdir failed' || err_no_rmdir_failed_u=1
if [ "$CODE" -eq 0 ] \
   && [ "$archived_line_u_ok" -eq 1 ] \
   && [ "$removed_u1_ok" -eq 1 ] \
   && [ "$removed_u2_ok" -eq 1 ] \
   && [ "$err_no_rmdir_failed_u" -eq 1 ] \
   && [ -z "$ERR" ] \
   && [ -f "$f2_plans_dir/completed/f2-untracked-01-01-26.md" ] \
   && [ ! -e "$f2_plans_dir/f2-untracked-01-01-26" ]; then
  pass "37: archive on an untracked plan dir (mv/rm fallback) exits 0, no rmdir-failed lie, stderr empty (F2)"
else
  fail "37: archive on an untracked plan dir (mv/rm fallback) exits 0, no rmdir-failed lie, stderr empty (F2)" \
    "code=$CODE out=[$OUT] err=[$ERR]"
fi

# spec.md sibling cases (38-57)
spec_plan_body() {
  printf '# Spec Plan\n\n## Phase syllabus\n- [x] Phase 1: Something\n  - [x] 1.1: First subphase\n\n## Phase 1: Something\nDetail text.\n'
}

spec_table() {
  local status
  printf '## Specs\n\n| ID | Spec | Status |\n|----|------|--------|\n'
  for status in "$@"; do
    spec_row_n=$((spec_row_n + 1))
    printf '| S%s | requirement %s | %s |\n' "$spec_row_n" "$spec_row_n" "$status"
  done
}

# new_spec_repo <statuses...> -- scratch repo, plan dir sp-01-01-26 holding plan.md and spec.md.
new_spec_repo() {
  SPEC_ROOT=$(new_scratch)
  SPEC_PD="$SPEC_ROOT/project-plans"
  mkdir -p "$SPEC_PD/proposals" "$SPEC_PD/completed" "$SPEC_PD/sp-01-01-26"
  spec_plan_body >"$SPEC_PD/sp-01-01-26/plan.md"
  spec_row_n=0
  { printf '# Spec: job\n\n'; spec_table "$@"; } >"$SPEC_PD/sp-01-01-26/spec.md"
  git -C "$SPEC_ROOT" init -q
  git -C "$SPEC_ROOT" config user.email "plan-lifecycle-test@example.com"
  git -C "$SPEC_ROOT" config user.name "plan-lifecycle-test"
  git -C "$SPEC_ROOT" add -A
  git -C "$SPEC_ROOT" commit -q -m "spec fixture"
}

# to_proposal_state -- turn the plan dir of the current spec repo into proposals/ siblings.
to_proposal_state() {
  mv "$SPEC_PD/sp-01-01-26/plan.md" "$SPEC_PD/proposals/sp-01-01-26.md"
  mv "$SPEC_PD/sp-01-01-26/spec.md" "$SPEC_PD/proposals/sp-01-01-26.spec.md"
  rmdir "$SPEC_PD/sp-01-01-26"
  printf '# Other\n' >"$SPEC_PD/proposals/other-01-01-26.md"
  printf '# Spec: other\n' >"$SPEC_PD/proposals/other-01-01-26.spec.md"
  printf '# Succ\n\nSupersedes sp-01-01-26 because reasons.\n' >"$SPEC_PD/proposals/succ-01-01-26.md"
  git -C "$SPEC_ROOT" add -A
  git -C "$SPEC_ROOT" commit -q -m "proposals"
}

spec_archive_case() {
  local label="$1" want="$2"
  shift 2
  new_spec_repo "$@"
  run_script archive "$SPEC_PD/sp-01-01-26" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
  if [ "$want" = ok ]; then
    if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/completed/sp-01-01-26.md" ] \
       && [ -f "$SPEC_PD/completed/sp-01-01-26.spec.md" ] && [ ! -e "$SPEC_PD/sp-01-01-26" ] \
       && printf '%s\n' "$OUT" | grep -Fqx "archived: $SPEC_PD/sp-01-01-26/spec.md -> $SPEC_PD/completed/sp-01-01-26.spec.md"; then
      pass "$label"
    else
      fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    fi
  else
    if [ "$CODE" -ne 0 ] && [ -f "$SPEC_PD/sp-01-01-26/plan.md" ] && [ -f "$SPEC_PD/sp-01-01-26/spec.md" ] \
       && [ ! -e "$SPEC_PD/completed/sp-01-01-26.md" ] && [ ! -e "$SPEC_PD/completed/sp-01-01-26.spec.md" ]; then
      pass "$label"
    else
      fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    fi
  fi
}

spec_archive_case "38: archive with all spec rows met moves plan and spec, prints the spec archived line" ok '`met`' '`met`'
spec_archive_case "39: archive with an open spec row refuses and leaves the plan dir in place" refuse '`met`' '`open`'
spec_archive_case "40: archive with met and dropped rows succeeds" ok '`met`' '`dropped`'
spec_archive_case "41: archive accepts bare met without backticks" ok 'met' 'dropped'
spec_archive_case "42: archive accepts surrounding whitespace around a backticked status" ok '  `met`  '
spec_archive_case "43: archive refuses a leading-only backtick status" refuse '`met'
spec_archive_case "43b: archive refuses a trailing-only backtick status" refuse 'met`'
spec_archive_case "43c: archive refuses a status that is neither met nor dropped" refuse '`OPEN, user to pick`'

new_spec_repo '`met`' '`open`'
before_fp=$(tree_fingerprint "$SPEC_PD")
run_script archive "$SPEC_PD/sp-01-01-26" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
after_fp=$(tree_fingerprint "$SPEC_PD")
if [ "$CODE" -ne 0 ] && printf '%s' "$ERR" | grep -q 'S2' && ! printf '%s' "$ERR" | grep -q 'S1' && [ "$before_fp" = "$after_fp" ]; then
  pass "44: open-row refusal names the offending row S2 on stderr and leaves the tree byte-unchanged"
else
  fail "44: open-row refusal names the offending row S2 on stderr and leaves the tree byte-unchanged" "code=$CODE err=[$ERR]"
fi

new_spec_repo '`open`'
run_script archive "$SPEC_PD/sp-01-01-26" --force-incomplete "shipping with an open row" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/completed/sp-01-01-26.spec.md" ] && [ ! -e "$SPEC_PD/sp-01-01-26" ]; then
  pass "45: --force-incomplete archives despite an open spec row"
else
  fail "45: --force-incomplete archives despite an open spec row" "code=$CODE out=[$OUT] err=[$ERR]"
fi

new_spec_repo '`met`'
rm "$SPEC_PD/sp-01-01-26/spec.md"
git -C "$SPEC_ROOT" add -A
git -C "$SPEC_ROOT" commit -q -m "drop spec"
run_script archive "$SPEC_PD/sp-01-01-26" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/completed/sp-01-01-26.md" ] && [ ! -e "$SPEC_PD/completed/sp-01-01-26.spec.md" ] \
   && ! printf '%s' "$OUT" | grep -q 'spec.md'; then
  pass "46: archive without a spec.md behaves as before and creates no spec"
else
  fail "46: archive without a spec.md behaves as before and creates no spec" "code=$CODE out=[$OUT] err=[$ERR]"
fi

new_spec_repo '`met`'
printf 'pre-existing\n' >"$SPEC_PD/completed/sp-01-01-26.spec.md"
before_fp=$(tree_fingerprint "$SPEC_PD")
run_script archive "$SPEC_PD/sp-01-01-26" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
after_fp=$(tree_fingerprint "$SPEC_PD")
if [ "$CODE" -ne 0 ] && [ "$before_fp" = "$after_fp" ] && [ -f "$SPEC_PD/sp-01-01-26/spec.md" ]; then
  pass "47: archive refuses when completed/<id>.spec.md already exists, tree unchanged"
else
  fail "47: archive refuses when completed/<id>.spec.md already exists, tree unchanged" "code=$CODE err=[$ERR]"
fi

new_spec_repo '`met`'
run_script archive "$SPEC_PD/sp-01-01-26" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
run_script reopen "$SPEC_PD/completed/sp-01-01-26.md" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/sp-01-01-26/plan.md" ] && [ -f "$SPEC_PD/sp-01-01-26/spec.md" ] \
   && [ ! -e "$SPEC_PD/completed/sp-01-01-26.md" ] && [ ! -e "$SPEC_PD/completed/sp-01-01-26.spec.md" ]; then
  pass "48: reopen restores both plan.md and spec.md and clears completed/"
else
  fail "48: reopen restores both plan.md and spec.md and clears completed/" "code=$CODE out=[$OUT] err=[$ERR]"
fi

new_spec_repo '`met`'
to_proposal_state
run_script promote "$SPEC_PD/proposals/sp-01-01-26.md" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ] && [ -f "$SPEC_PD/sp-01-01-26/spec.md" ] && [ -f "$SPEC_PD/sp-01-01-26/plan.md" ] \
   && [ ! -e "$SPEC_PD/proposals/sp-01-01-26.spec.md" ] && [ -f "$SPEC_PD/proposals/other-01-01-26.spec.md" ]; then
  pass "49: promote moves proposals/<id>.spec.md to <id>/spec.md with empty stderr, other specs untouched"
else
  fail "49: promote moves proposals/<id>.spec.md to <id>/spec.md with empty stderr, other specs untouched" "code=$CODE out=[$OUT] err=[$ERR]"
fi

new_spec_repo '`met`'
to_proposal_state
rm "$SPEC_PD/proposals/sp-01-01-26.spec.md"
git -C "$SPEC_ROOT" add -A
git -C "$SPEC_ROOT" commit -q -m "no spec"
run_script promote "$SPEC_PD/proposals/sp-01-01-26.md" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/sp-01-01-26/plan.md" ] && [ ! -e "$SPEC_PD/sp-01-01-26/spec.md" ]; then
  pass "50: promote without a spec creates no spec.md"
else
  fail "50: promote without a spec creates no spec.md" "code=$CODE out=[$OUT] err=[$ERR]"
fi

new_spec_repo '`met`'
to_proposal_state
run_script supersede "$SPEC_PD/proposals/sp-01-01-26.md" --by "$SPEC_PD/proposals/succ-01-01-26.md" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ ! -e "$SPEC_PD/proposals/sp-01-01-26.md" ] && [ ! -e "$SPEC_PD/proposals/sp-01-01-26.spec.md" ] \
   && [ -f "$SPEC_PD/proposals/other-01-01-26.spec.md" ] && [ -f "$SPEC_PD/proposals/succ-01-01-26.md" ]; then
  pass "51: supersede of a proposal removes its spec sibling and leaves another id's spec untouched"
else
  fail "51: supersede of a proposal removes its spec sibling and leaves another id's spec untouched" "code=$CODE out=[$OUT] err=[$ERR]"
fi

new_spec_repo '`met`'
run_script check --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
check_dir_code=$CODE; check_dir_out="$OUT$ERR"
mv "$SPEC_PD/sp-01-01-26/plan.md" "$SPEC_PD/proposals/sp-01-01-26.md"
mv "$SPEC_PD/sp-01-01-26/spec.md" "$SPEC_PD/proposals/sp-01-01-26.spec.md"
rmdir "$SPEC_PD/sp-01-01-26"
run_script check --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
check_prop_code=$CODE; check_prop_out="$OUT$ERR"
mv "$SPEC_PD/proposals/sp-01-01-26.md" "$SPEC_PD/completed/sp-01-01-26.md"
mv "$SPEC_PD/proposals/sp-01-01-26.spec.md" "$SPEC_PD/completed/sp-01-01-26.spec.md"
run_script check --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
check_comp_code=$CODE; check_comp_out="$OUT$ERR"
if [ "$check_dir_code" -eq 0 ] && [ "$check_prop_code" -eq 0 ] && [ "$check_comp_code" -eq 0 ] \
   && ! printf '%s' "$check_dir_out$check_prop_out$check_comp_out" | grep -qiE 'multi|FAIL'; then
  pass "52: check is OK with a spec beside its plan in plan dir, proposals/ and completed/, no multi-state report"
else
  fail "52: check is OK with a spec beside its plan in plan dir, proposals/ and completed/, no multi-state report" \
    "dir=$check_dir_code prop=$check_prop_code comp=$check_comp_code out=[$check_dir_out|$check_prop_out|$check_comp_out]"
fi

new_spec_repo '`met`'
printf '# Spec: orphan\n' >"$SPEC_PD/proposals/orphan-01-01-26.spec.md"
run_script check --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -ne 0 ]; then
  pass "53: check fails on an orphan <id>.spec.md in proposals/"
else
  fail "53: check fails on an orphan <id>.spec.md in proposals/" "code=$CODE out=[$OUT] err=[$ERR]"
fi

new_spec_repo '`met`'
printf '# Spec: orphan\n' >"$SPEC_PD/completed/orphan-01-01-26.spec.md"
run_script check --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -ne 0 ]; then
  pass "54: check fails on an orphan <id>.spec.md in completed/"
else
  fail "54: check fails on an orphan <id>.spec.md in completed/" "code=$CODE out=[$OUT] err=[$ERR]"
fi

spec_adopt_setup() {
  new_spec_repo '`met`' '`open`'
  SPEC_RUN="$SPEC_ROOT/.artifacts"
  mkdir -p "$SPEC_RUN"
}

spec_adopt_setup
run_script adopt "$SPEC_PD/sp-01-01-26/plan.md" --run-dir "$SPEC_RUN" --assume-gated "fixture" --as "adopted-dir-01-01-26" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/adopted-dir-01-01-26/spec.md" ] \
   && cmp -s "$SPEC_PD/sp-01-01-26/spec.md" "$SPEC_PD/adopted-dir-01-01-26/spec.md"; then
  pass "55: adopt of a plan.md source copies spec.md byte-for-byte to <dest>/spec.md"
else
  fail "55: adopt of a plan.md source copies spec.md byte-for-byte to <dest>/spec.md" "code=$CODE out=[$OUT] err=[$ERR]"
fi

spec_adopt_setup
mv "$SPEC_PD/sp-01-01-26/plan.md" "$SPEC_PD/proposals/sp-01-01-26.md"
mv "$SPEC_PD/sp-01-01-26/spec.md" "$SPEC_PD/proposals/sp-01-01-26.spec.md"
rmdir "$SPEC_PD/sp-01-01-26"
run_script adopt "$SPEC_PD/proposals/sp-01-01-26.md" --run-dir "$SPEC_RUN" --assume-gated "fixture" --as "adopted-file-01-01-26" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/adopted-file-01-01-26/spec.md" ] && [ ! -e "$SPEC_PD/adopted-file-01-01-26/sp-01-01-26.spec.md" ] \
   && cmp -s "$SPEC_PD/proposals/sp-01-01-26.spec.md" "$SPEC_PD/adopted-file-01-01-26/spec.md"; then
  pass "56: adopt of a <id>.md source copies <id>.spec.md byte-for-byte into the destination"
else
  fail "56: adopt of a <id>.md source copies <id>.spec.md byte-for-byte into the destination" \
    "code=$CODE out=[$OUT] err=[$ERR] ls=[$(ls "$SPEC_PD"/adopted-file-01-01-26 2>&1)]"
fi

spec_adopt_setup
rm "$SPEC_PD/sp-01-01-26/spec.md"
run_script adopt "$SPEC_PD/sp-01-01-26/plan.md" --run-dir "$SPEC_RUN" --assume-gated "fixture" --as "adopted-none-01-01-26" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/adopted-none-01-01-26/plan.md" ] \
   && [ -z "$(find "$SPEC_PD/adopted-none-01-01-26" -name '*spec.md')" ]; then
  pass "57: adopt without a source spec creates no spec file"
else
  fail "57: adopt without a source spec creates no spec file" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# Cases 58-60: race-review.md is an allowed plan-dir record
race_scratch=$(new_scratch)
race_plans_dir="$race_scratch/project-plans"
mkdir -p "$race_plans_dir/proposals" "$race_plans_dir/completed" "$race_plans_dir/race-a-01-01-26"
cp "$clean_plans_dir/good-plan-01-01-26/plan.md" "$race_plans_dir/race-a-01-01-26/plan.md"
printf '# race-review\n' >"$race_plans_dir/race-a-01-01-26/race-review.md"
run_script check --root "$race_scratch" --plans-dir "$race_plans_dir"
if [ "$CODE" -eq 0 ] && ! printf '%s\n' "$OUT" | grep -q '^FAIL:'; then
  pass "58: check passes a plan dir containing race-review.md"
else
  fail "58: check passes a plan dir containing race-review.md" "code=$CODE out=[$OUT]"
fi

printf 'x\n' >"$race_plans_dir/race-a-01-01-26/notes.txt"
run_script check --root "$race_scratch" --plans-dir "$race_plans_dir"
if [ "$CODE" -ne 0 ] && printf '%s\n' "$OUT" | grep '^FAIL:' | grep -q 'notes.txt'; then
  pass "59: check still refuses an unrelated unknown file beside race-review.md"
else
  fail "59: check still refuses an unrelated unknown file beside race-review.md" "code=$CODE out=[$OUT]"
fi
run_script archive "$race_plans_dir/race-a-01-01-26" --root "$race_scratch" --plans-dir "$race_plans_dir"
if [ "$CODE" -ne 0 ] && [ -d "$race_plans_dir/race-a-01-01-26" ]; then
  pass "59b: archive still refuses an unrelated unknown file beside race-review.md"
else
  fail "59b: archive still refuses an unrelated unknown file beside race-review.md" "code=$CODE out=[$OUT] err=[$ERR]"
fi

rm -f "$race_plans_dir/race-a-01-01-26/notes.txt"
run_script archive "$race_plans_dir/race-a-01-01-26" --root "$race_scratch" --plans-dir "$race_plans_dir"
if [ "$CODE" -eq 0 ] \
   && [ -f "$race_plans_dir/completed/race-a-01-01-26.md" ] \
   && [ ! -e "$race_plans_dir/race-a-01-01-26" ]; then
  pass "60: archive moves plan.md to completed/ and removes race-review.md"
else
  fail "60: archive moves plan.md to completed/ and removes race-review.md" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# empty_spec_case <label> <spec-body> [extra archive args...] -- refuses, tree unchanged, stderr names missing rows.
empty_spec_case() {
  local label="$1" body="$2"
  shift 2
  new_spec_repo '`met`'
  printf '%b' "$body" >"$SPEC_PD/sp-01-01-26/spec.md"
  git -C "$SPEC_ROOT" add -A
  git -C "$SPEC_ROOT" commit -q -m "empty spec"
  local before after
  before=$(tree_fingerprint "$SPEC_PD")
  run_script archive "$SPEC_PD/sp-01-01-26" "$@" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
  after=$(tree_fingerprint "$SPEC_PD")
  if [ "$CODE" -ne 0 ] && [ "$before" = "$after" ] && [ -f "$SPEC_PD/sp-01-01-26/spec.md" ] \
     && [ ! -e "$SPEC_PD/completed/sp-01-01-26.md" ] && [ ! -e "$SPEC_PD/completed/sp-01-01-26.spec.md" ]; then
    pass "$label"
  else
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
  fi
}

empty_spec_case "61: archive refuses a spec.md with no Specs section" '# Spec: job\n'
empty_spec_case "62: archive refuses a Specs table with header and separator only" '# Spec: job\n\n## Specs\n\n| ID | Spec | Status |\n|----|------|--------|\n'
empty_spec_case "63: archive refuses a Specs table whose IDs are not S<n>" '# Spec: job\n\n## Specs\n\n| ID | Spec | Status |\n|----|------|--------|\n| X1 | thing | `met` |\n'

empty_spec_case "64: refusal for a spec.md with no Specs rows" '# Spec: job\n'
if printf '%s' "$ERR" | grep -q 'no Specs rows' && ! printf '%s' "$ERR" | grep -q 'not met/dropped'; then
  pass "64b: stderr says 'no Specs rows' and not the open-row message"
else
  fail "64b: stderr says 'no Specs rows' and not the open-row message" "err=[$ERR]"
fi

empty_spec_case "65: --force-incomplete does not bypass the no-Specs-rows refusal" '# Spec: job\n' --force-incomplete "reason"
if printf '%s' "$ERR" | grep -q 'no Specs rows'; then
  pass "65b: forced refusal still names no Specs rows"
else
  fail "65b: forced refusal still names no Specs rows" "err=[$ERR]"
fi

spec_archive_case "66: positive control, all-met spec archives" ok '`met`' '`met`'

new_spec_repo '`open`'
run_script archive "$SPEC_PD/sp-01-01-26" --force-incomplete "reason" --root "$SPEC_ROOT" --plans-dir "$SPEC_PD"
if [ "$CODE" -eq 0 ] && [ -f "$SPEC_PD/completed/sp-01-01-26.spec.md" ] && [ ! -e "$SPEC_PD/sp-01-01-26" ]; then
  pass "67: positive control, --force-incomplete with an open row archives"
else
  fail "67: positive control, --force-incomplete with an open row archives" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# Cases 68-77: value flags without a value, and --commit
missing_value_case() {
  local label="$1" flag="$2"
  shift 2
  local out_f err_f code
  out_f=$(mktemp)
  err_f=$(mktemp)
  timeout 5 "$SCRIPT" "$@" "$flag" >"$out_f" 2>"$err_f"
  code=$?
  if [ "$code" -eq 1 ] && [ -s "$err_f" ]; then
    pass "$label"
  else
    fail "$label" "code=$code err=[$(cat "$err_f")]"
  fi
  rm -f "$out_f" "$err_f"
}

mv_root=$(new_scratch)
mkdir -p "$mv_root/project-plans/proposals" "$mv_root/project-plans/completed"
for mv_flag in --plans-dir --root --by --force-incomplete; do
  missing_value_case "68: archive $mv_flag with no value is a usage error (exit 1, no hang)" "$mv_flag" archive "$mv_root/project-plans/x-01-01-26"
done
for mv_flag in --run-dir --as --gate-record --assume-gated --explored-at --anchors; do
  missing_value_case "68: adopt $mv_flag with no value is a usage error (exit 1, no hang)" "$mv_flag" adopt "$mv_root/project-plans/x-01-01-26/plan.md"
done

CM_ID_MOVE="pm-01-01-26"
new_commit_repo() {
  CM_ROOT=$(new_scratch)
  CM_PD="$CM_ROOT/project-plans"
  mkdir -p "$CM_PD/proposals" "$CM_PD/completed" "$CM_PD/ar-01-01-26"
  printf '# PM\n' >"$CM_PD/proposals/pm-01-01-26.md"
  printf '# Spec: pm\n' >"$CM_PD/proposals/pm-01-01-26.spec.md"
  printf '# review\n' >"$CM_PD/proposals/pm-01-01-26.plan-review.md"
  printf '# SUP\n' >"$CM_PD/proposals/sup-01-01-26.md"
  printf '# Spec: sup\n' >"$CM_PD/proposals/sup-01-01-26.spec.md"
  printf '# review\n' >"$CM_PD/proposals/sup-01-01-26.plan-review.md"
  printf '# story\n' >"$CM_PD/proposals/sup-01-01-26.story.md"
  printf '# Succ\n\nSupersedes sup-01-01-26 because reasons.\n' >"$CM_PD/proposals/succ-01-01-26.md"
  printf '# Spec: succ\n' >"$CM_PD/proposals/succ-01-01-26.spec.md"
  printf '# AR\n\n## Phase syllabus\n- [x] Phase 1: Something\n  - [x] 1.1: First subphase\n' >"$CM_PD/ar-01-01-26/plan.md"
  printf '# review\n' >"$CM_PD/ar-01-01-26/plan-review.md"
  printf 'base\n' >"$CM_ROOT/other.txt"
  git -C "$CM_ROOT" init -q
  git -C "$CM_ROOT" config user.email "plan-lifecycle-test@example.com"
  git -C "$CM_ROOT" config user.name "plan-lifecycle-test"
  git -C "$CM_ROOT" add -A
  git -C "$CM_ROOT" commit -q -m "commit fixture"
  CM_FLAGS=(--root "$CM_ROOT" --plans-dir "$CM_PD")
}

cm_count() { git -C "$CM_ROOT" rev-list --count HEAD; }
cm_files() { git -C "$CM_ROOT" diff-tree --no-commit-id --name-only -r --no-renames HEAD | LC_ALL=C sort; }

commit_ok_case() {
  local label="$1" sub="$2" id="$3"
  shift 3
  local before msg files status other
  before=$(cm_count)
  printf 'dirty\n' >"$CM_ROOT/other.txt"
  run_script "$sub" "$@" --commit "${CM_FLAGS[@]}"
  msg=$(git -C "$CM_ROOT" log -1 --format=%s)
  files=$(cm_files)
  status=$(git -C "$CM_ROOT" status --porcelain -- "$CM_PD")
  other=$(git -C "$CM_ROOT" status --porcelain -- other.txt)
  if [ "$CODE" -eq 0 ] \
     && [ "$(cm_count)" -eq $((before + 1)) ] \
     && [ "$msg" = "chore(plans): $sub $id" ] \
     && [ -z "$status" ] \
     && ! printf '%s\n' "$files" | grep -qv '^project-plans/' \
     && [ -n "$files" ] \
     && [ "$other" = " M other.txt" ]; then
    pass "$label"
  else
    fail "$label" "code=$CODE count=$(cm_count)/$before msg=[$msg] files=[$files] status=[$status] other=[$other] err=[$ERR]"
  fi
}

new_commit_repo
commit_ok_case "69: promote --commit makes one scoped commit with the exact message" promote pm-01-01-26 "$CM_PD/proposals/pm-01-01-26.md"
if cm_files | grep -qx 'project-plans/proposals/pm-01-01-26.md' \
   && cm_files | grep -qx 'project-plans/pm-01-01-26/plan.md' \
   && cm_files | grep -qx 'project-plans/proposals/pm-01-01-26.spec.md' \
   && cm_files | grep -qx 'project-plans/pm-01-01-26/spec.md'; then
  pass "69b: promote commit file list covers source and destination paths"
else
  fail "69b: promote commit file list covers source and destination paths" "files=[$(cm_files)]"
fi

new_commit_repo
commit_ok_case "70: archive --commit makes one scoped commit with the exact message" archive ar-01-01-26 "$CM_PD/ar-01-01-26"
if cm_files | grep -qx 'project-plans/completed/ar-01-01-26.md' \
   && cm_files | grep -qx 'project-plans/ar-01-01-26/plan.md'; then
  pass "70b: archive commit file list covers source and destination paths"
else
  fail "70b: archive commit file list covers source and destination paths" "files=[$(cm_files)]"
fi

new_commit_repo
commit_ok_case "71: supersede --commit makes one scoped commit with the exact message" supersede sup-01-01-26 "$CM_PD/proposals/sup-01-01-26.md" --by "$CM_PD/proposals/succ-01-01-26.md"
leftover=$(find "$CM_PD/proposals" -name 'sup-01-01-26*' | wc -l | tr -d ' ')
if [ "$leftover" -eq 0 ] \
   && cm_files | grep -qx 'project-plans/proposals/sup-01-01-26.md' \
   && cm_files | grep -qx 'project-plans/proposals/sup-01-01-26.spec.md' \
   && cm_files | grep -qx 'project-plans/proposals/sup-01-01-26.plan-review.md' \
   && cm_files | grep -qx 'project-plans/proposals/sup-01-01-26.story.md'; then
  pass "71b: supersede removes .spec.md, .plan-review.md, .story.md siblings and commits their removal"
else
  fail "71b: supersede removes .spec.md, .plan-review.md, .story.md siblings and commits their removal" "leftover=$leftover files=[$(cm_files)]"
fi

new_commit_repo
rm "$CM_PD/proposals/sup-01-01-26.story.md" "$CM_PD/proposals/sup-01-01-26.plan-review.md"
git -C "$CM_ROOT" add -A
git -C "$CM_ROOT" commit -q -m "drop optional siblings"
run_script supersede "$CM_PD/proposals/sup-01-01-26.md" --by "$CM_PD/proposals/succ-01-01-26.md" --commit "${CM_FLAGS[@]}"
if [ "$CODE" -eq 0 ] && [ ! -e "$CM_PD/proposals/sup-01-01-26.md" ] && [ ! -e "$CM_PD/proposals/sup-01-01-26.spec.md" ] \
   && [ -z "$(git -C "$CM_ROOT" status --porcelain -- "$CM_PD")" ]; then
  pass "72: supersede --commit succeeds when optional siblings are absent"
else
  fail "72: supersede --commit succeeds when optional siblings are absent" "code=$CODE err=[$ERR]"
fi

new_commit_repo
before=$(cm_count)
run_script promote "$CM_PD/proposals/pm-01-01-26.md" "${CM_FLAGS[@]}"
if [ "$CODE" -eq 0 ] && [ "$(cm_count)" -eq "$before" ] && [ -f "$CM_PD/pm-01-01-26/plan.md" ]; then
  pass "73: promote without --commit moves files but makes no commit"
else
  fail "73: promote without --commit moves files but makes no commit" "code=$CODE err=[$ERR]"
fi

new_commit_repo
before=$(cm_count)
run_script archive "$CM_PD/ar-01-01-26" "${CM_FLAGS[@]}"
if [ "$CODE" -eq 0 ] && [ "$(cm_count)" -eq "$before" ]; then
  pass "74: archive without --commit makes no commit"
else
  fail "74: archive without --commit makes no commit" "code=$CODE err=[$ERR]"
fi

for dry_sub in promote archive supersede; do
  new_commit_repo
  case "$dry_sub" in
    promote) dry_args=("$CM_PD/proposals/pm-01-01-26.md") ;;
    archive) dry_args=("$CM_PD/ar-01-01-26") ;;
    supersede) dry_args=("$CM_PD/proposals/sup-01-01-26.md" --by "$CM_PD/proposals/succ-01-01-26.md") ;;
  esac
  before=$(cm_count)
  fp_before=$(tree_fingerprint "$CM_PD")
  run_script "$dry_sub" "${dry_args[@]}" --commit --dry-run "${CM_FLAGS[@]}"
  fp_after=$(tree_fingerprint "$CM_PD")
  if [ "$CODE" -eq 0 ] && [ "$(cm_count)" -eq "$before" ] && [ "$fp_before" = "$fp_after" ] \
     && [ -z "$(git -C "$CM_ROOT" status --porcelain)" ]; then
    pass "75: $dry_sub --commit --dry-run makes no commit and no change"
  else
    fail "75: $dry_sub --commit --dry-run makes no commit and no change" "code=$CODE err=[$ERR]"
  fi
done

for stage_sub in promote archive supersede; do
  new_commit_repo
  case "$stage_sub" in
    promote) stage_args=("$CM_PD/proposals/pm-01-01-26.md") ;;
    archive) stage_args=("$CM_PD/ar-01-01-26") ;;
    supersede) stage_args=("$CM_PD/proposals/sup-01-01-26.md" --by "$CM_PD/proposals/succ-01-01-26.md") ;;
  esac
  printf 'staged\n' >"$CM_ROOT/other.txt"
  git -C "$CM_ROOT" add other.txt
  before=$(cm_count)
  run_script "$stage_sub" "${stage_args[@]}" --commit "${CM_FLAGS[@]}"
  staged_after=$(git -C "$CM_ROOT" diff --cached --name-only | grep -c '^other.txt$' || true)
  if [ "$CODE" -ne 0 ] && [ "$(cm_count)" -eq "$before" ] && [ "$staged_after" -eq 1 ] && [ -n "$ERR" ]; then
    pass "76: $stage_sub --commit refuses when the index has staged changes outside the moved paths"
  else
    fail "76: $stage_sub --commit refuses when the index has staged changes outside the moved paths" "code=$CODE count=$(cm_count)/$before staged_after=$staged_after err=[$ERR]"
  fi
done

new_commit_repo
run_script promote "$CM_PD/proposals/pm-01-01-26.md" --commit "${CM_FLAGS[@]}"
body_lines=$(git -C "$CM_ROOT" log -1 --format=%B | grep -c . || true)
if [ "$body_lines" -eq 1 ] && ! git -C "$CM_ROOT" log -1 --format=%B | grep -qiE 'claude|anthropic|co-authored-by|session'; then
  pass "77: --commit message is the single subject line, no trailer"
else
  fail "77: --commit message is the single subject line, no trailer" "body_lines=$body_lines"
fi

# Cases 78-79: unfinished-items.md and .gitattributes in proposals/
ui_check() {
  UI_ROOT=$(new_scratch)
  build_clean_fixture "$UI_ROOT"
  UI_PD="$UI_ROOT/project-plans"
}

ui_expect_pass() {
  local label="$1" fc
  run_script check --root "$UI_ROOT" --plans-dir "$UI_PD"
  fc=$(printf '%s\n' "$OUT" | grep -c '^FAIL:' || true)
  if [ "$CODE" -eq 0 ] && [ "$fc" -eq 0 ]; then
    pass "$label"
  else
    fail "$label" "code=$CODE fail_count=$fc out=[$OUT]"
  fi
}

ui_expect_fail() {
  local label="$1" fc
  run_script check --root "$UI_ROOT" --plans-dir "$UI_PD"
  fc=$(printf '%s\n' "$OUT" | grep -c '^FAIL:' || true)
  if [ "$CODE" -ne 0 ] && [ "$fc" -ge 1 ]; then
    pass "$label"
  else
    fail "$label" "code=$CODE fail_count=$fc out=[$OUT]"
  fi
}

ui_check
printf '# Unfinished items\n' >"$UI_PD/proposals/unfinished-items.md"
ui_expect_pass "78a: check passes with proposals/unfinished-items.md"

ui_check
printf '* text\n' >"$UI_PD/proposals/.gitattributes"
ui_expect_pass "78b: check passes with a .gitattributes dotfile in proposals/"

ui_check
printf '# Unfinished items\n' >"$UI_PD/proposals/unfinished-items.md"
printf '* text\n' >"$UI_PD/proposals/.gitattributes"
ui_expect_pass "78c: check passes with unfinished-items.md and .gitattributes together"

for ui_name in unfinished-items.spec.md unfinished-items.txt other-list.md; do
  ui_check
  printf 'x\n' >"$UI_PD/proposals/$ui_name"
  ui_expect_fail "79: check still fails for proposals/$ui_name"
done

ui_check
printf '# Unfinished items\n' >"$UI_PD/unfinished-items.md"
ui_expect_fail "79b: check still fails for unfinished-items.md at the plans dir root"

# Cases 80-82: a value flag refuses a next word that starts with --
new_open_plan_repo() {
  new_commit_repo
  printf '# AR\n\n## Phase syllabus\n- [ ] Phase 1: Something\n  - [ ] 1.1: First subphase\n' >"$CM_PD/ar-01-01-26/plan.md"
  printf '# Spec: ar\n\n## Specs\n\n| ID | Spec | Status |\n|----|------|--------|\n| S1 | thing works | `open` |\n' >"$CM_PD/ar-01-01-26/spec.md"
  git -C "$CM_ROOT" add -A
  git -C "$CM_ROOT" commit -q -m "open plan fixture"
}

dash_refusal_case() {
  local label="$1" flag="$2"
  local before
  before=$(cm_count)
  run_script archive "$CM_PD/ar-01-01-26" "$flag" --commit "${CM_FLAGS[@]}"
  if [ "$CODE" -eq 1 ] \
     && printf '%s' "$ERR" | grep -qF -- "plan-lifecycle: flag $flag requires a value" \
     && [ -d "$CM_PD/ar-01-01-26" ] \
     && [ -z "$(ls -A "$CM_PD/completed")" ] \
     && [ "$(cm_count)" -eq "$before" ]; then
    pass "$label"
  else
    fail "$label" "code=$CODE count=$(cm_count)/$before completed=[$(ls "$CM_PD/completed")] err=[$ERR]"
  fi
}

new_open_plan_repo
dash_refusal_case "80: archive --force-incomplete --commit refuses, plan unmoved, no commit" --force-incomplete

new_open_plan_repo
dash_refusal_case "81: archive --by --commit refuses with the flag named" --by

new_open_plan_repo
before=$(cm_count)
run_script archive "$CM_PD/ar-01-01-26" --force-incomplete "a normal reason" "${CM_FLAGS[@]}"
if [ "$CODE" -eq 0 ] && [ -f "$CM_PD/completed/ar-01-01-26.md" ] && [ ! -d "$CM_PD/ar-01-01-26" ]; then
  pass "82: positive control, --force-incomplete with an ordinary reason still archives"
else
  fail "82: positive control, --force-incomplete with an ordinary reason still archives" "code=$CODE err=[$ERR]"
fi

for dv_flag in --plans-dir --root; do
  new_open_plan_repo
  before=$(cm_count)
  run_script archive "$CM_PD/ar-01-01-26" "$dv_flag" --commit
  if [ "$CODE" -eq 1 ] \
     && printf '%s' "$ERR" | grep -qF -- "plan-lifecycle: flag $dv_flag requires a value" \
     && [ -d "$CM_PD/ar-01-01-26" ] && [ "$(cm_count)" -eq "$before" ]; then
    pass "83: archive $dv_flag --commit refuses with the flag named"
  else
    fail "83: archive $dv_flag --commit refuses with the flag named" "code=$CODE err=[$ERR]"
  fi
done

for dv_flag in --run-dir --as --gate-record --assume-gated --explored-at --anchors; do
  new_open_plan_repo
  run_script adopt "$CM_PD/ar-01-01-26/plan.md" "$dv_flag" --dry-run "${CM_FLAGS[@]}"
  if [ "$CODE" -eq 1 ] && printf '%s' "$ERR" | grep -qF -- "plan-lifecycle: flag $dv_flag requires a value"; then
    pass "84: adopt $dv_flag --dry-run refuses with the flag named"
  else
    fail "84: adopt $dv_flag --dry-run refuses with the flag named" "code=$CODE err=[$ERR]"
  fi
done

q_scratch=$(new_scratch)
q_pd="$q_scratch/project-plans"
mkdir -p "$q_pd/proposals" "$q_pd/completed" "$q_pd/qa-01-01-26"
cp "$clean_plans_dir/good-plan-01-01-26/plan.md" "$q_pd/qa-01-01-26/plan.md"
printf '# questions\n' >"$q_pd/qa-01-01-26/questions.md"
run_script check --root "$q_scratch" --plans-dir "$q_pd"
if [ "$CODE" -eq 0 ] && ! printf '%s\n' "$OUT" | grep -q '^FAIL:'; then
  pass "85: check passes a plan dir containing questions.md"
else
  fail "85: check passes a plan dir containing questions.md" "code=$CODE out=[$OUT]"
fi

printf 'x\n' >"$q_pd/qa-01-01-26/notes.txt"
run_script archive "$q_pd/qa-01-01-26" --root "$q_scratch" --plans-dir "$q_pd"
if [ "$CODE" -ne 0 ] && [ -d "$q_pd/qa-01-01-26" ]; then
  pass "86: archive still refuses an unknown file beside questions.md"
else
  fail "86: archive still refuses an unknown file beside questions.md" "code=$CODE err=[$ERR]"
fi

rm -f "$q_pd/qa-01-01-26/notes.txt"
run_script archive "$q_pd/qa-01-01-26" --root "$q_scratch" --plans-dir "$q_pd"
if [ "$CODE" -eq 0 ] && [ -f "$q_pd/completed/qa-01-01-26.md" ] && [ ! -e "$q_pd/qa-01-01-26" ]; then
  pass "87: archive accepts a plan dir holding questions.md and removes it"
else
  fail "87: archive accepts a plan dir holding questions.md and removes it" "code=$CODE err=[$ERR]"
fi

q2_scratch=$(new_scratch)
q2_pd="$q2_scratch/project-plans"
mkdir -p "$q2_pd/proposals" "$q2_pd/completed"
cp "$clean_plans_dir/good-plan-01-01-26/plan.md" "$q2_pd/proposals/qb-01-01-26.md"
printf '# questions\n' >"$q2_pd/proposals/qb-01-01-26.questions.md"
run_script check --root "$q2_scratch" --plans-dir "$q2_pd"
if [ "$CODE" -eq 0 ] && ! printf '%s\n' "$OUT" | grep -q '^FAIL:'; then
  pass "88: check passes a proposals/ questions sibling"
else
  fail "88: check passes a proposals/ questions sibling" "code=$CODE out=[$OUT]"
fi

printf 'x\n' >"$q2_pd/proposals/qb-01-01-26.bogus.md"
run_script check --root "$q2_scratch" --plans-dir "$q2_pd"
if [ "$CODE" -ne 0 ] && printf '%s\n' "$OUT" | grep '^FAIL:' | grep -q 'bogus'; then
  pass "89: check still refuses an unknown proposals/ sibling"
else
  fail "89: check still refuses an unknown proposals/ sibling" "code=$CODE out=[$OUT]"
fi
rm -f "$q2_pd/proposals/qb-01-01-26.bogus.md"

run_script promote "$q2_pd/proposals/qb-01-01-26.md" --root "$q2_scratch" --plans-dir "$q2_pd"
if [ "$CODE" -eq 0 ] && [ -f "$q2_pd/qb-01-01-26/questions.md" ] && [ ! -e "$q2_pd/proposals/qb-01-01-26.questions.md" ]; then
  pass "90: promote moves the questions sibling to questions.md"
else
  fail "90: promote moves the questions sibling to questions.md" "code=$CODE err=[$ERR]"
fi

q3_scratch=$(new_scratch)
q3_pd="$q3_scratch/project-plans"
mkdir -p "$q3_pd/proposals" "$q3_pd/completed"
cp "$clean_plans_dir/good-plan-01-01-26/plan.md" "$q3_pd/proposals/old-01-01-26.md"
cp "$clean_plans_dir/good-plan-01-01-26/plan.md" "$q3_pd/proposals/succ-01-01-26.md"
printf 'supersedes old-01-01-26\n' >>"$q3_pd/proposals/succ-01-01-26.md"
printf '# questions\n' >"$q3_pd/proposals/old-01-01-26.questions.md"
run_script supersede "$q3_pd/proposals/old-01-01-26.md" --by "$q3_pd/proposals/succ-01-01-26.md" --root "$q3_scratch" --plans-dir "$q3_pd"
if [ "$CODE" -eq 0 ] && [ ! -e "$q3_pd/proposals/old-01-01-26.questions.md" ] && [ ! -e "$q3_pd/proposals/old-01-01-26.md" ]; then
  pass "91: supersede removes the questions sibling"
else
  fail "91: supersede removes the questions sibling" "code=$CODE err=[$ERR]"
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
if [ "$TOTAL_FAIL" -eq 0 ]; then
  exit 0
else
  exit 1
fi
