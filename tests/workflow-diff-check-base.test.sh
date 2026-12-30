#!/usr/bin/env bash
# workflow-diff-check-base.test.sh: which files the Stop hook treats as the run's own, and look-only runs.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/workflow-diff-check.sh"
MARKER="WDC-BASE-FAKE-VITEST-FAILURE"

TOTAL_PASS=0
TOTAL_FAIL=0

ROOT="$(mktemp -d)" || exit 1
trap 'rm -rf "$ROOT"' EXIT

mkdir -p "$ROOT/home" "$ROOT/xdg"
export HOME="$ROOT/home"
export XDG_RUNTIME_DIR="$ROOT/xdg"
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME="wdc-base-test" GIT_AUTHOR_EMAIL="wdc-base-test@example.com"
export GIT_COMMITTER_NAME="wdc-base-test" GIT_COMMITTER_EMAIL="wdc-base-test@example.com"
unset XDG_CONFIG_HOME CLAUDE_BASE_BRANCH CLAUDE_WORKFLOWS_DIR

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

commit_file() {
  local dir="$1" path="$2" content="$3"
  mkdir -p "$(dirname "$dir/$path")" &&
    printf '%s\n' "$content" >"$dir/$path" &&
    git -C "$dir" add -- "$path" &&
    git -C "$dir" commit -q -m "add $path"
}

write_js() {
  mkdir -p "$(dirname "$1/$2")" && printf 'console.log("%s");\n' "$2" >"$1/$2"
}

fake_runner() {
  local dir="$1" record="$2"
  mkdir -p "$dir/node_modules/.bin" || return 1
  {
    echo '#!/usr/bin/env bash'
    printf 'printf "%%s\\n" "$@" >>%q\n' "$record"
    printf 'echo "%s" >&2\n' "$MARKER"
    echo 'exit 1'
  } >"$dir/node_modules/.bin/vitest"
  chmod +x "$dir/node_modules/.bin/vitest"
}

write_settings() {
  mkdir -p "$1/.claude" &&
    printf '{"env": {"CLAUDE_BASE_BRANCH": "%s"}}\n' "$2" >"$1/.claude/settings.json"
}

write_log() {
  local dir="$1" base="${2-}"
  mkdir -p "$dir/.artifacts" || return 1
  {
    printf '# Progress log\n\n'
    [ -n "$base" ] && printf -- '- Base: `%s`\n' "$base"
    printf '\n## Stage\n\nbuild\n'
  } >"$dir/.artifacts/progress-log.md"
}

# main = baseline; dev = main + src/dev.js; settings name dev.
new_repo() {
  local dir="$1"
  git init -q -b main "$dir" &&
    printf '.artifacts/\n.workflows/\nnode_modules/\n.claude/\n' >"$dir/.gitignore" &&
    git -C "$dir" add -- .gitignore &&
    git -C "$dir" commit -q -m baseline &&
    git -C "$dir" checkout -q -b dev &&
    commit_file "$dir" src/dev.js 'console.log("dev");' &&
    git -C "$dir" checkout -q main
}

# new_run <main> <start-point> [progress-log base]; sets RUN and REC.
new_run() {
  local main="$1" start="$2" base="${3-}"
  RUN="$main/.workflows/run"
  REC="$main.args"
  git -C "$main" worktree add -q --no-track -b bug/run "$RUN" "$start" >/dev/null &&
    commit_file "$RUN" docs/notes.md '# notes' &&
    fake_runner "$RUN" "$REC" &&
    write_log "$RUN" "$base"
}

fixture_a() {
  MAIN="$ROOT/$1"
  new_repo "$MAIN" && write_settings "$MAIN" dev && new_run "$MAIN" dev
}

OUT=""
ERR=""
CODE=0
run_hook() {
  local cwd="$1" sid="${2-}" payload
  if [ -n "$sid" ]; then
    payload=$(printf '{"session_id": "%s", "cwd": "%s"}' "$sid" "$cwd")
  else
    payload=$(printf '{"cwd": "%s"}' "$cwd")
  fi
  rm -f "$REC"
  printf '%s' "$payload" | "$SCRIPT" >"$ROOT/out" 2>"$ROOT/err"
  CODE=$?
  OUT=$(cat "$ROOT/out")
  ERR=$(cat "$ROOT/err")
}

received_js() {
  [ -f "$REC" ] && grep '\.js$' "$REC" | sort -u | tr '\n' ' '
}

expect_no_run() {
  local label="$1"
  if [ "$CODE" -eq 0 ] && [ ! -e "$REC" ]; then
    pass "$label: exit 0, no test run"
  else
    fail "$label: exit 0, no test run" "code=$CODE ran_js=[$(received_js)] out=[$OUT] err=[$ERR]"
  fi
}

expect_exit2() {
  local label="$1"
  if [ "$CODE" -eq 2 ] && [ -e "$REC" ] && printf '%s\n' "$ERR" | grep -qF "$MARKER"; then
    pass "$label: exit 2, runner output on stderr"
  else
    fail "$label: exit 2, runner output on stderr" "code=$CODE ran_js=[$(received_js)] err=[$ERR]"
  fi
}

expect_only() {
  local label="$1" file="$2" got
  got=$(received_js)
  if [ "$got" = "$file " ]; then
    pass "$label: runner received only $file"
  else
    fail "$label: runner received only $file" "got=[$got]"
  fi
}

