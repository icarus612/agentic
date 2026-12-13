#!/usr/bin/env bash
# base-race-check path handling: non-ASCII and special-character filenames across scan, covers and lane-merge.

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

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

ISO_HOME=$(new_scratch)
export HOME="$ISO_HOME"
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

CAFE=$'caf\303\251'
MOD=$'m\303\263dulo'
QUOTED='q"uote'
SPACED='my file'

D="" R="" B0="" H="" OUT="" RC=0 N=0

g() { git -C "$R" "$@"; }

write_file() {
  mkdir -p "$R/$(dirname "$1")"
  printf '%s\n' "$2" >"$R/$1"
}

init_fx() {
  D=$(new_scratch)
  R="$D/repo"
  mkdir -p "$R"
  git -C "$R" init -q -b main
  write_file docs/changelog.md "# Changelog
- old"
  write_file src/a.ts "export const alpha = 1;"
  write_file "lib/$CAFE.ts" "export const one = 1;"
  write_file "lib/$QUOTED.ts" "export const two = 1;"
  write_file "lib/$SPACED.ts" "export const three = 1;"
  write_file "$MOD/x.ts" "export const x = 1;"
  write_file "$MOD/y.ts" "export const y = 1;"
  write_file "apps/z/$CAFE.ts" "export const zed = 1;"
  g add -A
  g commit -q -m base
  B0=$(g rev-parse HEAD)
  g checkout -q -b run
}

edit() {
  N=$((N + 1))
  mkdir -p "$R/$(dirname "$1")"
  printf '%s\n' "${2:-change $N}" >>"$R/$1"
  g add -- "$1"
  g commit -q -m "edit $N"
}

cl_append() {
  N=$((N + 1))
  printf '%s\n' "- entry $N" >>"$R/docs/changelog.md"
  g add docs/changelog.md
  g commit -q -m "cl append $N"
}

cl_prepend() {
  N=$((N + 1))
  sed -i "1a - entry $N" "$R/docs/changelog.md"
  g add docs/changelog.md
  g commit -q -m "cl prepend $N"
}

on_main() {
  g checkout -q main
  "$@"
  g checkout -q run
}

write_review() {
  {
    printf '# pr-review\n\n## Round 1\n\n```\n'
    printf 'verdict: ready\nnext: proceed\nblocking: 0\nnon-blocking: 0\n'
    printf 'base: %s\nhead: %s\n```\n' "$1" "$2"
  } >"$D/review.md"
}

review_now() {
  H=$(g rev-parse HEAD)
  write_review "$B0" "$H"
}

run_scan() {
  OUT=$(bash "$SCRIPT" scan "$R" --base main --pr-review "$D/review.md" 2>"$D/err")
  RC=$?
}

status_line() { printf '%s\n' "$OUT" | grep -E -e '^(INELIGIBLE: |HIT: |CLEAN$)' | head -1; }

expect_scan() {
  local name=$1 erc=$2 want=$3 got
  got=$(status_line)
  if [ "$RC" -eq "$erc" ] && [ "$got" = "$want" ]; then pass "$name"; else fail "$name" "rc=$RC want=$erc status=[$got] want=[$want]"; fi
}

# --- scan R1: non-ASCII path edited on both sides ---
init_fx
edit "lib/$CAFE.ts"; cl_append; review_now
on_main edit "lib/$CAFE.ts"; on_main cl_prepend
run_scan
expect_scan "scan R1: non-ASCII path on both sides" 2 "HIT: R1 lib/$CAFE.ts"

# --- scan R2: incoming edit beside a non-ASCII directory the branch changed ---
init_fx
edit "$MOD/x.ts"; cl_append; review_now
on_main edit "$MOD/y.ts"; on_main cl_prepend
run_scan
expect_scan "scan R2: non-ASCII sibling directory" 2 "HIT: R2 $MOD/y.ts"

# --- scan R3: incoming non-ASCII file referenced by branch code ---
init_fx
edit src/a.ts "import { one } from './$CAFE';"; cl_append; review_now
on_main edit "lib/$CAFE.ts"; on_main cl_prepend
run_scan
expect_scan "scan R3: incoming non-ASCII file referenced by code" 2 "HIT: R3 lib/$CAFE.ts referenced-by src/a.ts"

