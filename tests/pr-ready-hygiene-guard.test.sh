#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/pr-ready-hygiene-guard.sh (stub gh, no network).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GUARD="$REPO_ROOT/agent-agnostic/hooks/pr-ready-hygiene-guard.sh"
SCANNER="$REPO_ROOT/agent-agnostic/hooks/check-diff-hygiene.sh"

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

BIN="$TMP_ROOT/bin"
STUB="$TMP_ROOT/stub"
HOME_DIR="$TMP_ROOT/home"
GH_STUB_LOG="$TMP_ROOT/gh.log"
mkdir -p "$BIN" "$STUB" "$HOME_DIR/.claude/hooks"
ln -s "$SCANNER" "$HOME_DIR/.claude/hooks/check-diff-hygiene.sh"

cat >"$BIN/gh" <<'EOF'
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
chmod +x "$BIN/gh"

CS="Claude-Session: https://claude.ai/code/session_x"
CO="Co-Authored-By: Someone <s@example.com>"
OTHER_URL="https://github.com/other/thing/pull/6"
WIDGETS_URL="https://github.com/acme/widgets/pull"
FAKE_OID=$(printf 'a%.0s' $(seq 1 40))

OUT=""
ERR=""
CODE=0
LOG=""
REPO=""
WT=""
CNT=0
STUB_FAIL=0

view_json() {
  python3 - "$@" <<'PY'
import json, sys
dest, number, url, head, oid, base, body, cbody = sys.argv[1:9]
doc = {
    "number": int(number),
    "url": url,
    "headRefName": head,
    "headRefOid": oid,
    "baseRefName": base,
    "title": "Clean title",
    "body": body,
    "commits": [{"oid": oid, "messageHeadline": "change", "messageBody": cbody}],
}
open(dest, "w").write(json.dumps(doc))
PY
}

put_view() {
  view_json "$STUB/view-$1.json" "$2" "$3" "$4" "$5" "$6" "${7:-Clean body}" "${8:-}"
}

put_diff() {
  {
    printf 'diff --git a/f.txt b/f.txt\n--- a/f.txt\n+++ b/f.txt\n@@ -1 +1,2 @@\n hello\n'
    printf '+%s\n' "${2:-added line}"
  } >"$STUB/diff-$1.patch"
}