case_a() {
  local label="a: run cut from dev, docs commit only"
  fixture_a a || { fail "$label" "fixture setup"; return; }
  run_hook "$RUN"
  expect_no_run "$label"
}

case_b() {
  local label="b: main checkout on dev, clean tree"
  MAIN="$ROOT/b"
  REC="$MAIN.args"
  { new_repo "$MAIN" && write_settings "$MAIN" dev && git -C "$MAIN" checkout -q dev &&
    fake_runner "$MAIN" "$REC" && write_log "$MAIN" &&
    [ -z "$(git -C "$MAIN" status --porcelain)" ]; } || { fail "$label" "fixture setup"; return; }
  run_hook "$MAIN"
  expect_no_run "$label"
  write_js "$MAIN" src/loose.js
  run_hook "$MAIN"
  expect_exit2 "$label, control with uncommitted file"
  expect_only "$label, control with uncommitted file" src/loose.js
}

case_c() {
  local label="c: run commits its own js file"
  fixture_a c && commit_file "$RUN" src/own.js 'console.log("own");' ||
    { fail "$label" "fixture setup"; return; }
  run_hook "$RUN"
  expect_exit2 "$label"
  expect_only "$label" src/own.js
}

case_d() {
  local label="d: run has an uncommitted js file"
  fixture_a d && write_js "$RUN" src/loose.js || { fail "$label" "fixture setup"; return; }
  run_hook "$RUN"
  expect_exit2 "$label"
  expect_only "$label" src/loose.js
}

case_e() {
  local label="e: progress log Base rel beats settings dev"
  MAIN="$ROOT/e"
  { new_repo "$MAIN" && write_settings "$MAIN" dev &&
    git -C "$MAIN" checkout -q -b rel dev &&
    commit_file "$MAIN" src/rel.js 'console.log("rel");' &&
    git -C "$MAIN" checkout -q main &&
    new_run "$MAIN" rel rel; } || { fail "$label" "fixture setup"; return; }
  run_hook "$RUN"
  expect_no_run "$label"
  write_js "$RUN" src/loose.js
  run_hook "$RUN"
  expect_exit2 "$label, control with uncommitted file"
  expect_only "$label, control with uncommitted file" src/loose.js
}

case_f() {
  local label="f: origin/dev ahead of local dev"
  local upstream="$ROOT/f-upstream"
  MAIN="$ROOT/f"
  { new_repo "$upstream" &&
    git clone -q "$upstream" "$MAIN" &&
    git -C "$MAIN" branch -q --no-track dev origin/dev &&
    git -C "$upstream" checkout -q dev &&
    commit_file "$upstream" src/upstream.js 'console.log("upstream");' &&
    git -C "$MAIN" fetch -q origin &&
    [ "$(git -C "$MAIN" rev-list --count dev..origin/dev)" = 1 ] &&
    write_settings "$MAIN" dev &&
    new_run "$MAIN" origin/dev; } || { fail "$label" "fixture setup"; return; }
  run_hook "$RUN"
  expect_no_run "$label"
  write_js "$RUN" src/loose.js
  run_hook "$RUN"
  expect_exit2 "$label, control with uncommitted file"
  expect_only "$label, control with uncommitted file" src/loose.js
}

case_g() {
  local label="g: settings name a missing branch"
  MAIN="$ROOT/g"
  { new_repo "$MAIN" && write_settings "$MAIN" no-such-branch && new_run "$MAIN" dev &&
    commit_file "$RUN" src/own.js 'console.log("own");'; } || { fail "$label" "fixture setup"; return; }
  run_hook "$RUN"
  expect_no_run "$label, committed file only"
  write_js "$RUN" src/loose.js
  run_hook "$RUN"
  expect_exit2 "$label, plus uncommitted file"
  expect_only "$label, plus uncommitted file" src/loose.js
}

write_record() {
  mkdir -p "$XDG_RUNTIME_DIR/dae-run" && printf 'MODE=%s\n' "$2" >"$XDG_RUNTIME_DIR/dae-run/$1"
}

# look_case <name> <label> <session-id> [<record-session-id> <mode>]
look_case() {
  local name="$1" label="$2" sid="$3"
  fixture_a "$name" && write_js "$RUN" src/loose.js || { fail "$label" "fixture setup"; return 1; }
  if [ $# -gt 3 ]; then
    write_record "$4" "$5" || { fail "$label" "record setup"; return 1; }
  fi
  run_hook "$RUN" "$sid"
}

case_h() {
  local label="h: own record says look-only"
  look_case h "$label" wdc-sess-h wdc-sess-h look-only || return
  expect_no_run "$label"
}

case_i() {
  local label="i: own record says building"
  look_case i "$label" wdc-sess-i wdc-sess-i building || return
  expect_exit2 "$label"
}

case_j() {
  local label="j: no record"
  look_case j "$label" wdc-sess-j || return
  expect_exit2 "$label"
}

case_k() {
  local label="k: only another session's record says look-only"
  look_case k "$label" wdc-sess-k wdc-sess-other look-only || return
  expect_exit2 "$label"
}

case_a
case_b
case_c
case_d
case_e
case_f
case_g
case_h
case_i
case_j
case_k

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
