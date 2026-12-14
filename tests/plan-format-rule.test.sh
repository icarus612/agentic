#!/usr/bin/env bash
# Contract test for the pre-syllabus warning and Post-landing checks wiring in plan-format, planner and plan-<type> modules.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLAN="$REPO_ROOT/agent-agnostic/rules/plan-format.md"
PLANNER="$REPO_ROOT/agent-agnostic/agents/planner.md"
MODDIR="$REPO_ROOT/agent-agnostic/agents/planner"
WARN='[!WARNING]'
PLC='Post-landing checks'
PLC_H='## Post-landing checks'

PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

has() { grep -qF -- "$2" "$1"; }

check() {
  local label="$1"
  shift
  if "$@"; then ok "$label"; else bad "$label"; fi
}

expect_fail() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then bad "$label (check passed on mutated copy)"; else ok "$label"; fi
}

all_present() {
  local tag="$1" f="$2" lit rc=0
  shift 2
  [ -f "$f" ] || { echo "$tag file missing: $f"; return 1; }
  for lit in "$@"; do
    has "$f" "$lit" || { echo "$tag missing: $lit"; rc=1; }
  done
  return $rc
}

none_present() {
  local tag="$1" f="$2" lit rc=0
  shift 2
  [ -f "$f" ] || { echo "$tag file missing: $f"; return 1; }
  for lit in "$@"; do
    has "$f" "$lit" && { echo "$tag has: $lit"; rc=1; }
  done
  return $rc
}

core() { all_present CORE "$1" "$WARN" "$PLC_H"; }

pf_rule() {
  local f="$1" rc=0
  all_present PFR "$f" "$WARN" "$PLC_H" '## Phase syllabus' || return 1
  grep -qiE 'plain bullets?' "$f" || { echo "PFR no 'plain bullets'"; rc=1; }
  grep -qiE 'checkbox' "$f" || { echo "PFR no 'checkbox'"; rc=1; }
  grep -qiE 'spec status|status' "$f" || { echo "PFR no spec status mention"; rc=1; }
  grep -qiE 'between.*title|title.*(and|before).*(Phase syllabus|syllabus)' "$f" || { echo "PFR no placement between title and syllabus"; rc=1; }
  return $rc
}

planner_rule() {
  local f="$1" rc=0
  all_present PLR "$f" "$WARN" "$PLC_H" || return 1
  grep -qiE 'hook' "$f" || { echo "PLR no hook mention"; rc=1; }
  grep -qiE 'installed' "$f" || { echo "PLR no 'installed' mention"; rc=1; }
  grep -qiE 'syllabus' "$f" || { echo "PLR no syllabus mention"; rc=1; }
  grep -iE 'syllabus' "$f" | grep -qiE '\b(not|never|no|instead|rather|outside|out of)\b' \
    || { echo "PLR no negated syllabus mention"; rc=1; }
  return $rc
}

module_has() { all_present MOD "$1" "$WARN" "$PLC"; }
module_lacks() { none_present MOD "$1" "$WARN" "$PLC"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

printf 'alpha\nbeta\n' >"$TMP/control.txt"
if has "$TMP/control.txt" 'beta' && ! has "$TMP/control.txt" 'gamma'; then
  ok "PL0 positive control"
else
  bad "PL0 positive control"
fi

check "PL1 plan-format core literals" core "$PLAN"
check "PL2 planner core literals" core "$PLANNER"
check "PL3 plan-format placement and bullet rules" pf_rule "$PLAN"
check "PL4 planner routing rules" planner_rule "$PLANNER"

for m in plan-feature plan-bugfix plan-rework plan-migration plan-live; do
  check "PL5 $m mentions both" module_has "$MODDIR/$m.md"
done

for m in plan-diagnosis plan-reconcile; do
  check "PL6 $m omits both" module_lacks "$MODDIR/$m.md"
done

for f in "$PLAN" "$PLANNER"; do
  if [ -f "$f" ]; then
    b="$(basename "$f")"
    grep -vF -e "$WARN" "$f" >"$TMP/$b.nowarn"
    expect_fail "PL7 $b without warning fails core" core "$TMP/$b.nowarn"
    grep -vF -e "$PLC_H" "$f" >"$TMP/$b.noplc"
    expect_fail "PL7 $b without heading fails core" core "$TMP/$b.noplc"
  else
    bad "PL7 $f missing"
  fi
done

if [ -f "$PLAN" ]; then
  grep -viE -e 'plain bullets?' "$PLAN" >"$TMP/pf.nobullets"
  expect_fail "PL8 plan-format without 'plain bullets' fails" pf_rule "$TMP/pf.nobullets"
  grep -viE -e 'between|title' "$PLAN" >"$TMP/pf.noplace"
  expect_fail "PL8 plan-format without placement fails" pf_rule "$TMP/pf.noplace"
fi

if [ -f "$MODDIR/plan-feature.md" ]; then
  { cat "$MODDIR/plan-feature.md"; printf '%s\n%s\n' "$WARN" "$PLC"; } >"$TMP/mod.has"
  check "PL9 module_has accepts mutated-in literals" module_has "$TMP/mod.has"
  { cat "$MODDIR/plan-diagnosis.md" 2>/dev/null; printf '%s\n' "$PLC"; } >"$TMP/mod.lacks"
  expect_fail "PL9 module_lacks rejects mutated-in literal" module_lacks "$TMP/mod.lacks"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
