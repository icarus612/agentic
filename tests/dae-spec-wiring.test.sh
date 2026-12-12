#!/usr/bin/env bash
# Contract test for spec.md wiring in dae planner/skill files.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AGENTS_DIR="$REPO_ROOT/agent-agnostic/agents"
PLANNER="$AGENTS_DIR/planner.md"
PLAN_FEATURE="$AGENTS_DIR/planner/plan-feature.md"
PLAN_LIVE="$AGENTS_DIR/planner/plan-live.md"
PLAN_DIAG="$AGENTS_DIR/planner/plan-diagnosis.md"
PLAN_RECON="$AGENTS_DIR/planner/plan-reconcile.md"

PASS=0
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

ok() { PASS=$((PASS + 1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

has() { grep -qF -- "$2" "$1"; }
lacks() { ! grep -qF -- "$2" "$1"; }

check() {
  local label="$1"
  shift
  if "$@"; then ok "$label"; else bad "$label"; fi
}

expect_fail() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then bad "$label (assertion passed on mutated copy)"; else ok "$label"; fi
}

# mutate_remove <src> <token> <dest>: delete token from copy
mutate_remove() {
  local src="$1" token="$2" dest="$3"
  TOKEN="$token" perl -0pe 's/\Q$ENV{TOKEN}\E//g' "$src" >"$dest"
}

# mutate_inject <src> <token> <dest>: append token to copy
mutate_inject() {
  cp "$1" "$3"
  printf '\n%s\n' "$2" >>"$3"
}

# positive control: the helpers can see a known token and a known absence
printf 'alpha beta\n' >"$TMP/control.txt"
check "PC has() finds present token" has "$TMP/control.txt" "alpha"
check "PC lacks() passes on absent token" lacks "$TMP/control.txt" "gamma"
expect_fail "PC has() fails on absent token" has "$TMP/control.txt" "gamma"
expect_fail "PC lacks() fails on present token" lacks "$TMP/control.txt" "alpha"

for f in "$PLANNER" "$PLAN_FEATURE" "$PLAN_LIVE" "$PLAN_DIAG" "$PLAN_RECON"; do
  check "PL exists: ${f#"$REPO_ROOT"/}" test -f "$f"
done

# PL: planner.md
FORBIDDEN_PLANNER='Ask of record** section `plan-format` defines'
for tok in 'spec-format' '.spec.md' 'Specs:' 'VERBATIM'; do
  check "PL planner.md contains '$tok'" has "$PLANNER" "$tok"
done
check "PL planner.md lacks forbidden phrase" lacks "$PLANNER" "$FORBIDDEN_PLANNER"

# PL: planner modules
for f in "$PLAN_FEATURE" "$PLAN_LIVE" "$PLAN_DIAG" "$PLAN_RECON"; do
  check "PL $(basename "$f") contains 'spec.md'" has "$f" "spec.md"
done
check "PL plan-live.md lacks \"plan's Ask of record\"" lacks "$PLAN_LIVE" "plan's Ask of record"

# Mutation controls: positive assertions
i=0
for tok in 'spec-format' '.spec.md' 'Specs:' 'VERBATIM'; do
  i=$((i + 1))
  mutate_remove "$PLANNER" "$tok" "$TMP/planner.m$i"
  expect_fail "MUT planner.md without '$tok' fails has" has "$TMP/planner.m$i" "$tok"
done
for f in "$PLAN_FEATURE" "$PLAN_LIVE" "$PLAN_DIAG" "$PLAN_RECON"; do
  b="$(basename "$f")"
  mutate_remove "$f" "spec.md" "$TMP/$b.m"
  expect_fail "MUT $b without 'spec.md' fails has" has "$TMP/$b.m" "spec.md"
done

# Mutation controls: negative assertions
mutate_inject "$PLANNER" "$FORBIDDEN_PLANNER" "$TMP/planner.inj"
expect_fail "MUT planner.md with forbidden phrase fails lacks" lacks "$TMP/planner.inj" "$FORBIDDEN_PLANNER"
mutate_inject "$PLAN_LIVE" "plan's Ask of record" "$TMP/live.inj"
expect_fail "MUT plan-live.md with forbidden phrase fails lacks" lacks "$TMP/live.inj" "plan's Ask of record"

# DW section (dae skill files): append here
DAE_DIR="$REPO_ROOT/agent-agnostic/skills/dae"
DW_SKILL="$DAE_DIR/SKILL.md"
DW_BUILD="$DAE_DIR/build.md"
DW_LIVE="$DAE_DIR/live.md"
DW_DIAG="$DAE_DIR/diagnose.md"
DW_SYNC="$DAE_DIR/sync.md"
DW_CONF="$DAE_DIR/confluence-mode.md"
DW_LIVE_BAD='`plan-format` owns that section'"'"'s shape'
DW_BUILD_BAD='The plan is the spec of record'

for f in "$DW_SKILL" "$DW_BUILD" "$DW_LIVE" "$DW_DIAG" "$DW_SYNC" "$DW_CONF"; do
  check "DW exists: ${f#"$REPO_ROOT"/}" test -f "$f"
done

# DW: positive assertions (also serve as controls for the negatives)
check "DW live.md contains 'spec-format'" has "$DW_LIVE" '`spec-format`'
check "DW SKILL.md contains 'spec.md'" has "$DW_SKILL" '`spec.md`'
check "DW SKILL.md contains 'mark-spec.sh'" has "$DW_SKILL" '`mark-spec.sh`'
check "DW build.md contains 'spec.md'" has "$DW_BUILD" '`spec.md`'
for f in "$DW_DIAG" "$DW_SYNC" "$DW_CONF"; do
  check "DW $(basename "$f") contains 'spec.md'" has "$f" '`spec.md`'
done

# DW: negative assertions
check "DW live.md lacks plan-format-owns phrase" lacks "$DW_LIVE" "$DW_LIVE_BAD"
check "DW build.md lacks 'plan is the spec of record'" lacks "$DW_BUILD" "$DW_BUILD_BAD"

# DW mutation controls: positive assertions
for pair in "$DW_LIVE|spec-format" "$DW_SKILL|spec.md" "$DW_SKILL|mark-spec.sh" \
  "$DW_BUILD|spec.md" "$DW_DIAG|spec.md" "$DW_SYNC|spec.md" "$DW_CONF|spec.md"; do
  f="${pair%%|*}"
  tok="${pair#*|}"
  b="$(basename "$f")"
  mutate_remove "$f" "$tok" "$TMP/dw.$b.$tok.m"
  expect_fail "MUT dae/$b without '$tok' fails has" has "$TMP/dw.$b.$tok.m" "$tok"
done

# DW mutation controls: negative assertions
mutate_inject "$DW_LIVE" "$DW_LIVE_BAD" "$TMP/dw.live.inj"
expect_fail "MUT dae/live.md with forbidden phrase fails lacks" lacks "$TMP/dw.live.inj" "$DW_LIVE_BAD"
mutate_inject "$DW_BUILD" "$DW_BUILD_BAD" "$TMP/dw.build.inj"
expect_fail "MUT dae/build.md with forbidden phrase fails lacks" lacks "$TMP/dw.build.inj" "$DW_BUILD_BAD"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
