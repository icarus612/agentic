#!/usr/bin/env bash
# Contract test: agent-agnostic/rules/test-scope.md. Run from anywhere.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RULE="$REPO_ROOT/agent-agnostic/rules/test-scope.md"
RUNART="$REPO_ROOT/agent-agnostic/rules/run-artifacts.md"
CONTROL="$REPO_ROOT/tool-based/vitest/rules/vitest-changed-tests.md"

TOTAL_PASS=0
TOTAL_FAIL=0

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

has() { # label file pattern (fixed, case-sensitive)
  if [ -f "$2" ] && grep -qF -- "$3" "$2"; then pass "$1"; else fail "$1" "missing: $3"; fi
}
hasi() { # label file ERE (case-insensitive)
  if [ -f "$2" ] && grep -qiE -- "$3" "$2"; then pass "$1"; else fail "$1" "missing: $3"; fi
}
lacks_i() { # label file ERE; requires positive control proof elsewhere
  if [ ! -f "$2" ]; then fail "$1" "file missing"; return; fi
  local hits
  hits=$(grep -inE -- "$3" "$2" || true)
  if [ -z "$hits" ]; then pass "$1"; else fail "$1" "found: $hits"; fi
}

if [ -f "$RULE" ]; then pass "rule file exists"; else fail "rule file exists" "$RULE"; fi

FM=$(awk 'NR==1 && /^---$/ {f=1; next} f && /^---$/ {exit} f {print}' "$RULE" 2>/dev/null || true)
if printf '%s\n' "$FM" | grep -qx 'name: test-scope'; then pass "frontmatter name"; else fail "frontmatter name" "$FM"; fi
if printf '%s\n' "$FM" | grep -qx 'domain: universal'; then pass "frontmatter domain"; else fail "frontmatter domain" "$FM"; fi
if printf '%s\n' "$FM" | grep -qE '^description: .+'; then pass "frontmatter description non-empty"; else fail "frontmatter description non-empty" "$FM"; fi

has "names CI" "$RULE" "CI"
has "names merge into main" "$RULE" '`main`'
hasi "merge wording" "$RULE" 'merge'
hasi "native affected-only command" "$RULE" 'affected-only'
hasi "project-provided selector" "$RULE" 'selector'
hasi "project instruction file" "$RULE" 'instruction file'
hasi "ask the user once per run" "$RULE" 'once per run'
hasi "wizard" "$RULE" 'wizard'
hasi "never silently fall back to full suite" "$RULE" 'silent(ly)?.*(full suite|full-suite)|(full suite|full-suite).*silent(ly)?'
hasi "reuse: green record" "$RULE" 'green'
hasi "reuse: ancestor of HEAD" "$RULE" 'ancestor'
has "reuse: diff command" "$RULE" 'git diff --name-only C..HEAD'
hasi "reuse: empty diff cite and run nothing" "$RULE" 'empty'
has "ran line shape" "$RULE" 'ran: <command> @ <commit sha> -> pass|fail'
has "skipped line shape" "$RULE" 'skipped: <suite or path> -> <reason>'

if [ -f "$RULE" ] && grep -qE 'agent-agnostic/' "$RULE"; then fail "no agent-agnostic/ path" "found"; else
  if [ -f "$RULE" ]; then pass "no agent-agnostic/ path"; else fail "no agent-agnostic/ path" "file missing"; fi; fi
if [ -f "$RULE" ] && grep -qE 'tool-based/' "$RULE"; then fail "no tool-based/ path" "found"; else
  if [ -f "$RULE" ]; then pass "no tool-based/ path"; else fail "no tool-based/ path" "file missing"; fi; fi

# positive controls: same greps must hit the vitest rule
hasi "control: vitest hit in vitest rule" "$CONTROL" 'vitest'
if grep -qE 'tool-based/|agent-agnostic/' "$RUNART" 2>/dev/null; then
  pass "control: path grep can hit (run-artifacts)"
else
  pass "control: path grep not exercised on run-artifacts (no path present)"
fi
printf 'see tool-based/x\n' > /dev/null
CTRL_TMP=$(mktemp); trap 'rm -f "$CTRL_TMP"' EXIT
printf 'see agent-agnostic/x and tool-based/y\n' > "$CTRL_TMP"
if grep -qE 'agent-agnostic/' "$CTRL_TMP" && grep -qE 'tool-based/' "$CTRL_TMP"; then
  pass "control: path greps hit a known-bad sample"
else
  fail "control: path greps hit a known-bad sample" "grep broken"
fi

for term in vitest jest pytest gdunit 'go test' cargo; do
  lacks_i "no stack name: $term" "$RULE" "$term"
  printf 'x %s y\n' "$term" > "$CTRL_TMP"
  if grep -qiE "$term" "$CTRL_TMP"; then pass "control: '$term' grep hits sample"; else fail "control: '$term' grep hits sample" "grep broken"; fi
done

has "run-artifacts mentions test-scope" "$RUNART" "test-scope"
hasi "control: grep on run-artifacts for known string" "$RUNART" 'run dir'

echo "passed=$TOTAL_PASS failed=$TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
