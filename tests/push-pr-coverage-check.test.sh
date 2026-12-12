#!/usr/bin/env bash
# Extracts the <!-- review-coverage-check --> block from push-pr/SKILL.md and runs it against fixture repos with a local bare origin.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL_MD="$REPO_ROOT/agent-agnostic/skills/push-pr/SKILL.md"
HOOKS_DIR="$REPO_ROOT/agent-agnostic/hooks"
MARKER='<!-- review-coverage-check -->'

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && rm -rf "$d"
  done
}
trap cleanup EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1"; [ -n "${2:-}" ] && echo "      $2"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

marker_count=$(grep -cxF "$MARKER" "$SKILL_MD")
if [ "$marker_count" -ne 1 ]; then
  fail "00: marker occurs exactly once" "count=$marker_count"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
marker_line=$(grep -nxF "$MARKER" "$SKILL_MD" | head -1 | cut -d: -f1)

BLOCK="$(mktemp)"
SCRATCH_DIRS+=("$BLOCK")
awk -v start="$marker_line" '
  NR <= start + 1 { next }
  /^```/ { exit }
  { print }
' "$SKILL_MD" >"$BLOCK"

if [ -s "$BLOCK" ] && grep -qF 'base-race-check.sh covers' "$BLOCK" && bash -n "$BLOCK"; then
  pass "00: extracted block is non-empty, parses, and calls base-race-check.sh covers"
else
  fail "00: extracted block is non-empty, parses, and calls base-race-check.sh covers" "size=$(wc -c <"$BLOCK")"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

git_q() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}" >/dev/null 2>&1; }
W() { git -C "$WT" -c user.email=t@t -c user.name=t "$@"; }
S() { git -C "$SEED" -c user.email=t@t -c user.name=t "$@"; }

# new_repo: sets FX WT SEED PLAN_DIR PR_REVIEW; origin/main at B0, WT on branch `run`, with one branch commit.
new_repo() {
  FX="$(mktemp -d)"
  SCRATCH_DIRS+=("$FX")
  SEED="$FX/seed"
  git init -q --bare -b main "$FX/origin.git"
  git init -q -b main "$SEED"
  mkdir -p "$SEED/docs" "$SEED/src"
  printf 'l1\nl2\nl3\nl4\nl5\n' >"$SEED/docs/changelog.md"
  printf 'a1\na2\na3\na4\na5\n' >"$SEED/src/a.txt"
  git_q "$SEED" add -A
  git_q "$SEED" commit -q -m base
  git_q "$SEED" remote add origin "$FX/origin.git"
  git_q "$SEED" push -q origin main
  git clone -q "$FX/origin.git" "$FX/wt" >/dev/null 2>&1
  WT="$FX/wt"
  W checkout -q -b run
  printf 'branch\nl1\nl2\nl3\nl4\nl5\n' >"$WT/docs/changelog.md"
  printf 'b1\na2\na3\na4\na5\n' >"$WT/src/a.txt"
  W add -A
  W commit -q -m branch
  PLAN_DIR="$FX/plans/demo-12-12-26"
  mkdir -p "$PLAN_DIR"
  PR_REVIEW="$PLAN_DIR/pr-review.md"
}

# gate: record the passing PR-gate round anchored at the current merge-base and HEAD.
gate() {
  local b h
  b="$(W merge-base HEAD origin/main)"
  h="$(W rev-parse HEAD)"
  PATH="$HOOKS_DIR:$PATH" report-verdict.sh "$PR_REVIEW" ready proceed 0 0 --base-sha "$b" --head-sha "$h" >/dev/null
}

# advance_base <path> <content>: new base commit on origin/main, fetched into WT.
advance_base() {
  printf '%s' "$2" >"$SEED/$1"
  S add -A
  S commit -q -m "base moves"
  S push -q origin main
  W fetch -q origin
}

race_record() {
  PATH="$HOOKS_DIR:$PATH" base-race-check.sh record "$WT" --base origin/main \
    --pr-review "$PR_REVIEW" --report "$PLAN_DIR/race-review.md" --symbols "none" "$@" >/dev/null 2>&1
}

merge_base() { W merge -q --no-ff -m "merge origin/main" origin/main >/dev/null 2>&1; }

OUT=""
CODE=0
run_block() {
  OUT="$(WORKTREE="$WT" BASE=main PR_REVIEW="$PR_REVIEW" PATH="$HOOKS_DIR:$PATH" bash "$BLOCK" </dev/null 2>&1)"
  CODE=$?
}

expect_pass() {
  run_block
  if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -q '^COVERED: '; then pass "$1"; else fail "$1" "code=$CODE out=[$OUT]"; fi
}

expect_refuse() {
  run_block
  if [ "$CODE" -ne 0 ] && printf '%s\n' "$OUT" | grep -q '^NOT-COVERED: '; then pass "$1"; else fail "$1" "code=$CODE out=[$OUT]"; fi
}

echo "== base unmoved =="
new_repo
gate
expect_pass "unmoved: block exits 0"

echo "== base unmoved, product commit after the gate (DP-9) =="
new_repo
gate
printf 'late\n' >"$WT/src/late.txt"
W add -A
W commit -q -m "late product commit"
expect_pass "unmoved + later product commit: block exits 0"

echo "== base moved, merged, clean race round =="
new_repo
gate
advance_base docs/changelog.md $'l1\nl2\nl3\nl4\nl5\nincoming\n'
race_record
merge_base
expect_pass "race-covered: block exits 0"
grep -q 'result: clean' "$PLAN_DIR/race-review.md" && pass "race-covered: fixture round is clean" || fail "race-covered: fixture round is clean"

echo "== base moved, merged, no race round =="
new_repo
gate
advance_base docs/changelog.md $'l1\nl2\nl3\nl4\nl5\nincoming\n'
merge_base
expect_refuse "no race round: block exits non-0"

echo "== base moved, merged, hit race round =="
new_repo
gate
advance_base src/a.txt $'a1\na2\na3\na4\nincoming\n'
advance_base docs/changelog.md $'l1\nl2\nl3\nl4\nl5\nincoming\n'
race_record
merge_base
grep -q 'result: hit' "$PLAN_DIR/race-review.md" && pass "hit: fixture round is a hit" || fail "hit: fixture round is a hit"
expect_refuse "hit race round: block exits non-0"

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