# --- scan R3: branch code file with a non-ASCII path references an ASCII incoming file ---
init_fx
edit "apps/z/$CAFE.ts" "const alpha = 2;"; cl_append; review_now
on_main edit lib/other.ts "export const o = 1;"
on_main edit src/alpha.ts "export const alpha = 9;"; on_main cl_prepend
run_scan
expect_scan "scan R3: non-ASCII code path is read for references" 2 "HIT: R3 src/alpha.ts referenced-by apps/z/$CAFE.ts"

# --- scan R3: path containing a space ---
init_fx
edit src/a.ts "see my file helper"; cl_append; review_now
on_main edit "lib/$SPACED.ts"; on_main cl_prepend
run_scan
expect_scan "scan R3: incoming path with a space" 2 "HIT: R3 lib/$SPACED.ts referenced-by src/a.ts"

# --- scan tree check: hand edit to a non-ASCII file after the reviewed head must be INELIGIBLE ---
tree_fx() {
  init_fx
  edit src/a.ts "const a2 = 2;"; cl_append; review_now
  on_main edit lib/other.ts "export const o = 1;"
  on_main cl_prepend
  g merge -q --no-edit main
  edit "$1" "tampered"
}
tree_fx "lib/$CAFE.ts"
run_scan
expect_scan "scan tree check: hand edit of non-ASCII file is INELIGIBLE" 3 "INELIGIBLE: branch changed since reviewed head"
tree_fx "lib/$QUOTED.ts"
run_scan
expect_scan "scan tree check: hand edit of quote-char file is INELIGIBLE" 3 "INELIGIBLE: branch changed since reviewed head"
tree_fx lib/ascii.ts
run_scan
expect_scan "scan tree check control: hand edit of ASCII file is INELIGIBLE" 3 "INELIGIBLE: branch changed since reviewed head"

# --- covers: race merge that also edits a non-ASCII file is not covered ---
covers_fx() {
  init_fx
  edit src/a.ts "const a2 = 2;"; review_now
  on_main cl_prepend
  g merge -q --no-ff --no-commit main >/dev/null 2>&1
  printf 'sneaky\n' >>"$R/$1"
  g add -- "$1"
  g commit -q -m "merge with extra edit"
  local bm
  bm=$(g merge-base HEAD main)
  {
    printf '# race-review\n\n## Round 1\n\n```\n'
    printf 'result: clean\nanchor-base: %s\nanchor-head: %s\nincoming-base: %s\n' "$B0" "$H" "$bm"
    printf 'changelog-overlap: docs/changelog.md\n```\n'
  } >"$D/race.md"
  OUT=$(bash "$SCRIPT" covers "$R" --base main --pr-review "$D/review.md" --race-review "$D/race.md" 2>"$D/err")
  RC=$?
}
NC="NOT-COVERED: base moved since the passing round and no clean race round bridges it"
for f in "lib/$CAFE.ts" "lib/$QUOTED.ts" lib/ascii.ts; do
  covers_fx "$f"
  if [ "$RC" -eq 1 ] && [ "$(printf '%s\n' "$OUT" | head -1)" = "$NC" ]; then
    pass "covers: race merge editing $f -> NOT-COVERED"
  else
    fail "covers: race merge editing $f -> NOT-COVERED" "rc=$RC out=[$OUT]"
  fi
done

# --- lane-merge ---
LM_DIR="" LM_REPO="" LM_CHILD="" CODE=0
lm_fx() {
  LM_DIR=$(new_scratch)
  LM_REPO="$LM_DIR/repo"
  LM_CHILD="$LM_DIR/child"
  mkdir -p "$LM_REPO/docs" "$LM_REPO/src"
  git -C "$LM_REPO" init -q -b main
  printf '# Changelog\n- old entry\n' >"$LM_REPO/docs/changelog.md"
  printf 'shared\n' >"$LM_REPO/src/shared.txt"
  git -C "$LM_REPO" add -A
  git -C "$LM_REPO" commit -q -m c0
  git -C "$LM_REPO" checkout -q -b basebr
  printf '# Changelog\n- old entry\n- incoming entry\n' >"$LM_REPO/docs/changelog.md"
  printf 'incoming\n' >"$LM_REPO/src/$1"
  git -C "$LM_REPO" add -A
  git -C "$LM_REPO" commit -q -m base-move
  git -C "$LM_REPO" checkout -q main
  git -C "$LM_REPO" checkout -q -b parent
  printf '# Changelog\n- old entry\n- branch entry\n' >"$LM_REPO/docs/changelog.md"
  printf 'branch\n' >"$LM_REPO/src/$2"
  git -C "$LM_REPO" add -A
  git -C "$LM_REPO" commit -q -m branch-work
  git -C "$LM_REPO" checkout -q main
  git -C "$LM_REPO" worktree add -q -b child "$LM_CHILD" parent
  git -C "$LM_CHILD" merge --no-edit --no-ff basebr >/dev/null 2>&1 || true
  printf '# Changelog\n- old entry\n- branch entry\n- incoming entry\n' >"$LM_CHILD/docs/changelog.md"
}

