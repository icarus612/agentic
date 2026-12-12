#!/usr/bin/env bash
# report-verdict.sh -> base-race-check.sh record -> validate-report.sh --kind race -> plan-lifecycle.sh check.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS_DIR="$REPO_ROOT/agent-agnostic/hooks"
export PATH="$HOOKS_DIR:$PATH"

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
fail() { echo "FAIL: $1"; [ -n "${2:-}" ] && echo "      $2"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

check_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want [$2] got [$3]"; fi
}

has_line() { grep -qxF -e "$2" "$1" 2>/dev/null; }

check_line() {
  if has_line "$2" "$3"; then pass "$1"; else fail "$1" "missing line [$3] in $2"; fi
}

git_q() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}" >/dev/null 2>&1; }

# build_fixture [inc-path inc-content]: sets FX_DIR FX_WT FX_B0 FX_H; incoming ref is branch `incoming`.
build_fixture() {
  local inc_path="${1:-}" inc_content="${2:-}"
  FX_DIR="$(mktemp -d)"
  SCRATCH_DIRS+=("$FX_DIR")
  FX_WT="$FX_DIR/wt"
  mkdir -p "$FX_WT/docs" "$FX_WT/apps/x/src" "$FX_WT/lib"
  git init -q -b main "$FX_WT"
  printf 'one\n' >"$FX_WT/docs/changelog.md"
  printf 'const a = 1\n' >"$FX_WT/apps/x/src/a.ts"
  printf 'hello\n' >"$FX_WT/lib/keep.txt"
  git_q "$FX_WT" add -A
  git_q "$FX_WT" commit -q -m base
  FX_B0="$(git -C "$FX_WT" rev-parse HEAD)"

  git_q "$FX_WT" checkout -q -b incoming
  printf 'one\nincoming entry\n' >"$FX_WT/docs/changelog.md"
  if [ -n "$inc_path" ]; then
    mkdir -p "$FX_WT/$(dirname "$inc_path")"
    printf '%s\n' "$inc_content" >"$FX_WT/$inc_path"
  fi
  git_q "$FX_WT" add -A
  git_q "$FX_WT" commit -q -m incoming

  git_q "$FX_WT" checkout -q -b run "$FX_B0"
  printf 'one\nbranch entry\n' >"$FX_WT/docs/changelog.md"
  printf 'const a = 2\nuse widget\n' >"$FX_WT/apps/x/src/a.ts"
  git_q "$FX_WT" add -A
  git_q "$FX_WT" commit -q -m branch
  FX_H="$(git -C "$FX_WT" rev-parse HEAD)"

  PLANS="$FX_DIR/plans"
  PLAN_DIR="$PLANS/demo-12-12-26"
  mkdir -p "$PLAN_DIR" "$PLANS/proposals" "$PLANS/completed"
  printf '# plan\n' >"$PLAN_DIR/plan.md"
  REVIEW="$PLAN_DIR/pr-review.md"
  REPORT="$PLAN_DIR/race-review.md"
}

# write_review [anchored|bare]: a ready/proceed round written by the real report-verdict.sh.
write_review() {
  if [ "${1:-anchored}" = "anchored" ]; then
    report-verdict.sh "$REVIEW" ready proceed 0 0 --base-sha "$FX_B0" --head-sha "$FX_H" >/dev/null
  else
    report-verdict.sh "$REVIEW" ready proceed 0 0 >/dev/null
  fi
}

# rec <extra args...>: sets RC and OUT.
rec() {
  OUT="$(bash "$HOOKS_DIR/base-race-check.sh" record "$FX_WT" --base incoming \
    --pr-review "$REVIEW" --report "$REPORT" "$@" 2>&1)"
  RC=$?
}

# assert_round <name> <expected-result>
assert_round() {
  local name="$1" result="$2" vout
  check_eq "$name: record exit 0" 0 "$RC"
  check_line "$name: result recorded" "$REPORT" "result: $result"
  vout="$(validate-report.sh --kind race "$REPORT" 2>&1)"
  check_eq "$name: validate-report --kind race exit 0" 0 "$?"
  [ -n "$vout" ] && pass "$name: validator produced output" || fail "$name: validator produced output"
  plan_out="$(plan-lifecycle.sh check "$PLAN_DIR" --plans-dir "$PLANS" 2>&1)"
  check_eq "$name: plan-lifecycle check exit 0" 0 "$?"
  case "$plan_out" in
    OK:*) pass "$name: plan-lifecycle check reports OK" ;;
    *) fail "$name: plan-lifecycle check reports OK" "$plan_out" ;;
  esac
}

echo "== positive control: the anchored review really carries base/head =="
build_fixture
write_review anchored
check_line "review carries base:" "$REVIEW" "base: $FX_B0"
check_line "review carries head:" "$REVIEW" "head: $FX_H"

echo "== clean round =="
rec --symbols "no symbol collisions"
assert_round "clean" clean
check_line "clean: anchor-base from real review" "$REPORT" "anchor-base: $FX_B0"
check_line "clean: anchor-head from real review" "$REPORT" "anchor-head: $FX_H"

echo "== R1 hit round =="
build_fixture "apps/x/src/a.ts" "const a = 3"
write_review anchored
rec --symbols "ignored"
assert_round "R1" hit
check_line "R1: bullet" "$REPORT" "- R1: apps/x/src/a.ts — changed on both sides of the race window"

echo "== R4 hit round =="
build_fixture
write_review anchored
rec --symbols "checked foo" --hit "foo()" --evidence "renamed upstream"
assert_round "R4" hit
check_line "R4: bullet" "$REPORT" "- R4: foo() — renamed upstream"

echo "== ineligible round (review without anchors) =="
build_fixture
write_review bare
rec --symbols "ignored"
assert_round "ineligible" ineligible
if grep -q -e '^- INELIGIBLE:' "$REPORT"; then pass "ineligible: INELIGIBLE bullet"; else fail "ineligible: INELIGIBLE bullet"; fi

echo "== chained rounds stay valid =="
build_fixture
write_review anchored
rec --symbols "first"
rec --symbols "second"
assert_round "chained" clean
check_eq "chained: two rounds" 2 "$(grep -c -e '^## Round [0-9]' "$REPORT")"

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
