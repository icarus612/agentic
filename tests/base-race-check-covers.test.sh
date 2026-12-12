#!/usr/bin/env bash
# base-race-check covers: contract test, run with bash; exits 0 when every case passes.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/base-race-check.sh"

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

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

OUT=""
ERR=""
CODE=0
run_covers() {
  local wt="$1"
  shift
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  bash "$SCRIPT" covers "$wt" "$@" </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

first_line() { printf '%s\n' "$OUT" | head -n1; }

expect() {
  local name="$1" want_code="$2" want_line="$3" got
  got=$(first_line)
  if [ "$CODE" -eq "$want_code" ] && [ "$got" = "$want_line" ]; then
    echo "PASS: $name"
    TOTAL_PASS=$((TOTAL_PASS + 1))
  else
    echo "FAIL: $name (code=$CODE want=$want_code line=[$got] want=[$want_line] err=[$ERR])"
    TOTAL_FAIL=$((TOTAL_FAIL + 1))
  fi
}

G() { git -C "$WT" "$@"; }

commit_file() {
  local rel="$1" content="$2" msg="$3"
  mkdir -p "$WT/$(dirname "$rel")"
  printf '%s\n' "$content" >"$WT/$rel"
  G add "$rel"
  G commit -q -m "$msg"
}

# new_repo -- sets WT; base branch `basebr` at B0, HEAD on `run` at B0.
new_repo() {
  WT=$(new_scratch)
  git -C "$WT" init -q -b basebr
  G config user.email "covers-test@example.com"
  G config user.name "covers-test"
  G config commit.gpgsign false
  commit_file README.md "readme" "init"
  commit_file docs/changelog.md "# changelog" "changelog"
  commit_file src/a.txt "a" "a"
  B0=$(G rev-parse HEAD)
  G checkout -q -b run
}

# advance_base <rel> <content> -- commit on basebr, return to run.
advance_base() {
  G checkout -q basebr
  commit_file "$1" "$2" "base: $1"
  G checkout -q run
}

merge_base() {
  G merge -q --no-ff -m "merge basebr" basebr >/dev/null 2>&1
}

# write_pr_review <file> <verdict> <next> <base|-> <head|->
write_pr_review() {
  local f="$1" verdict="$2" next="$3" base="$4" head="$5"
  {
    printf '# pr-review\n\n## Round 1 — 12-12-26\n\n```\n'
    printf 'verdict: %s\nnext: %s\nblocking: 0\nnon-blocking: 0\n' "$verdict" "$next"
    [ "$base" != "-" ] && printf 'base: %s\n' "$base"
    [ "$head" != "-" ] && printf 'head: %s\n' "$head"
    printf '```\n\n### Findings\n- none\n'
  } >"$f"
}

# write_race <file> <result> <anchor-base> <anchor-head> <incoming-base>
write_race() {
  local f="$1" result="$2" ab="$3" ah="$4" ib="$5"
  {
    printf '# race-review\n\n## Round 1 — 12-12-26\n\n```\n'
    printf 'result: %s\nanchor-base: %s\nanchor-head: %s\nincoming-base: %s\n' "$result" "$ab" "$ah" "$ib"
    printf 'changelog-overlap: docs/changelog.md\n```\n\n### Hit\n\n### Checked\n- mechanical: scan clean\n- symbols: none\n'
  } >"$f"
}

NC_MOVED="NOT-COVERED: base moved since the passing round and no clean race round bridges it"

# 01: base unmoved, HEAD == reviewed head
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr01.md"; write_pr_review "$R" ready proceed "$B0" "$H"
run_covers "$WT" --base basebr --pr-review "$R"
expect "01 base unmoved, head unchanged -> COVERED base unmoved" 0 "COVERED: base unmoved since the review"

# 02: plans-only commit after review, base unmoved
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr02.md"; write_pr_review "$R" ready proceed "$B0" "$H"
commit_file project-plans/p/plan.md "plan" "plans only"
run_covers "$WT" --base basebr --pr-review "$R"
expect "02 plans-only commit after review, base unmoved -> COVERED base unmoved" 0 "COVERED: base unmoved since the review"

# 03: product commit after review, base unmoved (HEAD not compared)
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr03.md"; write_pr_review "$R" tentative proceed "$B0" "$H"
commit_file src/c.txt "c" "product after review"
run_covers "$WT" --base basebr --pr-review "$R"
expect "03 product commit after review, base unmoved -> COVERED base unmoved" 0 "COVERED: base unmoved since the review"

# 04: base merged, no race round
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr04.md"; write_pr_review "$R" ready proceed "$B0" "$H"
advance_base docs/changelog.md "# changelog
- incoming"
merge_base
run_covers "$WT" --base basebr --pr-review "$R"
expect "04 base merged, no race review -> NOT-COVERED" 1 "$NC_MOVED"

# 05: clean race round, merge changed only changelog
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr05.md"; write_pr_review "$R" ready proceed "$B0" "$H"
advance_base docs/changelog.md "# changelog
- incoming"
merge_base
BM=$(G merge-base HEAD basebr)
RR="$WT/../race05.md"; write_race "$RR" clean "$B0" "$H" "$BM"
run_covers "$WT" --base basebr --pr-review "$R" --race-review "$RR"
expect "05 clean race round + changelog-only merge -> COVERED: race" 0 "COVERED: race"

# 06: merge also edits a non-changelog file
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr06.md"; write_pr_review "$R" ready proceed "$B0" "$H"
advance_base docs/changelog.md "# changelog
- incoming"
G merge -q --no-ff --no-commit basebr >/dev/null 2>&1
printf 'sneaky\n' >"$WT/src/a.txt"
G add src/a.txt
G commit -q -m "merge with extra edit"
BM=$(G merge-base HEAD basebr)
RR="$WT/../race06.md"; write_race "$RR" clean "$B0" "$H" "$BM"
run_covers "$WT" --base basebr --pr-review "$R" --race-review "$RR"
expect "06 merge also edits non-changelog file -> NOT-COVERED" 1 "$NC_MOVED"

# 07: race round recorded a hit
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr07.md"; write_pr_review "$R" ready proceed "$B0" "$H"
advance_base docs/changelog.md "# changelog
- incoming"
merge_base
BM=$(G merge-base HEAD basebr)
RR="$WT/../race07.md"; write_race "$RR" hit "$B0" "$H" "$BM"
run_covers "$WT" --base basebr --pr-review "$R" --race-review "$RR"
expect "07 race round result hit -> NOT-COVERED" 1 "$NC_MOVED"

# 08: mismatched anchors (anchor-head differs)
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr08.md"; write_pr_review "$R" ready proceed "$B0" "$H"
advance_base docs/changelog.md "# changelog
- incoming"
merge_base
BM=$(G merge-base HEAD basebr)
RR="$WT/../race08.md"; write_race "$RR" clean "$B0" "$B0" "$BM"
run_covers "$WT" --base basebr --pr-review "$R" --race-review "$RR"
expect "08 race anchor-head mismatch -> NOT-COVERED" 1 "$NC_MOVED"

# 08b: incoming-base differs from Bm
RR="$WT/../race08b.md"; write_race "$RR" clean "$B0" "$H" "$B0"
run_covers "$WT" --base basebr --pr-review "$R" --race-review "$RR"
expect "08b race incoming-base != merge-base -> NOT-COVERED" 1 "$NC_MOVED"

# 09: legacy round without base/head
new_repo
commit_file src/b.txt "b" "work"
R="$WT/../pr09.md"; write_pr_review "$R" ready proceed - -
advance_base docs/changelog.md "# changelog
- incoming"
merge_base
run_covers "$WT" --base basebr --pr-review "$R"
expect "09 legacy round (no base/head) -> COVERED legacy" 0 "COVERED: legacy round, coverage not checked"

# 10: chained two merges, one clean race round for the final Bm
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr10.md"; write_pr_review "$R" ready proceed "$B0" "$H"
advance_base docs/changelog.md "# changelog
- incoming one"
merge_base
advance_base docs/changelog.md "# changelog
- incoming one
- incoming two"
merge_base
BM=$(G merge-base HEAD basebr)
RR="$WT/../race10.md"; write_race "$RR" clean "$B0" "$H" "$BM"
run_covers "$WT" --base basebr --pr-review "$R" --race-review "$RR"
expect "10 chained two changelog-only merges, clean race round -> COVERED: race" 0 "COVERED: race"

# 11: no passing round
new_repo
commit_file src/b.txt "b" "work"
H=$(G rev-parse HEAD)
R="$WT/../pr11.md"; write_pr_review "$R" rejected impl-wrong "$B0" "$H"
run_covers "$WT" --base basebr --pr-review "$R"
expect "11 rejected round -> NOT-COVERED no passing review round" 1 "NOT-COVERED: no passing review round"

# 11b: missing pr-review file
run_covers "$WT" --base basebr --pr-review "$WT/../absent.md"
expect "11b missing pr-review file -> NOT-COVERED no passing review round" 1 "NOT-COVERED: no passing review round"

# 12: exactly one anchor present
new_repo
commit_file src/b.txt "b" "work"
R="$WT/../pr12.md"; write_pr_review "$R" ready proceed "$B0" -
run_covers "$WT" --base basebr --pr-review "$R"
expect "12 only base: present -> NOT-COVERED malformed review anchors" 1 "NOT-COVERED: malformed review anchors"

# 12b: non-40-hex anchors
R="$WT/../pr12b.md"; write_pr_review "$R" ready proceed "abc123" "def456"
run_covers "$WT" --base basebr --pr-review "$R"
expect "12b non-hex anchors -> NOT-COVERED malformed review anchors" 1 "NOT-COVERED: malformed review anchors"

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
if [ "$TOTAL_FAIL" -eq 0 ]; then
  exit 0
else
  exit 1
fi