lm_run() {
  local rep="$LM_DIR/exit.md"
  printf '# exit\n\n## Files touched\n- `docs/changelog.md`\n\n## Evidence\n- done\n' >"$rep"
  git -C "$LM_CHILD" add -A
  git -C "$LM_CHILD" commit -q --no-edit
  OUT=$(bash "$SCRIPT" lane-merge "$LM_CHILD" --parent parent --base basebr --report "$rep" 2>"$LM_DIR/err")
  CODE=$?
}

for name in "$CAFE.txt" "$QUOTED.txt" "$SPACED.txt"; do
  lm_fx in.txt "$name"
  printf 'tampered\n' >"$LM_CHILD/src/$name"
  lm_run
  if [ "$CODE" -eq 1 ] && printf '%s\n' "$OUT" | grep -qxF -e "FAIL: non-changelog path src/$name matches neither side"; then
    pass "lane-merge: tampered branch-side file $name -> FAIL"
  else
    fail "lane-merge: tampered branch-side file $name -> FAIL" "code=$CODE out=[$OUT]"
  fi

  lm_fx "$name" branch.txt
  git -C "$LM_CHILD" rm -q -f "src/$name"
  lm_run
  if [ "$CODE" -eq 1 ] && printf '%s\n' "$OUT" | grep -qxF -e "FAIL: non-changelog path src/$name matches neither side"; then
    pass "lane-merge: reverted incoming file $name -> FAIL"
  else
    fail "lane-merge: reverted incoming file $name -> FAIL" "code=$CODE out=[$OUT]"
  fi
done

lm_fx in.txt "$CAFE.txt"
lm_run
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qxF -e "OK: race merge verified (1 changelog resolutions)"; then
  pass "lane-merge control: untouched non-ASCII file -> OK"
else
  fail "lane-merge control: untouched non-ASCII file -> OK" "code=$CODE out=[$OUT]"
fi

# --- newline and glob path names ---
NLNAME=$'lib/weird\nname.ts'
NLINC=$'lib/n\nl.ts'
NLCOV=$'lib/a\nb.txt'
NLSRC=$'a\nb.txt'
GLOBA='lib/x*.ts'
GLOBB='lib/xa.ts'
NLMSG="INELIGIBLE: path name contains a newline"

# --- scan tree check: newline in a hand-edited path is INELIGIBLE ---
tree_fx "$NLNAME"
run_scan
expect_scan "scan tree check: newline path name is INELIGIBLE" 3 "$NLMSG"

# --- scan incoming: newline in an incoming path is INELIGIBLE ---
init_fx
edit src/a.ts "const a2 = 2;"; cl_append; review_now
on_main edit "$NLINC"; on_main cl_prepend
run_scan
expect_scan "scan incoming: newline path name is INELIGIBLE" 3 "$NLMSG"

# --- covers: newline in the race merge's extra edit is NOT-COVERED ---
covers_fx "$NLCOV"
if [ "$RC" -eq 1 ] && printf '%s\n' "$OUT" | head -1 | grep -q '^NOT-COVERED:'; then
  pass "covers: race merge editing newline path -> NOT-COVERED"
else
  fail "covers: race merge editing newline path -> NOT-COVERED" "rc=$RC out=[$OUT]"
fi

