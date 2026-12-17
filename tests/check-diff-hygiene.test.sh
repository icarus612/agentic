#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/check-diff-hygiene.sh (comment scope).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/check-diff-hygiene.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

OUT=""
ERR=""
CODE=0
REPO=""

new_repo() {
  REPO=$(mktemp -d "$TMP_ROOT/repo.XXXXXX")
  git -C "$REPO" init -q -b main
  git -C "$REPO" config user.name test
  git -C "$REPO" config user.email test@example.com
}

commit_all() {
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m "$1"
}

start_feature() {
  commit_all base
  git -C "$REPO" checkout -q -b feat
}

filler() {
  local n="$1" tag="$2" i
  for ((i = 1; i <= n; i++)); do
    printf 'const %s%d = %d;\n' "$tag" "$i" "$i"
  done
}

hunks() {
  git -C "$REPO" diff main...HEAD | grep -c '^@@'
}

run_check() {
  local out_f err_f
  out_f=$(mktemp "$TMP_ROOT/out.XXXXXX")
  err_f=$(mktemp "$TMP_ROOT/err.XXXXXX")
  "$SCRIPT" --base main --repo-dir "$REPO" --scope "${SCOPE:-comments}" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
}

expect_hunks() {
  local label="$1" want="$2" got
  got=$(hunks)
  if [ "$got" -ne "$want" ]; then
    fail "$label fixture" "expected $want hunks, got $got"
    return 1
  fi
  return 0
}

expect_clean() {
  local label="$1"
  run_check
  if [ "$CODE" -eq 0 ]; then
    pass "$label -> exit 0"
  else
    fail "$label -> exit 0" "code=$CODE out=[$OUT] err=[$ERR]"
  fi
}

expect_violation() {
  local label="$1" marker="${2:-}"
  run_check
  if [ "$CODE" -ne 1 ]; then
    fail "$label -> exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if [ -n "$marker" ] && ! printf '%s\n' "$OUT" | grep -qF -- "$marker"; then
    fail "$label -> output has $marker" "out=[$OUT]"
    return
  fi
  pass "$label -> exit 1${marker:+, output has $marker}"
}

# 1
new_repo
{
  echo 'const a = 1;'
  printf '// alpha one\n// beta two\n// gamma three\n'
  echo 'const b = 2;'
} >"$REPO/f.ts"
start_feature
{
  echo 'const a = 1;'
  printf '// first line reworded\n// second line reworded\n// third line reworded\n'
  echo 'const b = 2;'
} >"$REPO/f.ts"
commit_all reword
expect_hunks "case 1" 1 && expect_clean "case 1 pure reword"

# 2
new_repo
{
  echo 'const top = 1;'
  for i in $(seq 1 12); do printf '// old note %d\n' "$i"; done
  echo 'const mid = 2;'
  echo 'const end = 3;'
} >"$REPO/f.ts"
start_feature
{
  echo 'const top = 10;'
  for i in $(seq 1 12); do printf '// new wording %d\n' "$i"; done
  echo 'const mid = 20;'
  echo 'const end = 3;'
} >"$REPO/f.ts"
commit_all reword-dense
expect_hunks "case 2" 1 && expect_clean "case 2 reword under density"

# 3
new_repo
{ echo 'const a = 1;'; echo 'const b = 2;'; } >"$REPO/f.ts"
start_feature
{
  echo 'const a = 1;'
  printf '// new one\n// new two\n// new three\n'
  echo 'const b = 2;'
} >"$REPO/f.ts"
commit_all banner
expect_hunks "case 3" 1 && expect_violation "case 3 new banner" "COMMENT BANNER"

# 4
new_repo
{
  echo 'const a = 1;'
  printf '// old one\n// old two\n'
  echo 'const b = 2;'
} >"$REPO/f.ts"
start_feature
{
  echo 'const a = 1;'
  printf '// reworded one\n// reworded two\n// extra three\n// extra four\n// extra five\n'
  echo 'const b = 2;'
} >"$REPO/f.ts"
commit_all reword-plus-new
expect_hunks "case 4" 1 && expect_violation "case 4 reword plus net-new" "COMMENT BANNER"

# 5
new_repo
{
  filler 8 a
  filler 8 b
  filler 8 c
  filler 8 d
  filler 8 e
} >"$REPO/f.ts"
start_feature
{
  filler 8 a
  printf '// one a\n// one b\n'
  filler 8 b
  printf '// two a\n// two b\n'
  filler 8 c
  printf '// three a\n// three b\n'
  filler 8 d
  printf '// four a\n// four b\n'
  filler 8 e
} >"$REPO/f.ts"
commit_all separate
expect_hunks "case 5" 4 && expect_clean "case 5 compliant comments across hunks"