reset_case() {
  rm -f "$STUB"/*
  : >"$GH_STUB_LOG"
  STUB_FAIL=0
}

commit_in() {
  local dir="$1" msg="$2" trailer="${3:-}"
  CNT=$((CNT + 1))
  echo "$CNT" >"$dir/c$CNT.txt"
  git -C "$dir" add "c$CNT.txt"
  if [ -n "$trailer" ]; then
    git -C "$dir" commit -q -m "$msg" -m "$trailer"
  else
    git -C "$dir" commit -q -m "$msg"
  fi
}

mk_repo() {
  REPO=$(mktemp -d "$TMP_ROOT/repo.XXXXXX")
  git -C "$REPO" init -q -b main
  git -C "$REPO" config user.name test
  git -C "$REPO" config user.email test@example.com
  git -C "$REPO" config core.hooksPath /dev/null
  git -C "$REPO" remote add origin https://github.com/acme/widgets.git
  commit_in "$REPO" base
  local fork
  fork=$(git -C "$REPO" rev-parse HEAD)
  git -C "$REPO" branch dev "$fork"
  git -C "$REPO" update-ref refs/remotes/origin/dev "$fork"
  git -C "$REPO" update-ref refs/remotes/origin/main "$fork"
  commit_in "$REPO" "main work" "${1:-}"
}

mk_wt() {
  WT="$REPO.wt-$1"
  git -C "$REPO" worktree add -q -b "$1" "$WT" dev
}

wt_oid() {
  git -C "$WT" rev-parse HEAD
}

run_guard() {
  local cmd="$1" cwd="$2" payload out_f err_f
  payload=$(python3 -c 'import json,sys; print(json.dumps({"tool_input": {"command": sys.argv[1]}, "cwd": sys.argv[2]}))' "$cmd" "$cwd")
  out_f=$(mktemp "$TMP_ROOT/out.XXXXXX")
  err_f=$(mktemp "$TMP_ROOT/err.XXXXXX")
  : >"$GH_STUB_LOG"
  (
    cd "$cwd" && printf '%s' "$payload" |
      env -u CLAUDE_BASE_BRANCH HOME="$HOME_DIR" PATH="$BIN:$PATH" \
        GH_STUB_LOG="$GH_STUB_LOG" GH_STUB_DIR="$STUB" GH_STUB_FAIL="$STUB_FAIL" \
        bash "$GUARD"
  ) >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  LOG=$(cat "$GH_STUB_LOG")
}

expect_code() {
  local label="$1" want="$2"
  if [ "$CODE" -eq "$want" ]; then
    pass "$label -> exit $want"
  else
    fail "$label -> exit $want" "code=$CODE out=[$OUT] err=[$ERR] log=[$LOG]"
  fi
}

expect_err() {
  local label="$1" marker="$2"
  if printf '%s\n' "$ERR" | grep -qF -- "$marker"; then
    pass "$label -> stderr has $marker"
  else
    fail "$label -> stderr has $marker" "err=[$ERR]"
  fi
}

expect_log_empty() {
  if [ -z "$LOG" ]; then
    pass "$1 -> no gh calls"
  else
    fail "$1 -> no gh calls" "log=[$LOG]"
  fi
}

expect_diff_call() {
  local label="$1" num="$2" line
  line=$(printf '%s\n' "$LOG" | grep -E "^pr diff.* $num( |\$)" | head -1)
  if [ -z "$line" ]; then
    fail "$label -> remote path (pr diff $num)" "log=[$LOG]"
    return
  fi
  pass "$label -> remote path (pr diff $num)"
  if [ -n "${3:-}" ]; then
    if printf '%s\n' "$line" | grep -qF -- "-R $3"; then
      pass "$label -> pr diff carries -R $3"
    else
      fail "$label -> pr diff carries -R $3" "line=[$line]"
    fi
  fi
}

expect_no_diff_call() {
  if printf '%s\n' "$LOG" | grep -qE '^pr diff'; then
    fail "$1 -> local path (no pr diff)" "log=[$LOG]"
  else
    pass "$1 -> local path (no pr diff)"
  fi
}

expect_log_all() {
  local label="$1" pat="$2"
  if [ -z "$LOG" ] || printf '%s\n' "$LOG" | grep -vqF -- "$pat"; then
    fail "$label -> every gh call carries $pat" "log=[$LOG]"
  else
    pass "$label -> every gh call carries $pat"
  fi
}

# 1
mk_repo "$CS"
reset_case
for cmd in 'ls' 'gh pr view 5' 'gh pr ready --help' 'gh pr ready 5 --undo' 'echo "gh pr ready"'; do
  run_guard "$cmd" "$REPO"
  expect_code "case 1 [$cmd]" 0
  expect_log_empty "case 1 [$cmd]"
done

# 2
mk_repo "$CS"
reset_case
mk_wt feat
commit_in "$WT" "feat work"
put_view 7 7 "$WIDGETS_URL/7" feat "$(wt_oid)" dev
run_guard "gh pr ready 7" "$REPO"
expect_code "case 2 main-only trailer ignored" 0

# 3
mk_repo
reset_case
mk_wt feat
commit_in "$WT" "feat work" "$CO"
put_view 7 7 "$WIDGETS_URL/7" feat "$(wt_oid)" dev
run_guard "gh pr ready 7" "$REPO"
expect_code "case 3 branch trailer" 2
expect_err "case 3" "ATTRIBUTION in commit message"
expect_no_diff_call "case 3"

# 4
mk_repo
reset_case
mk_wt feat
commit_in "$WT" "feat work"
put_view 4 4 "$WIDGETS_URL/4" feat "$(wt_oid)" dev "$CS"
run_guard "gh pr ready 4" "$REPO"
expect_code "case 4 body trailer" 2
expect_err "case 4" "ATTRIBUTION in PR title/body"

# 5
mk_repo
other_repo() {
  local label="$1" cmd="$2" dirty="$3" all_r="$4"
  reset_case
  put_view 6 6 "$OTHER_URL" feat-other "$FAKE_OID" main
  if [ "$dirty" = 1 ]; then put_diff 6 "$CO"; else put_diff 6; fi
  run_guard "$cmd" "$REPO"
  if [ "$dirty" = 1 ]; then
    expect_code "$label dirty" 2
    expect_err "$label dirty" "$OTHER_URL"
  else
    expect_code "$label clean" 0
  fi
  expect_diff_call "$label" 6 other/thing
  if [ "$all_r" = 1 ]; then expect_log_all "$label" "-R other/thing"; fi
}
for spelling in "-R other/thing" "--repo other/thing" "--repo=other/thing" "-Rother/thing" "-R=other/thing"; do
  for dirty in 1 0; do
    other_repo "case 5 [$spelling]" "gh pr ready 6 $spelling" "$dirty" 1
  done
done
for dirty in 1 0; do
  other_repo "case 5 [url selector]" "gh pr ready $OTHER_URL" "$dirty" 0
done

# 6
mk_repo
reset_case
put_view 8 8 "$WIDGETS_URL/8" ghost-branch "$FAKE_OID" dev
put_diff 8
run_guard "gh pr ready 8" "$REPO"
expect_code "case 6 branch not checked out" 0
expect_diff_call "case 6" 8

# 7
mk_repo
reset_case
mk_wt feat
commit_in "$WT" "stale work" "$CS"
put_view 9 9 "$WIDGETS_URL/9" feat "$FAKE_OID" dev
put_diff 9
run_guard "gh pr ready 9" "$WT"
expect_code "case 7 stale HEAD ignored" 0
expect_diff_call "case 7" 9

# 8
mk_repo
mk_wt feat
commit_in "$WT" "feat work"
two_prs() {
  local body7="$1" body6="$2" want_url="$3" label="$4"
  reset_case
  put_view 7 7 "$WIDGETS_URL/7" feat "$(wt_oid)" dev "$body7"
  put_view 6 6 "$OTHER_URL" feat-other "$FAKE_OID" main "$body6"
  put_diff 6
  run_guard "gh pr ready 7 && gh pr ready 6 -R other/thing" "$REPO"
  expect_code "$label" 2
  expect_err "$label" "$want_url"
}
two_prs "Clean body" "$CS" "$OTHER_URL" "case 8 second PR dirty"
two_prs "$CS" "Clean body" "$WIDGETS_URL/7" "case 8 first PR dirty"

# 9
mk_repo
reset_case
STUB_FAIL=1
run_guard "gh pr ready 7" "$REPO"
expect_code "case 9 gh failure" 2
expect_err "case 9 gh failure" "unresolvable"

reset_case
put_view 6 6 "$OTHER_URL" feat-other "$FAKE_OID" main
run_guard "gh pr ready 6 -R other/thing" "$REPO"
expect_code "case 9 scan error" 2
expect_err "case 9 scan error" "could not scan"
expect_err "case 9 scan error" "$OTHER_URL"

# 10
mk_repo
reset_case
run_guard 'gh pr ready $(gh pr list -q x)' "$REPO"
expect_code "case 10 unresolvable selector" 2
expect_err "case 10" "unresolvable"

# 11
mk_repo
reset_case
run_guard "gh pr ready 6 -R" "$REPO"
expect_code "case 11 -R without value" 2
expect_err "case 11" "unresolvable"
expect_log_empty "case 11"

reset_case
run_guard "gh pr ready 6 --repo=" "$REPO"
expect_code "case 11 empty --repo=" 2
expect_log_empty "case 11 empty --repo="

# 12
mk_repo
reset_case
mkdir -p "$TMP_ROOT/badpy"
cat >"$TMP_ROOT/badpy/python3" <<EOF2
#!/usr/bin/env bash
[ -t 0 ] && exec "$(command -v python3)" "\$@"
in=\$(cat)
case "\$in" in ''|'{'*) ;; *) exit 1 ;; esac
printf '%s' "\$in" | exec "$(command -v python3)" "\$@"
EOF2
chmod +x "$TMP_ROOT/badpy/python3"
OLD_PATH="$PATH"
PATH="$TMP_ROOT/badpy:$PATH"
run_guard "gh pr ready 7" "$REPO"
PATH="$OLD_PATH"
expect_code "case 12 parser crash" 2
expect_err "case 12" "unresolvable"
expect_log_empty "case 12"

# 13
mk_repo
reset_case
put_view 6 6 "$OTHER_URL" feat-other "$FAKE_OID" main
put_diff 6 "$CO"
run_guard "gh pr ready 6 -R ghe.example.com/other/thing" "$REPO"
expect_code "case 13 GHES host dirty" 2
expect_diff_call "case 13" 6 ghe.example.com/other/thing

deny_case() {
  local label="$1" cmd="$2"
  mk_repo
  reset_case
  put_view 5 5 "$WIDGETS_URL/5" feat-x "$FAKE_OID" main
  put_diff 5
  run_guard "$cmd" "$REPO"
  expect_code "$label" 2
  expect_err "$label" "unresolvable invocation"
  expect_err "$label" "write the flip plainly"
  expect_log_empty "$label"
}

# 14
redir_case() {
  local label="$1" cmd="$2" key="$3" viewpat="$4" badpat="$5"
  mk_repo
  reset_case
  mk_wt feat
  commit_in "$WT" "feat work"
  put_view "$key" 7 "$WIDGETS_URL/7" feat "$(wt_oid)" dev
  put_view 7 7 "$WIDGETS_URL/7" feat "$(wt_oid)" dev
  run_guard "$cmd" "$REPO"
  expect_code "$label" 0
  if printf '%s\n' "$LOG" | grep -qE -- "$viewpat"; then
    pass "$label -> pr view call matches $viewpat"
  else
    fail "$label -> pr view call matches $viewpat" "log=[$LOG]"
  fi
  if printf '%s\n' "$LOG" | grep -qE -- "$badpat"; then
    fail "$label -> no gh call matches $badpat" "log=[$LOG]"
  else
    pass "$label -> no gh call matches $badpat"
  fi
}

CUR='^pr view --json'
SEL7='^pr view 7 --json'
redir_case "case 14 no selector 2>&1" "gh pr ready 2>&1" current "$CUR" '^pr view 2'
redir_case "case 14 no selector > file" "gh pr ready > out.txt" current "$CUR" 'out\.txt'
redir_case "case 14 no selector >> file" "gh pr ready >> out.txt" current "$CUR" 'out\.txt'
redir_case "case 14 no selector 2>/dev/null" "gh pr ready 2>/dev/null" current "$CUR" '^pr view 2|/dev/null'
redir_case "case 14 no selector &> file" "gh pr ready &> out.txt" current "$CUR" 'out\.txt'
redir_case "case 14 no selector >&2" "gh pr ready >&2" current "$CUR" '^pr view 2'
redir_case "case 14 no selector < file" "gh pr ready < in.txt" current "$CUR" 'in\.txt'
redir_case "case 14 no selector >file attached" "gh pr ready >out.txt" current "$CUR" 'out\.txt'
redir_case "case 14 selector > file" "gh pr ready 7 > out.txt" 7 "$SEL7" 'out\.txt'
redir_case "case 14 selector 2>/dev/null" "gh pr ready 7 2>/dev/null" 7 "$SEL7" '/dev/null'
redir_case "case 14 selector 2>&1" "gh pr ready 7 2>&1" 7 "$SEL7" '^pr view 2'
redir_case "case 14 selector &> file" "gh pr ready 7 &> out.txt" 7 "$SEL7" 'out\.txt'
redir_case "case 14 redirect before selector" "gh pr ready > out.txt 7" 7 "$SEL7" 'out\.txt'
deny_case "case 14 redirect then chained" "gh pr ready 7 2>&1 && echo done"
redir_case "case 14 leading redirect" "2>/dev/null gh pr ready 7" 7 "$SEL7" '/dev/null'

resolved_case() {
  local label="$1" cmd="$2"
  mk_repo
  reset_case
  put_view 6 6 "$OTHER_URL" feat-other "$FAKE_OID" main
  put_diff 6 "$CO"
  run_guard "$cmd" "$REPO"
  expect_code "$label dirty" 2
  expect_err "$label dirty" "$OTHER_URL"
  expect_diff_call "$label dirty" 6 other/thing
  put_diff 6
  run_guard "$cmd" "$REPO"
  expect_code "$label clean" 0
  expect_diff_call "$label clean" 6 other/thing
}

blocked_case() {
  local label="$1" cmd="$2" marker="$3"
  mk_repo
  reset_case
  put_view 6 6 "$OTHER_URL" feat-other "$FAKE_OID" main
  put_diff 6
  run_guard "$cmd" "$REPO"
  expect_code "$label" 2
  expect_err "$label" "$marker"
  expect_log_empty "$label"
}

passes_case() {
  local label="$1" cmd="$2"
  mk_repo
  reset_case
  run_guard "$cmd" "$REPO"
  expect_code "$label" 0
  expect_log_empty "$label"
}

# 15
TAIL='6 -R other/thing'
deny_case "case 15 env assignment" "VAR=1 gh pr ready $TAIL"
deny_case "case 15 two assignments" "A=1 B=2 gh pr ready $TAIL"
deny_case "case 15 env command" "env X=1 gh pr ready $TAIL"
deny_case "case 15 time" "time gh pr ready $TAIL"
deny_case "case 15 nohup" "nohup gh pr ready $TAIL"
deny_case "case 15 command" "command gh pr ready $TAIL"
deny_case "case 15 exec" "exec gh pr ready $TAIL"
deny_case "case 15 sudo" "sudo gh pr ready $TAIL"
deny_case "case 15 stacked prefixes" "A=1 env X=1 time sudo gh pr ready $TAIL"
deny_case "case 15 prefix after separator" "ls && VAR=1 gh pr ready $TAIL"

# 16
deny_case "case 16 bash -c single" "bash -c 'gh pr ready $TAIL'"
deny_case "case 16 sh -c double" "sh -c \"gh pr ready $TAIL\""
deny_case "case 16 zsh -c" "zsh -c 'gh pr ready $TAIL'"
deny_case "case 16 bash -c with chain" "bash -c 'ls && gh pr ready $TAIL'"
deny_case "case 16 env bash -c" "VAR=1 bash -c 'gh pr ready $TAIL'"
deny_case "case 16 nested bash -c" "bash -c \"sh -c 'gh pr ready $TAIL'\""
deny_case "case 16 eval quoted" "eval 'gh pr ready $TAIL'"
deny_case "case 16 eval bare" "eval gh pr ready $TAIL"
passes_case "case 16 bash -c without flip" "bash -c 'echo hi'"
deny_case "case 16 bash -c help" "bash -c 'gh pr ready --help'"
deny_case "case 16 bash -c quoted mention" "bash -c 'echo \"gh pr ready\"'"

# 17
SUBST="unresolvable invocation"
blocked_case "case 17 dollar paren" 'echo $(gh pr ready 6 -R other/thing)' "$SUBST"
blocked_case "case 17 double-quoted dollar paren" 'echo "$(gh pr ready 6 -R other/thing)"' "$SUBST"
blocked_case "case 17 backticks" 'echo `gh pr ready 6 -R other/thing`' "$SUBST"
blocked_case "case 17 assignment" 'x=$(gh pr ready 6 -R other/thing)' "$SUBST"
blocked_case "case 17 inside bash -c" "bash -c 'echo \$(gh pr ready 6)'" "$SUBST"

# 18
passes_case "case 18 echo double" 'echo "gh pr ready"'
passes_case "case 18 echo single" "echo 'gh pr ready 6'"
passes_case "case 18 printf" "printf '%s\n' \"gh pr ready\""
passes_case "case 18 grep" 'grep "gh pr ready" notes.txt'
passes_case "case 18 commit message" 'git commit -m "fix gh pr ready guard"'
passes_case "case 18 single-quoted substitution" "echo '\$(gh pr ready 6)'"

# 19
blocked_case "case 19 xargs" "xargs gh pr ready 6" "unresolvable invocation"
passes_case "case 19 unquoted echo" "echo gh pr ready 6"
blocked_case "case 19 unknown wrapper" "foo gh pr ready 6 -R other/thing" "unresolvable invocation"
passes_case "case 19 quoted plus unquoted" 'echo "gh pr ready" gh pr ready 6'
blocked_case "case 19 sudo with option" "sudo -u root gh pr ready 6 -R other/thing" "unresolvable invocation"

# 20
deny_case "case 20 sudo -u bash -c" 'sudo -u root bash -c "gh pr ready 5"'
deny_case "case 20 timeout bash -c" 'timeout 5 bash -c "gh pr ready 5"'
deny_case "case 20 nice sh -c" 'nice -n 5 sh -c "gh pr ready 5"'
deny_case "case 20 env -i bash -c" 'env -i bash -c "gh pr ready 5"'
deny_case "case 20 bash -o pipefail -c" 'bash -o pipefail -c "gh pr ready 5"'
deny_case "case 20 xargs sh -c" 'echo 5 | xargs -I{} sh -c "gh pr ready {}"'
deny_case "case 20 find -exec sh -c" 'find . -exec sh -c "gh pr ready 5" \;'
deny_case "case 20 pipe to bash" 'echo "gh pr ready 5" | bash'
deny_case "case 20 source process subst" 'source <(echo "gh pr ready 5")'
deny_case "case 20 dot process subst" '. <(echo "gh pr ready 5")'
deny_case "case 20 bash process subst" 'bash <(echo "gh pr ready 5")'
deny_case "case 20 timeout gh" 'timeout 5 gh pr ready 5'
deny_case "case 20 bash -lc" 'bash -lc "gh pr ready 5"'
deny_case "case 20 bash --login -c" 'bash --login -c "gh pr ready 5"'
deny_case "case 20 bash -x -c" 'bash -x -c "gh pr ready 5"'
deny_case "case 20 echo to file then bash" 'echo "gh pr ready 5" > x.sh; bash x.sh'
deny_case "case 20 printf to sh" "printf '%s' \"gh pr ready 5\" | sh"
deny_case "case 20 pipe to /bin/bash" 'echo "gh pr ready 5" | /bin/bash'
deny_case "case 20 pipe to dash" 'echo "gh pr ready 5" | dash'
deny_case "case 20 git log to xargs" 'git log --grep "gh pr ready" | xargs echo'

# 21
expect_pr_view() {
  if printf '%s\n' "$LOG" | grep -qE '^pr view'; then
    pass "$1 -> pr view call"
  else
    fail "$1 -> pr view call" "log=[$LOG]"
  fi
}

joined_case() {
  local label="$1" cmd="$2"
  mk_repo
  reset_case
  put_view 5 5 "$WIDGETS_URL/5" feat-x "$FAKE_OID" main "$CS"
  put_diff 5
  run_guard "$cmd" "$REPO"
  expect_code "$label dirty" 2
  expect_err "$label dirty" "ATTRIBUTION in PR title/body"
  expect_pr_view "$label dirty"
  reset_case
  put_view 5 5 "$WIDGETS_URL/5" feat-x "$FAKE_OID" main
  put_diff 5
  run_guard "$cmd" "$REPO"
  expect_code "$label clean" 0
  expect_pr_view "$label clean"
}

joined_case "case 21 split before ready" $'gh pr \\\nready 5'
joined_case "case 21 split before pr" $'gh \\\npr ready 5'

# 22
passes_case "case 22 echo" 'echo "gh pr ready"'
passes_case "case 22 printf" "printf '%s\n' \"gh pr ready 5\""
passes_case "case 22 grep file" 'grep -n "gh pr ready" notes.txt'
passes_case "case 22 rg" 'rg "gh pr ready"'
passes_case "case 22 commit message" 'git commit -m "fix gh pr ready guard"'
passes_case "case 22 commit control" 'git commit -F msg.txt'
passes_case "case 22 git log grep" 'git log --grep "gh pr ready"'
passes_case "case 22 pr create body" 'gh pr create --title "x" --body "gh pr ready guard"'
passes_case "case 22 pr edit body" 'gh pr edit 5 --body "gh pr ready guard"'
passes_case "case 22 pr edit body=" 'gh pr edit 5 --body="gh pr ready guard"'
passes_case "case 22 ready help" 'gh pr ready --help'
passes_case "case 22 ready undo" 'gh pr ready 5 --undo'
deny_case "case 22 echo piped to grep" 'echo "gh pr ready" | grep ready'

# 23
deny_case "case 23 here-string double" 'bash <<< "gh pr ready 5"'
deny_case "case 23 here-string single" "bash <<< 'gh pr ready 5'"
deny_case "case 23 here-doc" $'cat <<EOF\ngh pr ready 5\nEOF'
deny_case "case 23 apostrophe then subst" $'echo "it\'s $(gh pr ready 5)"'
deny_case "case 23 apostrophe arg then subst" $'echo "don\'t" "$(gh pr ready 5)"'
deny_case "case 23 quoted gh double" '"gh" pr ready 5'
deny_case "case 23 quoted gh single" "'gh' pr ready 5"
deny_case "case 23 empty quotes in ready" 'gh pr re""ady 5'
deny_case "case 23 empty quotes in gh" 'g""h pr ready 5'
deny_case "case 23 variable command" 'X=gh; $X pr ready 5'
deny_case "case 23 unset variable command" '$GH pr ready 5'
for sink in '| (bash)' '| { bash; }' '| $SHELL' '| "$BASH"' \
  '| if true; then bash; fi' '| while read l; do bash; done' \
  '| coproc bash' '| busybox sh' '| busybox ash' '| rbash' '| bash-5' \
  '| !bash' '| ssh localhost'; do
  deny_case "case 23 mention $sink" "echo \"gh pr ready 5\" $sink"
done
deny_case "case 23 mention then subshell" 'echo "gh pr ready 5" && (bash)'
deny_case "case 23 flip chained to echo" 'gh pr ready 7 && echo done'
deny_case "case 23 view piped to sh" 'gh pr ready 7 && gh pr view 7 | sh'
deny_case "case 23 flip backgrounded" 'gh pr ready 7 & gh pr view 7'
deny_case "case 23 flip then merge" 'gh pr ready 7 && gh pr merge 7'

# 24
deny_case "case 24 two variables" 'X=gh; Y=pr; $X $Y ready 5'
deny_case "case 24 variable ready" 'R=ready; gh pr $R 5'
deny_case "case 24 variable pr" 'P=pr; gh $P ready 5'
deny_case "case 24 subst gh" '$(echo gh) pr ready 5'
deny_case "case 24 backtick gh" '`echo gh` pr ready 5'
deny_case "case 24 subst pr" 'gh $(echo pr) ready 5'
deny_case "case 24 subst ready" 'gh pr $(echo ready) 5'

# 25
deny_case "case 25 escaped quote then pipe" $'echo "gh pr ready 5 #" \\\' | bash -s \\\''
deny_case "case 25 hash quote comments" $'echo "gh pr ready 5" > f #\'\nbash f\n#\''
deny_case "case 25 unquoted backslash" 'echo gh pr ready 5 \| cat'
deny_case "case 25 unquoted hash" 'echo gh pr ready 5 # note'
deny_case "case 25 newline inside quotes" $'echo "gh pr ready\n5"'

# 26
JQ_VIEW="gh pr view 5 --repo acme/widgets --json isDraft,mergeable,headRefOid,baseRefName --jq '\"draft=\\(.isDraft) mergeable=\\(.mergeable) base=\\(.baseRefName) head=\\(.headRefOid[0:8])\"'"
joined_case "case 26 flip with repo" "gh pr ready 5 --repo acme/widgets"
joined_case "case 26 plain flip" "gh pr ready 5"
joined_case "case 26 flip then view with jq" "gh pr ready 5 --repo acme/widgets && $JQ_VIEW"
joined_case "case 26 cd then flip" "cd . && gh pr ready 5"
joined_case "case 26 view then flip" "gh pr view 5 --json isDraft; gh pr ready 5"
joined_case "case 26 flip or view" "gh pr ready 5 || gh pr view 5 --json state"
passes_case "case 26 progress-log tilde" '~/.claude/hooks/progress-log.sh --set /tmp/run/.artifacts State "Stage 10: finalize done except draft->ready (gh pr ready blocked; see #46)"'
passes_case "case 26 progress-log absolute" '/opt/u/.claude/hooks/progress-log.sh --append /tmp/run/.artifacts Gates "FINALIZED: PR #45 flipped via gh pr ready (review-pr ready; plan archived)."'
passes_case "case 26 progress-log apostrophe" $'progress-log.sh --append /tmp/run/.artifacts Gates "User: \'Un draft it\'. PR #127 marked ready via gh pr ready (base now dev; #126 merged)."'

# 27
passes_case "case 27 view then note" "gh pr view 5 --repo acme/widgets --json isDraft --jq '\"draft=\\(.isDraft)\"'; ~/.claude/hooks/progress-log.sh --append /tmp/run/.artifacts Gates \"PR #5 marked ready via gh pr ready (base now dev).\""
passes_case "case 27 mention then view" 'echo "gh pr ready next" && gh pr view 7 --json state'
passes_case "case 27 view or mention" 'gh pr view 7 --json state || echo "gh pr ready skipped"'
deny_case "case 27 mention piped to sh" 'gh pr view 7 --json state; echo "gh pr ready" | sh'
deny_case "case 27 third segment" 'gh pr view 7 --json state && echo "gh pr ready" && ls'
deny_case "case 27 two mentions" 'echo "gh pr ready" && echo "gh pr ready"'
deny_case "case 27 view with web" 'gh pr view 7 --web; echo "gh pr ready"'

# 28
passes_case "case 28 echo ready word" 'echo already done'
passes_case "case 28 grep ready" 'grep -n ready file'
passes_case "case 28 git log grep" 'git log | grep high'
passes_case "case 28 heredoc commit message" $'git commit -F - <<EOF\nfix: ready for review\nEOF'
passes_case "case 28 gh pr list" 'gh pr list --state open'

script_case() {
  local label="$1" body="$2" invoke="$3" want="$4" f
  f=$(mktemp "$TMP_ROOT/script.XXXXXX.sh")
  printf '%s\n' "$body" >"$f"
  mk_repo
  reset_case
  run_guard "${invoke//@F@/$f}" "$REPO"
  expect_code "$label" "$want"
  [ "$want" -eq 2 ] && expect_err "$label" "write the flip plainly"
  expect_log_empty "$label"
}

script_case "case 28 bash script" 'gh pr ready 5' 'bash @F@' 2
script_case "case 28 sh script" 'gh pr ready 5' 'sh @F@' 2
script_case "case 28 source script" 'gh pr ready 5' 'source @F@' 2
script_case "case 28 dot script" 'gh pr ready 5' '. @F@' 2
script_case "case 28 script with global flag" 'gh -R acme/widgets pr ready 5' 'bash @F@' 2
script_case "case 28 script variable gh" '$GH pr ready 5' 'bash @F@' 2
script_case "case 28 script no flip" 'echo hello' 'bash @F@' 0
script_case "case 28 script mentions only" 'echo already done' 'bash @F@' 0

script_case "case 29 script variable run" 'run "$x" "$y" "$z"' 'bash @F@' 0
script_case "case 29 script variable pr ready" 'gh $P $R 5' 'bash @F@' 0
script_case "case 29 quoted script path" 'gh pr ready 5' 'bash "@F@"' 2
script_case "case 29 grep alternation reads file" 'gh pr ready 5' "grep -n 'a\\|b' @F@ | head -5" 0
script_case "case 29 grep parens reads file" 'gh pr ready 5' "grep -n 'f()' @F@" 0
script_case "case 29 resolve-type fixture" 'echo unused' "$REPO_ROOT/agent-agnostic/hooks/resolve-type.sh --type feature" 0
script_case "case 29 workflow-setup fixture" 'echo unused' "$REPO_ROOT/agent-agnostic/hooks/workflow-setup.sh --type hotfix --name x" 0

MONITOR_LOOP='wt=/tmp/x-l3
while true; do h=$(git -C "$wt" log -1 --format='"'"'%h %cr'"'"' 2>/dev/null || echo "no-child"); d=$(git -C "$wt" status --porcelain 2>/dev/null | wc -l); g=""; for p in $(pgrep -f '"'"'Godot_v4[.]5-stable'"'"' 2>/dev/null); do g="$g $(ps -o pid=,etime=,pcpu= -p "$p" | tr -s '"'"' '"'"')"; done; echo "l3 head=[$h] dirty=$d godot=[${g:-none}]"; sleep 300; done'
passes_case "case 30 monitor loop of variables" "$MONITOR_LOOP"
passes_case "case 30 three variables" 'echo "$a" "$b" "$c"'
deny_case "case 30 variable gh and pr" '$X $Y ready 5'
deny_case "case 30 variable pr and ready" 'gh $P $R 5'

deny_case "case 28 variable gh" '$GH pr ready 12'
deny_case "case 28 backtick which gh" '`which gh` pr ready 5'

for flipcmd in 'gh -R other/thing pr ready 6' 'gh --repo other/thing pr ready 6'; do
  mk_repo
  reset_case
  put_view 6 6 "$OTHER_URL" feat-other "$FAKE_OID" main
  put_diff 6 "$CO"
  run_guard "$flipcmd" "$REPO"
  expect_code "case 28 [$flipcmd] dirty" 2
done

echo
echo "passed=$TOTAL_PASS failed=$TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