# --- lane-merge: newline path names fail ---
lm_fx in.txt "$NLSRC"
printf 'tampered\n' >"$LM_CHILD/src/$NLSRC"
lm_run
if [ "$CODE" -eq 1 ] && printf '%s\n' "$OUT" | grep -qxF -e "FAIL: path name contains a newline"; then
  pass "lane-merge: tampered branch-side newline path -> FAIL"
else
  fail "lane-merge: tampered branch-side newline path -> FAIL" "code=$CODE out=[$OUT]"
fi

lm_fx "$NLSRC" branch.txt
git -C "$LM_CHILD" rm -q -f "src/$NLSRC"
lm_run
if [ "$CODE" -eq 1 ] && printf '%s\n' "$OUT" | grep -qxF -e "FAIL: path name contains a newline"; then
  pass "lane-merge: reverted incoming newline path -> FAIL"
else
  fail "lane-merge: reverted incoming newline path -> FAIL" "code=$CODE out=[$OUT]"
fi

# --- scan: glob-character incoming names are listed literally, once each ---
init_fx
edit src/a.ts "const a2 = 2;"; cl_append; review_now
on_main edit "$GLOBA"; on_main edit "$GLOBB"; on_main cl_prepend
run_scan
n1=$(printf '%s\n' "$OUT" | grep -cF -e "SYMBOL-CANDIDATE: $GLOBA ")
n2=$(printf '%s\n' "$OUT" | grep -cF -e "SYMBOL-CANDIDATE: $GLOBB ")
if [ "$RC" -eq 0 ] && [ "$(status_line)" = "CLEAN" ] && [ "$n1" -eq 1 ] && [ "$n2" -eq 1 ]; then
  pass "scan: glob-character incoming names listed literally"
else
  fail "scan: glob-character incoming names listed literally" "rc=$RC status=[$(status_line)] n1=$n1 n2=$n2 out=[$OUT]"
fi

# --- lane-merge: glob-character changelog path resolved literally ---
lm_fx_glob() {
  LM_DIR=$(new_scratch)
  LM_REPO="$LM_DIR/repo"
  LM_CHILD="$LM_DIR/child"
  mkdir -p "$LM_REPO/pkg*" "$LM_REPO/pkgA"
  git -C "$LM_REPO" init -q -b main
  printf '# Changelog\n- old entry\n' >"$LM_REPO/pkg*/changelog.md"
  printf '# Changelog\n- old entry\n' >"$LM_REPO/pkgA/changelog.md"
  git -C "$LM_REPO" add -A
  git -C "$LM_REPO" commit -q -m c0
  git -C "$LM_REPO" checkout -q -b basebr
  printf '# Changelog\n- old entry\n- incoming entry\n' >"$LM_REPO/pkg*/changelog.md"
  git -C "$LM_REPO" add -A
  git -C "$LM_REPO" commit -q -m base-move
  git -C "$LM_REPO" checkout -q main
  git -C "$LM_REPO" checkout -q -b parent
  printf '# Changelog\n- old entry\n- branch entry\n' >"$LM_REPO/pkg*/changelog.md"
  printf '# Changelog\n- old entry\n- branch entry\n' >"$LM_REPO/pkgA/changelog.md"
  git -C "$LM_REPO" add -A
  git -C "$LM_REPO" commit -q -m branch-work
  git -C "$LM_REPO" checkout -q main
  git -C "$LM_REPO" worktree add -q -b child "$LM_CHILD" parent
  git -C "$LM_CHILD" merge --no-edit --no-ff basebr >/dev/null 2>&1 || true
  printf '# Changelog\n- old entry\n- branch entry\n- incoming entry\n' >"$LM_CHILD/pkg*/changelog.md"
}
lm_fx_glob
rep="$LM_DIR/exit.md"
printf '# exit\n\n## Files touched\n- `pkg*/changelog.md`\n\n## Evidence\n- done\n' >"$rep"
git -C "$LM_CHILD" add -A
git -C "$LM_CHILD" commit -q --no-edit
OUT=$(bash "$SCRIPT" lane-merge "$LM_CHILD" --parent parent --base basebr --report "$rep" 2>"$LM_DIR/err")
CODE=$?
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qxF -e "OK: race merge verified (1 changelog resolutions)"; then
  pass "lane-merge: glob-character changelog path -> OK"
else
  fail "lane-merge: glob-character changelog path -> OK" "code=$CODE out=[$OUT]"
fi

echo
echo "Total:$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