# 6
new_repo
{
  filler 8 a
  printf '// old one\n// old two\n// old three\n'
  filler 8 b
  filler 8 c
} >"$REPO/f.ts"
start_feature
{
  filler 8 a
  filler 8 b
  printf '// new one\n// new two\n// new three\n'
  filler 8 c
} >"$REPO/f.ts"
commit_all removed-then-banner
expect_hunks "case 6" 2 && expect_violation "case 6 removals in other hunk do not pair" "COMMENT BANNER"

# 7
new_repo
{
  echo 'echo start'
  printf '# old one\n# old two\n# old three\n'
  echo 'echo end'
} >"$REPO/s.sh"
start_feature
{
  echo 'echo start'
  printf '# new one\n# new two\n# new three\n'
  echo 'echo end'
} >"$REPO/s.sh"
commit_all sh-reword
expect_hunks "case 7a" 1 && expect_clean "case 7a .sh reword"

new_repo
{ echo 'echo start'; echo 'echo end'; } >"$REPO/s.sh"
start_feature
{
  echo 'echo start'
  printf '# new one\n# new two\n# new three\n'
  echo 'echo end'
} >"$REPO/s.sh"
commit_all sh-banner
expect_hunks "case 7b" 1 && expect_violation "case 7b .sh new banner" "COMMENT BANNER"

# 8
new_repo
echo 'const a = 1;' >"$REPO/f.ts"
start_feature
printf 'const a = 1;\n// x\n// y\n// z\n' >"$REPO/f.ts"
run_check
if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF -- "REFUSING"; then
  pass "case 8 uncommitted-only -> exit 2, stderr REFUSING"
else
  fail "case 8 uncommitted-only -> exit 2, stderr REFUSING" "code=$CODE out=[$OUT] err=[$ERR]"
fi

# 9
new_repo
{
  echo 'const a = 1;'
  printf '// old one\n// old two\n// old three\n'
} >"$REPO/a.ts"
start_feature
git -C "$REPO" rm -q a.ts
{
  echo 'const b = 1;'
  printf '// new one\n// new two\n// new three\n'
} >"$REPO/b.ts"
commit_all delete-and-add
expect_violation "case 9 deleted file does not pair with new file" "COMMENT BANNER"

# 10
new_repo
{
  echo 'const a = 1;'
  printf '// old one\n// old two\n// old three\n'
  echo 'const b = 2;'
} >"$REPO/f.ts"
start_feature
{
  echo 'const a = 1;'
  printf '// different x\n// different y\n// different z\n'
  echo 'const b = 2;'
} >"$REPO/f.ts"
commit_all replace-block
expect_hunks "case 10" 1 && expect_clean "case 10 replacement within one hunk"

# 11
new_repo
{
  printf '%s\n' '.a {' '--foo: 1px;' '}'
  filler 8 x
} >"$REPO/file.css"
start_feature
{
  printf '%s\n' '.a {' '}'
  filler 8 x
  printf '%s\n' '/* one */' '/* two */' '/* three */'
} >"$REPO/file.css"
commit_all css-banner
if git -C "$REPO" diff main...HEAD | grep -qxF -- '---foo: 1px;'; then
  run_check
  if [ "$CODE" -ne 1 ]; then
    fail "case 11 css banner -> exit 1" "code=$CODE out=[$OUT] err=[$ERR]"
  elif ! printf '%s\n' "$OUT" | grep -F -- "COMMENT BANNER" | grep -qF -- "file.css"; then
    fail "case 11 banner names file.css" "out=[$OUT]"
  else
    pass "case 11 removed ---foo line keeps file attribution"
  fi
else
  fail "case 11 fixture" "diff lacks ---foo line"
fi

banner_file() {
  mkdir -p "$(dirname "$1")"
  printf 'const a = 1;\n// one\n// two\n// three\n' >"$1"
}

expect_out() {
  local label="$1" marker="$2"
  if printf '%s\n' "$OUT" | grep -qF -- "$marker"; then
    pass "$label"
  else
    fail "$label" "out=[$OUT]"
  fi
}

expect_not_out() {
  local label="$1" marker="$2"
  if printf '%s\n' "$OUT" | grep -qF -- "$marker"; then
    fail "$label" "out=[$OUT]"
  else
    pass "$label"
  fi
}

