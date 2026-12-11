#!/usr/bin/env bash
# verify-scope-folder-claims.test.sh — folder claims (`dir/`, `dir/**`) in
# verify-scope.sh and verify-run-scope.sh. Run: bash tests/verify-scope-folder-claims.test.sh
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT_RUN="$REPO_ROOT/agent-agnostic/hooks/verify-run-scope.sh"
SCRIPT_VERIFY="$REPO_ROOT/agent-agnostic/hooks/verify-scope.sh"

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

OUT=""; ERR=""; CODE=0
run_script() {
  local script="$1"; shift
  local out_f err_f
  out_f=$(mktemp); err_f=$(mktemp)
  "$script" "$@" </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f"); ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

new_repo() {
  local dir
  dir=$(new_scratch)
  git -C "$dir" init -q
  git -C "$dir" config user.email "folder-claims-test@example.com"
  git -C "$dir" config user.name "folder-claims-test"
  printf 'baseline\n' >"$dir/README.md"
  git -C "$dir" add README.md
  git -C "$dir" commit -q -m baseline
  printf '%s' "$dir"
}

# repo with a/x.txt, a/b/y.txt, ab/z.txt committed on top of the baseline
make_fixture() {
  local dir
  dir=$(new_repo)
  mkdir -p "$dir/a/b" "$dir/ab"
  printf 'x\n' >"$dir/a/x.txt"
  printf 'y\n' >"$dir/a/b/y.txt"
  printf 'z\n' >"$dir/ab/z.txt"
  git -C "$dir" add a ab
  git -C "$dir" commit -q -m fixture
  printf '%s' "$dir"
}

report_with() {
  local file="$1"; shift
  {
    echo "# exit report"
    echo
    echo "## Files touched"
    local c
    for c in "$@"; do printf -- '- `%s`\n' "$c"; done
    echo
    echo "## Notes"
  } >"$file"
}

for script in "$SCRIPT_VERIFY" "$SCRIPT_RUN"; do
  if bash -n "$script"; then pass "bash -n $(basename "$script")"; else fail "bash -n $(basename "$script")" "syntax"; fi
done

# --- verify-scope.sh ---------------------------------------------------------
wt=$(make_fixture)
base=$(git -C "$wt" rev-parse HEAD~1)
rd=$(new_scratch)

report_with "$rd/slash.md" "a/" "ab/z.txt"
run_script "$SCRIPT_VERIFY" "$wt" "$base" --report "$rd/slash.md"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -q '^OK:'; then
  pass "verify-scope: 'a/' covers a/x.txt and nested a/b/y.txt"
else
  fail "verify-scope: 'a/' covers a/x.txt and nested a/b/y.txt" "code=$CODE out=[$OUT]"
fi

report_with "$rd/glob.md" "a/**" "ab/z.txt"
run_script "$SCRIPT_VERIFY" "$wt" "$base" --report "$rd/glob.md"
if [ "$CODE" -eq 0 ]; then
  pass "verify-scope: 'a/**' covers everything under a/"
else
  fail "verify-scope: 'a/**' covers everything under a/" "code=$CODE out=[$OUT]"
fi

report_with "$rd/boundary.md" "a/"
run_script "$SCRIPT_VERIFY" "$wt" "$base" --report "$rd/boundary.md"
if [ "$CODE" -ne 0 ] && printf '%s\n' "$OUT" | grep -qxF "UNREPORTED: ab/z.txt" \
   && ! printf '%s\n' "$OUT" | grep -qF "UNREPORTED: a/"; then
  pass "verify-scope: 'a/' does not cover sibling ab/z.txt"
else
  fail "verify-scope: 'a/' does not cover sibling ab/z.txt" "code=$CODE out=[$OUT]"
fi

for broad in "**" "/" "./" "/**" "a*/" "a/*/"; do
  report_with "$rd/broad.md" "$broad"
  run_script "$SCRIPT_VERIFY" "$wt" "$base" --report "$rd/broad.md"
  if [ "$CODE" -ne 0 ] && printf '%s\n' "$OUT" | grep -qF "UNREPORTED: a/x.txt"; then
    pass "verify-scope: broad or wildcard claim '$broad' covers nothing"
  else
    fail "verify-scope: broad or wildcard claim '$broad' covers nothing" "code=$CODE out=[$OUT]"
  fi
done

report_with "$rd/empty-dir.md" "a/" "ab/" "nothere/"
run_script "$SCRIPT_VERIFY" "$wt" "$base" --report "$rd/empty-dir.md"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qF "UNCHANGED: nothere/"; then
  pass "verify-scope: folder claim with no diff warns UNCHANGED and still exits 0"
else
  fail "verify-scope: folder claim with no diff warns UNCHANGED and still exits 0" "code=$CODE out=[$OUT]"
fi

report_with "$rd/exact.md" "a/x.txt" "a/b/y.txt" "ab/z.txt"
run_script "$SCRIPT_VERIFY" "$wt" "$base" --report "$rd/exact.md"
if [ "$CODE" -eq 0 ]; then
  pass "verify-scope: exact-path claims still work unchanged"
else
  fail "verify-scope: exact-path claims still work unchanged" "code=$CODE out=[$OUT]"
fi

bwt=$(new_repo)
bbase=$(git -C "$bwt" rev-parse HEAD)
mkdir -p "$bwt/bulk/deep/nested/folder/for/long/paths"
for i in $(seq 1 3000); do
  printf '%s\n' "$i" >"$bwt/bulk/deep/nested/folder/for/long/paths/file_with_a_long_name_$i.txt"
done
ln -s bulk "$bwt/aaa-link"
git -C "$bwt" add bulk aaa-link
git -C "$bwt" commit -q -m bulk
report_with "$rd/bulk.md" "bulk/" "aaa-link"
run_script "$SCRIPT_VERIFY" "$bwt" "$bbase" --report "$rd/bulk.md"
if [ "$CODE" -eq 0 ] && ! printf '%s\n' "$OUT" | grep -qF "UNCHANGED: aaa-link"; then
  pass "verify-scope: exact claim found in a diff larger than a pipe buffer"
else
  fail "verify-scope: exact claim found in a diff larger than a pipe buffer" "code=$CODE out=[$(printf '%s\n' "$OUT" | head -n 3)]"
fi

# --- verify-run-scope.sh -----------------------------------------------------
rwt=$(make_fixture)
rbase=$(git -C "$rwt" rev-parse HEAD~1)
rrd=$(new_scratch)
mkdir -p "$rrd/reports"

report_with "$rrd/reports/l1-exit.md" "a/"
run_script "$SCRIPT_RUN" "$rwt" "$rbase" "$rrd"
if [ "$CODE" -ne 0 ] && printf '%s\n' "$OUT" | grep -qxF "UNCLAIMED: ab/z.txt" \
   && ! printf '%s\n' "$OUT" | grep -qF "UNCLAIMED: a/"; then
  pass "verify-run-scope: 'a/' claims a/** but leaves sibling ab/z.txt unclaimed"
else
  fail "verify-run-scope: 'a/' claims a/** but leaves sibling ab/z.txt unclaimed" "code=$CODE out=[$OUT]"
fi

report_with "$rrd/reports/l2-exit.md" "ab/**"
run_script "$SCRIPT_RUN" "$rwt" "$rbase" "$rrd"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -q '^OK:'; then
  pass "verify-run-scope: folder claims across two reports cover the whole diff"
else
  fail "verify-run-scope: folder claims across two reports cover the whole diff" "code=$CODE out=[$OUT]"
fi

rm -f "$rrd/reports/l1-exit.md" "$rrd/reports/l2-exit.md"
report_with "$rrd/reports/l1-exit.md" "/**"
run_script "$SCRIPT_RUN" "$rwt" "$rbase" "$rrd"
if [ "$CODE" -ne 0 ] && printf '%s\n' "$OUT" | grep -qF "UNCLAIMED: a/x.txt" \
   && printf '%s\n' "$ERR" | grep -q '^NOTE: ignoring folder claim'; then
  pass "verify-run-scope: whole-tree claim '/**' is ignored with a NOTE"
else
  fail "verify-run-scope: whole-tree claim '/**' is ignored with a NOTE" "code=$CODE out=[$OUT] err=[$ERR]"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
