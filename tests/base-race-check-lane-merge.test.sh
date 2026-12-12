#!/usr/bin/env bash
# base-race-check lane-merge: contract test, run with bash; exits 0 when every case passes.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/base-race-check.sh"
VERIFY_SCOPE="$REPO_ROOT/agent-agnostic/hooks/verify-scope.sh"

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

OUT=""
ERR=""
CODE=0
run_script() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  "$@" </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

has_line() { printf '%s\n' "$OUT" | grep -qxF -e "$1"; }
has_text() { printf '%s\n' "$OUT" | grep -qF -e "$1"; }

# build_fixture sets FX_REPO FX_CHILD FX_DIR: parent and basebr both edit the changelog;
# child is a worktree on parent, mid-merge of basebr.
FX_REPO="" FX_CHILD="" FX_DIR=""
build_fixture() {
  FX_DIR=$(new_scratch)
  FX_REPO="$FX_DIR/repo"
  FX_CHILD="$FX_DIR/child"
  mkdir -p "$FX_REPO/docs" "$FX_REPO/src"
  git -C "$FX_REPO" init -q -b main
  git -C "$FX_REPO" config user.email "t@example.com"
  git -C "$FX_REPO" config user.name "t"
  printf '# Changelog\n- old entry\n' >"$FX_REPO/docs/changelog.md"
  printf 'shared\n' >"$FX_REPO/src/shared.txt"
  git -C "$FX_REPO" add -A
  git -C "$FX_REPO" commit -q -m c0

  git -C "$FX_REPO" checkout -q -b basebr
  printf '# Changelog\n- old entry\n- incoming entry\n' >"$FX_REPO/docs/changelog.md"
  printf 'incoming\n' >"$FX_REPO/src/incoming.txt"
  git -C "$FX_REPO" add -A
  git -C "$FX_REPO" commit -q -m base-move

  git -C "$FX_REPO" checkout -q main
  git -C "$FX_REPO" checkout -q -b parent
  printf '# Changelog\n- old entry\n- branch entry\n' >"$FX_REPO/docs/changelog.md"
  printf 'branch\n' >"$FX_REPO/src/branch.txt"
  git -C "$FX_REPO" add -A
  git -C "$FX_REPO" commit -q -m branch-work
  git -C "$FX_REPO" checkout -q main

  git -C "$FX_REPO" worktree add -q -b child "$FX_CHILD" parent
  git -C "$FX_CHILD" merge --no-edit --no-ff basebr >/dev/null 2>&1 || true
}

finish_merge() {
  git -C "$FX_CHILD" add -A
  git -C "$FX_CHILD" commit -q --no-edit
}

keep_both() {
  printf '# Changelog\n- old entry\n- branch entry\n- incoming entry\n' >"$FX_CHILD/docs/changelog.md"
}

write_report() {
  local f="$FX_DIR/exit.md"
  {
    printf '# exit report\n\n## Files touched\n'
    local p
    for p in "$@"; do printf -- '- `%s`\n' "$p"; done
    printf '\n## Evidence\n- done\n'
  } >"$f"
  printf '%s' "$f"
}

run_lane_merge() {
  run_script "$SCRIPT" lane-merge "$FX_CHILD" --parent parent --base basebr --report "$1"
}

if bash -n "$SCRIPT" 2>/dev/null; then
  pass "01: bash -n base-race-check.sh exits 0"
else
  fail "01: bash -n base-race-check.sh exits 0" "syntax error"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi

# 02: clean merge, both changelog entries kept, resolution claimed -> OK
build_fixture
keep_both
finish_merge
rep=$(write_report docs/changelog.md)
run_lane_merge "$rep"
if [ "$CODE" -eq 0 ] && has_line "OK: race merge verified (1 changelog resolutions)" \
   && ! has_text "FAIL:" && ! has_text "dropped"; then
  pass "02: clean merge with claimed changelog resolution -> OK (1 changelog resolutions), exit 0, no dropped line"
else
  fail "02: clean merge with claimed changelog resolution -> OK, exit 0" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# 03: merge also edits a non-changelog file
build_fixture
keep_both
printf 'tampered\n' >"$FX_CHILD/src/branch.txt"
finish_merge
rep=$(write_report docs/changelog.md)
run_lane_merge "$rep"
if [ "$CODE" -eq 1 ] && has_line "FAIL: non-changelog path src/branch.txt matches neither side"; then
  pass "03: merge also editing a non-changelog file -> FAIL non-changelog path, exit 1"
else
  fail "03: merge also editing a non-changelog file -> FAIL non-changelog path, exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# 04: incoming non-changelog file reverted to the parent's version (absent)