# 12
new_repo
echo 'x' >"$REPO/readme.txt"
start_feature
banner_file "$REPO/game/addons/thirdparty/src/api.cs"
commit_all vendored
expect_clean "case 12 banner in real-dir addons/<name>/ is exempt"
expect_out "case 12 note lists the vendored root" "game/addons/thirdparty/ (real directory under addons/): 1 file(s)"

# 13
new_repo
echo 'x' >"$REPO/readme.txt"
start_feature
banner_file "$REPO/game/addons/thirdparty/src/api.cs"
banner_file "$REPO/game/src/api.cs"
commit_all vendored-and-own
expect_violation "case 13 same banner outside vendored dir still flagged" "COMMENT BANNER in game/src/api.cs"
expect_not_out "case 13 vendored file not flagged" "COMMENT BANNER in game/addons/"

# 14
new_repo
mkdir -p "$REPO/libs/own" "$REPO/game/addons"
echo 'const a = 1;' >"$REPO/libs/own/lib.ts"
ln -s ../../libs/own "$REPO/game/addons/own"
start_feature
banner_file "$REPO/libs/own/lib.ts"
commit_all own-lib
if [ "$(git -C "$REPO" ls-tree HEAD game/addons/own | cut -c1-6)" = "120000" ]; then
  expect_violation "case 14 own lib behind symlinked addons dir still flagged" "COMMENT BANNER in libs/own/lib.ts"
  expect_not_out "case 14 symlinked addon not listed as vendored" "Vendored third-party"
else
  fail "case 14 fixture" "game/addons/own is not a symlink at HEAD"
fi

# 15
new_repo
echo 'x' >"$REPO/readme.txt"
start_feature
banner_file "$REPO/vendor/dep/a.go"
banner_file "$REPO/ext/lib/b.ts"
printf 'ext/lib/** linguist-vendored\nvendor/dep/** -linguist-vendored\n' >"$REPO/.gitattributes"
commit_all attrs
expect_violation "case 15 -linguist-vendored overrides the dir rule" "COMMENT BANNER in vendor/dep/a.go"
expect_not_out "case 15 linguist-vendored exempts outside VENDOR_DIRS" "COMMENT BANNER in ext/lib/b.ts"
expect_out "case 15 note names the attribute" "ext/lib/ (.gitattributes linguist-vendored): 1 file(s)"

# 16
new_repo
echo 'x' >"$REPO/readme.txt"
start_feature
mkdir -p "$REPO/game/addons/thirdparty"
printf 'echo a\n# Co-Authored-By: someone <a@b.c>\n' >"$REPO/game/addons/thirdparty/x.sh"
commit_all vendored-attribution
SCOPE=all expect_violation "case 16 attribution in vendored code still flagged" "ATTRIBUTION in added code"

GH_BIN="$TMP_ROOT/ghbin"
export GH_STUB_DIR="$TMP_ROOT/ghstub"
export GH_STUB_LOG="$TMP_ROOT/gh.log"
mkdir -p "$GH_BIN" "$GH_STUB_DIR" "$TMP_ROOT/nogit"
cat >"$GH_BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_STUB_LOG"
[ "${GH_STUB_FAIL:-0}" = 1 ] && exit 1
[ "${1:-}" = pr ] || exit 1
sub="${2:-}"
shift 2
sel=""
while [ $# -gt 0 ]; do
  case "$1" in
    -R|--repo|--json|-q|--jq|--color) shift 2 ;;
    -*) shift ;;
    *) [ -z "$sel" ] && sel="$1"; shift ;;
  esac
done
key="${sel##*/}"
[ -n "$key" ] || key=current
case "$sub" in
  view) f="$GH_STUB_DIR/view-$key.json" ;;
  diff) f="$GH_STUB_DIR/diff-$key.patch" ;;
  *) exit 1 ;;
esac
[ -f "$f" ] || exit 1
cat "$f"
EOF
chmod +x "$GH_BIN/gh"
export PATH="$GH_BIN:$PATH"

NOTICE="check-diff-hygiene: remote mode - attribution only (comment checks need a local checkout)"
CS_LINE="Claude-Session: https://claude.ai/code/session_x"
CO_LINE="Co-Authored-By: Someone <s@example.com>"
SCAN_CWD="$TMP_ROOT/nogit"
STUB_FAIL=0

reset_gh() {
  rm -f "$GH_STUB_DIR"/*
  : >"$GH_STUB_LOG"
  STUB_FAIL=0
}

put_view() {
  python3 - "$GH_STUB_DIR/view-$1.json" "${2:-Clean body}" "${3:-}" <<'PY'
import json, sys
dest, body, cbody = sys.argv[1:4]
doc = {
    "number": 4,
    "title": "Clean title",
    "body": body,
    "commits": [{"oid": "abc123", "messageHeadline": "change", "messageBody": cbody}],
}
open(dest, "w").write(json.dumps(doc))
PY
}

put_diff() {
  printf '%b\n' "$2" >"$GH_STUB_DIR/diff-$1.patch"
}

run_scan() {
  local out_f err_f
  out_f=$(mktemp "$TMP_ROOT/out.XXXXXX")
  err_f=$(mktemp "$TMP_ROOT/err.XXXXXX")
  (cd "$SCAN_CWD" && GH_STUB_FAIL="$STUB_FAIL" "$SCRIPT" "$@") >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  ALL="$OUT"$'\n'"$ERR"
}

expect_all() {
  local label="$1" marker="$2"
  if printf '%s\n' "$ALL" | grep -qF -- "$marker"; then
    pass "$label"
  else
    fail "$label" "out=[$OUT] err=[$ERR]"
  fi
}

expect_not_all() {
  local label="$1" marker="$2"
  if printf '%s\n' "$ALL" | grep -qF -- "$marker"; then
    fail "$label" "out=[$OUT] err=[$ERR]"
  else
    pass "$label"
  fi
}

expect_code() {
  local label="$1" want="$2"
  if [ "$CODE" -eq "$want" ]; then
    pass "$label -> exit $want"
  else
    fail "$label -> exit $want" "code=$CODE out=[$OUT] err=[$ERR]"
  fi
}

CLEAN_DIFF='diff --git a/f.ts b/f.ts\n--- a/f.ts\n+++ b/f.ts\n@@ -1 +1,2 @@\n const a = 1;\n+const b = 2;'
BANNER_DIFF='diff --git a/f.ts b/f.ts\n--- a/f.ts\n+++ b/f.ts\n@@ -1 +1,5 @@\n const a = 1;\n+// one\n+// two\n+// three\n+const b = 2;'

# 17
new_repo
echo 'const a = 1;' >"$REPO/f.ts"
start_feature
echo 'const b = 2;' >"$REPO/g.ts"
commit_all change
reset_gh
put_view 3 "$CS_LINE"
SCAN_CWD="$REPO"
run_scan --base main --repo-dir "$REPO" --pr 3 --gh-repo acme/widgets --scope all
expect_code "case 17 body trailer with --gh-repo" 1
expect_all "case 17 output has PR marker" "ATTRIBUTION in PR title/body"
if grep -E '^pr view' "$GH_STUB_LOG" | grep -qF -- "-R acme/widgets"; then
  pass "case 17 pr view carries -R acme/widgets"
else
  fail "case 17 pr view carries -R acme/widgets" "log=[$(cat "$GH_STUB_LOG")]"
fi

# 18
new_repo
echo 'const a = 1;' >"$REPO/f.ts"
start_feature
echo 'const b = 2;' >"$REPO/g.ts"
commit_all change
reset_gh
STUB_FAIL=1
SCAN_CWD="$REPO"
run_scan --base main --repo-dir "$REPO" --pr 3 --scope all
expect_code "case 18 gh failure on local --pr" 2

# 19
reset_gh
SCAN_CWD="$TMP_ROOT/nogit"
put_view 4
put_diff 4 "$CLEAN_DIFF
+$CO_LINE"
run_scan --remote --pr 4 --gh-repo acme/widgets
expect_code "case 19 remote added-line trailer" 1
expect_all "case 19 output has added-code marker" "ATTRIBUTION in added code"
expect_all "case 19 output has remote notice" "$NOTICE"

# 20
reset_gh
put_view 4 "Clean body" "$CO_LINE"
put_diff 4 "$CLEAN_DIFF"
run_scan --remote --pr 4 --gh-repo acme/widgets
expect_code "case 20 remote commit trailer" 1
expect_all "case 20 output has commit marker" "ATTRIBUTION in commit message"

# 21
reset_gh
put_view 4
put_diff 4 "$BANNER_DIFF"
run_scan --remote --pr 4 --gh-repo acme/widgets
expect_code "case 21 remote banner not checked" 0
expect_all "case 21 output has remote notice" "$NOTICE"
expect_not_all "case 21 no banner finding" "COMMENT BANNER"

# 22
reset_gh
put_view 4
put_diff 4 "$CLEAN_DIFF"
run_scan --remote --gh-repo acme/widgets
expect_code "case 22 missing --pr" 2
if printf '%s\n' "$ERR" | grep -qF -- "--pr"; then pass "case 22 missing --pr names --pr"; else fail "case 22 missing --pr names --pr" "err=[$ERR]"; fi
expect_not_all "case 22 missing --pr is not unknown arg" "unknown arg"
run_scan --remote --pr 4
expect_code "case 22 missing --gh-repo" 2
if printf '%s\n' "$ERR" | grep -qF -- "--gh-repo"; then pass "case 22 missing --gh-repo names --gh-repo"; else fail "case 22 missing --gh-repo names --gh-repo" "err=[$ERR]"; fi
expect_not_all "case 22 missing --gh-repo is not unknown arg" "unknown arg"
run_scan --remote --pr 4 --gh-repo acme/widgets --scope comments
expect_code "case 22 remote with --scope comments" 2
if printf '%s\n' "$ERR" | grep -qi -- "scope"; then pass "case 22 scope usage names scope"; else fail "case 22 scope usage names scope" "err=[$ERR]"; fi
expect_not_all "case 22 scope usage is not unknown arg" "unknown arg"

# 23
new_repo
printf 'const a = 1;\nconst b = 2;\nconst c = 3;\n' >"$REPO/f.ts"
start_feature
printf '// about a\nconst a = 1;\n// about b\nconst b = 2;\n// about c\nconst c = 3;\n' >"$REPO/f.ts"
commit_all separated-comments
expect_hunks "case 23" 1 && expect_clean "case 23 separated one-line comments"

# 24
new_repo
mkdir -p "$REPO/old"
for n in 1 2 3 4 5 6; do
  printf 'func F%d() int {\n\treturn %d\n}\n\n' "$n" "$n"
done >"$REPO/old/f.go"
start_feature
mkdir -p "$REPO/new"
git -C "$REPO" mv old/f.go new/f.go
for n in 1 2 3 4 5 6; do
  printf '// F%d returns %d.\nfunc F%d() int {\n\treturn %d\n}\n\n' "$n" "$n" "$n" "$n"
done >"$REPO/new/f.go"
commit_all rename-with-comments
if git -C "$REPO" diff main...HEAD | grep -qF -- 'rename from'; then
  expect_hunks "case 24" 1 && expect_clean "case 24 renamed file with separated comments"
else
  fail "case 24 fixture" "diff lacks rename from"
fi

# 25
new_repo
filler 12 k >"$REPO/f.ts"
start_feature
{
  filler 2 k
  echo '// solo one'
  sed -n '3p' <(filler 12 k)
  echo '// solo two'
  sed -n '4p' <(filler 12 k)
  printf '// run one\n// run two\n// run three\n'
  sed -n '5,12p' <(filler 12 k)
} >"$REPO/f.ts"
commit_all mixed-comments
expect_hunks "case 25" 1 && {
  run_check
  if printf '%s\n' "$OUT" | grep -qF -- "5 consecutive"; then fail "case 25 no 5 consecutive" "out=[$OUT]"; else pass "case 25 no 5 consecutive"; fi
  expect_violation "case 25 run of three among separated comments" "COMMENT BANNER"
  if printf '%s\n' "$OUT" | grep -qF -- "3 consecutive"; then pass "case 25 output has 3 consecutive"; else fail "case 25 output has 3 consecutive" "out=[$OUT]"; fi
}

# 26
new_repo
printf 'x\n// o1\n// o2\n// o3\na1\na2\n' >"$REPO/f.ts"
start_feature
printf 'x\na1\n// n1\n// n2\n// n3\na2\n' >"$REPO/f.ts"
commit_all moved-reword
expect_hunks "case 26" 1 && expect_clean "case 26 removed comments pair across context"

# 27
new_repo
for i in $(seq 1 12); do printf 'const p%d = 1;\nconst q%d = 2;\nconst r%d = 3;\n' "$i" "$i" "$i"; done >"$REPO/f.ts"
start_feature
for i in $(seq 1 12); do printf '// note %d\nconst z%d = 0;\nconst p%d = 1;\nconst q%d = 2;\nconst r%d = 3;\n' "$i" "$i" "$i" "$i" "$i"; done >"$REPO/f.ts"
commit_all dense-notes
expect_hunks "case 27" 1 && {
  expect_violation "case 27 density counts only added lines" "COMMENT DENSITY"
  if printf '%s\n' "$OUT" | grep -qF -- "12/24"; then pass "case 27 output has 12/24"; else fail "case 27 output has 12/24" "out=[$OUT]"; fi
  if printf '%s\n' "$OUT" | grep -qF -- "COMMENT BANNER"; then fail "case 27 no banner" "out=[$OUT]"; else pass "case 27 no banner"; fi
}

echo
echo "passed=$TOTAL_PASS failed=$TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