build_fixture
keep_both
git -C "$FX_CHILD" rm -q -f src/incoming.txt
finish_merge
rep=$(write_report docs/changelog.md)
run_lane_merge "$rep"
if [ "$CODE" -eq 1 ] && has_line "FAIL: non-changelog path src/incoming.txt matches neither side"; then
  pass "04: incoming non-changelog file reverted to parent's version -> FAIL non-changelog path, exit 1"
else
  fail "04: incoming non-changelog file reverted to parent's version -> FAIL, exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# 05: resolution not claimed
build_fixture
keep_both
finish_merge
rep=$(write_report src/incoming.txt)
run_lane_merge "$rep"
if [ "$CODE" -eq 1 ] && has_line "FAIL: UNREPORTED changelog resolution docs/changelog.md"; then
  pass "05: unclaimed changelog resolution -> FAIL UNREPORTED changelog resolution, exit 1"
else
  fail "05: unclaimed changelog resolution -> FAIL UNREPORTED, exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# 06: claim of a non-changelog path
build_fixture
keep_both
finish_merge
rep=$(write_report docs/changelog.md src/branch.txt)
run_lane_merge "$rep"
if [ "$CODE" -eq 1 ] && has_line "FAIL: claim outside changelog scope src/branch.txt"; then
  pass "06: claim of a non-changelog path -> FAIL claim outside changelog scope, exit 1"
else
  fail "06: claim of a non-changelog path -> FAIL claim outside changelog scope, exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# 07: dirty child
build_fixture
keep_both
finish_merge
printf 'stray\n' >"$FX_CHILD/stray.txt"
rep=$(write_report docs/changelog.md)
run_lane_merge "$rep"
if [ "$CODE" -eq 1 ] && has_line "UNCOMMITTED: stray.txt" && ! has_text "OK:"; then
  pass "07: dirty child -> UNCOMMITTED line, exit 1, no OK"
else
  fail "07: dirty child -> UNCOMMITTED line, exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# 08: base changelog taken verbatim, dropping the branch entry
build_fixture
git -C "$FX_REPO" show basebr:docs/changelog.md >"$FX_CHILD/docs/changelog.md"
finish_merge
rep=$(write_report docs/changelog.md)
run_lane_merge "$rep"
if [ "$CODE" -eq 1 ] && has_line "FAIL: branch changelog entry dropped docs/changelog.md: - branch entry"; then
  pass "08: base changelog taken verbatim -> FAIL branch changelog entry dropped <path>: <line>, exit 1"
else
  fail "08: base changelog taken verbatim -> FAIL branch changelog entry dropped, exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# 09: positive control, verify-scope.sh flags the same passing fixture
build_fixture
keep_both
finish_merge
rep=$(write_report docs/changelog.md)
run_lane_merge "$rep"
lm_code=$CODE
run_script "$VERIFY_SCOPE" "$FX_CHILD" parent --report "$rep"
if [ "$lm_code" -eq 0 ] && [ "$CODE" -eq 1 ] && has_text "UNREPORTED:"; then
  pass "09: positive control -> lane-merge exit 0 while verify-scope.sh prints UNREPORTED: on the same fixture"
else
  fail "09: positive control" "lane-merge=$lm_code verify-scope code=$CODE out=[$OUT] err=[$ERR]"
fi

# 10-13: usage and resolution errors exit 1 with a message on stderr
build_fixture
keep_both
finish_merge
rep=$(write_report docs/changelog.md)

run_script "$SCRIPT" lane-merge "$FX_CHILD" --parent parent --base basebr
if [ "$CODE" -eq 1 ] && printf '%s\n' "$ERR" | grep -qF -e "lane-merge: --report required"; then
  pass "10: missing --report -> exit 1 naming --report"
else
  fail "10: missing --report -> exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

run_script "$SCRIPT" lane-merge "$FX_CHILD" --parent parent --base basebr --report "$FX_DIR/absent.md"
if [ "$CODE" -eq 1 ] && printf '%s\n' "$ERR" | grep -qF -e "report file not found"; then
  pass "11: nonexistent report file -> exit 1 report file not found"
else
  fail "11: nonexistent report file -> exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

run_script "$SCRIPT" lane-merge "$FX_CHILD" --parent parent --base no-such-ref --report "$rep"
if [ "$CODE" -eq 1 ] && printf '%s\n' "$ERR" | grep -qF -e "cannot resolve base ref: no-such-ref" && ! has_text "OK:"; then
  pass "12: unresolvable --base -> exit 1 cannot resolve base ref"
else
  fail "12: unresolvable --base -> exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

run_script "$SCRIPT" lane-merge "$FX_CHILD" --parent no-such-parent --base basebr --report "$rep"
if [ "$CODE" -eq 1 ] && printf '%s\n' "$ERR" | grep -qF -e "cannot resolve parent: no-such-parent" && ! has_text "OK:"; then
  pass "13: unresolvable --parent -> exit 1 cannot resolve parent"
else
  fail "13: unresolvable --parent -> exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
