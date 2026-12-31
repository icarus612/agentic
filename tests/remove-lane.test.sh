#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/remove-lane.py.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REL="agent-agnostic/hooks/remove-lane.py"
SCRIPT="$REPO_ROOT/$REL"
BIND="$REPO_ROOT/agent-agnostic/hooks/lane-bind.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE CLAUDE_WORKFLOWS_DIR
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -d "$d" ] && rm -rf "$d"
  done
}
trap cleanup EXIT

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

must() {
  "$@" >/dev/null 2>&1 && return 0
  echo "FIXTURE ERROR: $*"
  exit 2
}

OUTDIR=$(mktemp -d)
SCRATCH_DIRS+=("$OUTDIR")

# new_repo [workflows-dir-name]: sets T, MAIN, WF, PARENT, CWD and a private HOME
new_repo() {
  local wf="${1:-.workflows}"
  T=$(mktemp -d)
  T=$(cd "$T" && pwd -P)
  SCRATCH_DIRS+=("$T")
  export HOME="$T/home"
  mkdir -p "$HOME"
  MAIN="$T/main"
  WF="$MAIN/$wf"
  PARENT="$WF/job"
  CWD="$MAIN"
  must git init -q -b main "$MAIN"
  printf '.workflows/\n.artifacts/\n.claude/\ntrees/\n*.ignored\n' >"$MAIN/.gitignore"
  echo base >"$MAIN/base.txt"
  must git -C "$MAIN" add .gitignore base.txt
  must git -C "$MAIN" commit -q -m base
  must git -C "$MAIN" worktree add -q -b feature/job "$PARENT" main
  mkdir -p "$PARENT/.artifacts/reports"
  echo "log" >"$PARENT/.artifacts/progress-log.md"
}

# write_report <n> <status>
write_report() {
  printf '# Exit report\n\n```\nstatus: %s\nsubphases: 1.1\n```\n\n## Files touched\n' "$2" \
    >"$PARENT/.artifacts/reports/l$1-exit.md"
}

stamp() {
  must touch -d "$2" "$1"
}

# set_times <n> <worktree-time> <binding-time> <report-time>
set_times() {
  stamp "$WF/job-l$1/.git" "$2"
  stamp "$PARENT/.artifacts/lanes/l$1.agent" "$3"
  stamp "$PARENT/.artifacts/reports/l$1-exit.md" "$4"
}

# add_lane <n>: a finished lane (committed, merged, bound, reported); sets LANE, BRANCH
add_lane() {
  local n="$1"
  LANE="$WF/job-l$n"
  BRANCH="feature/job-l$n"
  must git -C "$MAIN" worktree add -q -b "$BRANCH" "$LANE" feature/job
  echo "work $n" >"$LANE/work-$n.txt"
  must git -C "$LANE" add "work-$n.txt"
  must git -C "$LANE" commit -q -m "lane $n"
  must git -C "$PARENT" merge -q --no-ff -m "merge l$n" "$BRANCH"
  must "$BIND" "$PARENT/.artifacts" "l$n" "agent$n"
  write_report "$n" success
  set_times "$n" '2020-01-01 00:00:00' '2020-01-02 00:00:00' '2020-01-03 00:00:00'
}

finished() {
  new_repo
  add_lane 1
}

OUT=""
ERR=""
ERR_LINES=0
CODE=0
run_script() {
  (cd "$CWD" && "$SCRIPT" "$@") >"$OUTDIR/out" 2>"$OUTDIR/err" </dev/null
  CODE=$?
  OUT=$(cat "$OUTDIR/out")
  ERR=$(cat "$OUTDIR/err")
  ERR_LINES=$(wc -l <"$OUTDIR/err")
}

snapshot() {
  git -C "$MAIN" worktree list --porcelain
  git -C "$MAIN" for-each-ref
  find "$T" -path "$MAIN/.git" -prune -o -type f -print0 | sort -z | xargs -0 -r sha256sum
  find "$T" -path "$MAIN/.git" -prune -o \( -type l -o -type d \) -printf '%y %p %l\n' | sort
}

# expect_refused <label> <token> <args...>
expect_refused() {
  local label="$1" token="$2" before after
  shift 2
  before=$(snapshot)
  run_script "$@"
  after=$(snapshot)
  if [ "$CODE" -eq 0 ] || [ "$CODE" -eq 126 ] || [ "$CODE" -eq 127 ]; then
    fail "$label" "expected a refusal exit, code=$CODE err=[$ERR]"
  elif [ "$ERR_LINES" -ne 1 ]; then
    fail "$label" "expected one stderr line, got $ERR_LINES: [$ERR]"
  elif [[ "$ERR" != "remove-lane: refused: "* ]] || [[ "$ERR" != *"$token"* ]]; then
    fail "$label" "expected token [$token], err=[$ERR]"
  elif [ "$before" != "$after" ]; then
    fail "$label" "something changed on disk or in git"
  else
    pass "$label"
  fi
}

registered() {
  git -C "$MAIN" worktree list --porcelain | grep -qxF -e "worktree $1"
}

has_branch() {
  git -C "$MAIN" rev-parse -q --verify "refs/heads/$1" >/dev/null
}

# expect_removed <label> <args...>: LANE and BRANCH gone, parent untouched
expect_removed() {
  local label="$1" before after head_before head_after
  shift
  before=$(cd "$PARENT" && find . -type f -print0 | sort -z | xargs -0 -r sha256sum)
  head_before=$(git -C "$PARENT" rev-parse HEAD)
  run_script "$@"
  after=$(cd "$PARENT" 2>/dev/null && find . -type f -print0 | sort -z | xargs -0 -r sha256sum)
  head_after=$(git -C "$PARENT" rev-parse HEAD 2>/dev/null)
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE err=[$ERR]"
  elif [ -e "$LANE" ]; then
    fail "$label" "lane folder still there"
  elif registered "$LANE"; then
    fail "$label" "worktree still registered"
  elif has_branch "$BRANCH"; then
    fail "$label" "branch $BRANCH still there"
  elif [ "$before" != "$after" ] || [ "$head_before" != "$head_after" ]; then
    fail "$label" "parent worktree or run folder changed"
  elif ! registered "$PARENT" || ! has_branch feature/job; then
    fail "$label" "parent worktree or branch lost"
  else
    pass "$label"
  fi
}

# --- success ---

finished
expect_removed "01: finished lane is removed, branch deleted, parent untouched" "$LANE"

finished
echo junk >"$LANE/build.ignored"
expect_removed "02: a git-ignored file goes with the lane" "$LANE"

finished
CWD="$PARENT"
expect_removed "03: run from the parent worktree" "$LANE"

finished
expect_removed "04: relative lane path" ".workflows/job-l1"

new_repo
add_lane 12
expect_removed "05: two-digit lane number" "$LANE"

finished
set_times 1 '2020-01-01 00:00:00.000000001' '2020-01-01 00:00:00.000000001' '2020-01-01 00:00:00.000000002'
expect_removed "06: report newer by one nanosecond is enough" "$LANE"

new_repo trees
mkdir -p "$MAIN/.claude"
printf '{"env": {"CLAUDE_WORKFLOWS_DIR": "trees"}}\n' >"$MAIN/.claude/settings.json"
add_lane 1
expect_removed "07: configured relative workflows folder is honoured" "$LANE"

finished
CWD="$LANE"
expect_removed "08: run from inside the lane" "$LANE"

# --- check 0: usage ---

finished
expect_refused "10a: no argument" "usage"
expect_refused "10b: two arguments" "usage" "$LANE" "$LANE"
expect_refused "10c: --force alone" "usage" --force
expect_refused "10d: --force before the path" "usage" --force "$LANE"
expect_refused "10e: a single dash option" "usage" -f

# --- check 1: where ---

finished
mkdir -p "$T/plain"
CWD="$T/plain"
export GIT_CEILING_DIRECTORIES="$T"
expect_refused "11: current directory not in a git repo" "git repository" "$LANE"
unset GIT_CEILING_DIRECTORIES

finished
expect_refused "12a: the main checkout" "outside the workflows folder" "$MAIN"
must git -C "$MAIN" worktree add -q -b feature/job-l3 "$T/job-l3" feature/job
expect_refused "12b: a worktree outside the workflows folder" "outside the workflows folder" "$T/job-l3"
must ln -s "$T/job-l3" "$WF/job-l3"
expect_refused "12c: a link in the workflows folder that leads outside" "outside the workflows folder" "$WF/job-l3"

finished
mkdir -p "$WF/stray-l1"
expect_refused "13: an unregistered folder" "not a registered worktree" "$WF/stray-l1"

# --- check 2: is it a lane ---

finished
expect_refused "14: the run's main worktree" "not a lane" "$PARENT"

new_repo
add_lane 2
mkdir -p "$LANE/.artifacts"
echo "log" >"$LANE/.artifacts/progress-log.md"
expect_refused "15: a run named job-l2 with its own progress log" "not a lane" "$LANE"

finished
must git -C "$MAIN" worktree add -q -b feature/other-l1 "$WF/other" feature/job
expect_refused "16: folder name without -l<n>" "not a lane" "$WF/other"

finished
must git -C "$LANE" checkout -q -b feature/job-x
expect_refused "17a: branch without -l<n>" "not a lane" "$LANE"

finished
must git -C "$LANE" checkout -q -b feature/job-l2
expect_refused "17b: branch ends in another lane number" "not a lane" "$LANE"

finished
must git -C "$LANE" checkout -q --detach
expect_refused "17c: detached HEAD" "not a lane" "$LANE"

# --- check 3: parent worktree ---

finished
must git -C "$MAIN" worktree remove "$PARENT"
expect_refused "18a: parent branch not checked out anywhere" "parent worktree" "$LANE"

finished
must git -C "$PARENT" branch -m feature/renamed
expect_refused "18b: parent branch does not exist" "parent worktree" "$LANE"

finished
must git -C "$MAIN" worktree move "$PARENT" "$T/elsewhere"
expect_refused "18c: parent worktree outside the workflows folder" "parent worktree" "$LANE"

# --- check 4: merged ---

finished
echo more >"$LANE/more.txt"
must git -C "$LANE" add more.txt
must git -C "$LANE" commit -q -m more
expect_refused "19a: an unmerged commit" "not in the parent branch" "$LANE"
echo dirty >"$LANE/dirty.txt"
expect_refused "19b: unmerged and unsaved, the earlier check wins" "not in the parent branch" "$LANE"

# --- check 5: unsaved ---

finished
echo changed >>"$LANE/work-1.txt"
expect_refused "20a: a changed file" "unsaved" "$LANE"

finished
echo new >"$LANE/new.txt"
expect_refused "20b: an untracked file" "unsaved" "$LANE"

finished
echo new >"$LANE/new.txt"
printf '[status]\n\tshowUntrackedFiles = no\n' >"$HOME/.gitconfig"
if [ -z "$(git -C "$LANE" status --porcelain)" ]; then
  expect_refused "20c: untracked file with status.showUntrackedFiles=no" "unsaved" "$LANE"
else
  fail "20c: fixture" "the setting did not hide the untracked file"
fi

finished
echo garbage >"$MAIN/.git/worktrees/job-l1/index"
expect_refused "20d: git status fails in the lane" "unsaved" "$LANE"

# --- check 6: exit report ---

finished
rm "$PARENT/.artifacts/reports/l1-exit.md"
expect_refused "21a: no exit report" "exit report" "$LANE"

for status in blocked needs-input failed; do
  finished
  write_report 1 "$status"
  stamp "$PARENT/.artifacts/reports/l1-exit.md" '2020-01-03 00:00:00'
  expect_refused "21b: status $status" "exit report" "$LANE"
done

finished
printf '```\nstatus: failed\n```\n\n```\nstatus: success\n```\n' >"$PARENT/.artifacts/reports/l1-exit.md"
expect_refused "21c: only the first fenced block counts" "exit report" "$LANE"

finished
printf 'status: success\n\n```\nsubphases: 1.1\n```\n' >"$PARENT/.artifacts/reports/l1-exit.md"
expect_refused "21d: status line outside the first fenced block" "exit report" "$LANE"

# --- check 7: binding and age ---

finished
rm "$PARENT/.artifacts/lanes/l1.agent"
expect_refused "22: no lane binding" "no lane binding" "$LANE"

finished
set_times 1 '2020-01-05 00:00:00' '2020-01-01 00:00:00' '2020-01-03 00:00:00'
expect_refused "23a: report older than the worktree" "older than" "$LANE"

finished
set_times 1 '2020-01-01 00:00:00' '2020-01-05 00:00:00' '2020-01-03 00:00:00'
expect_refused "23b: report older than the binding (relaunch)" "older than" "$LANE"

finished
set_times 1 '2020-01-03 00:00:00.000000005' '2020-01-01 00:00:00' '2020-01-03 00:00:00.000000005'
expect_refused "23c: report same age as the worktree" "older than" "$LANE"

finished
set_times 1 '2020-01-01 00:00:00' '2020-01-03 00:00:00.000000002' '2020-01-03 00:00:00.000000001'
expect_refused "23d: report older than the binding by one nanosecond" "older than" "$LANE"

# --- removal and branch delete failures ---

finished
must git -C "$MAIN" worktree lock "$LANE"
before=$(snapshot)
run_script "$LANE"
label="24: git refuses the worktree removal (locked)"
if [ "$CODE" -eq 0 ] || [ "$CODE" -eq 126 ] || [ "$CODE" -eq 127 ]; then
  fail "$label" "expected a refusal exit, code=$CODE err=[$ERR]"
elif [[ "$ERR" != "remove-lane: refused: "* ]] || [[ "$ERR" != *lock* ]]; then
  fail "$label" "err=[$ERR]"
elif [ "$before" != "$(snapshot)" ]; then
  fail "$label" "something changed on disk or in git"
else
  pass "$label"
fi

finished
: >"$MAIN/.git/refs/heads/$BRANCH.lock"
run_script "$LANE"
label="25: branch delete fails after the worktree is removed"
if [ "$CODE" -eq 0 ] || [ "$CODE" -eq 126 ] || [ "$CODE" -eq 127 ]; then
  fail "$label" "expected a failing exit, code=$CODE err=[$ERR]"
elif [ -e "$LANE" ] || registered "$LANE"; then
  fail "$label" "worktree still there"
elif ! has_branch "$BRANCH"; then
  fail "$label" "branch is gone"
elif [ "$ERR_LINES" -ne 1 ]; then
  fail "$label" "expected one stderr line, got $ERR_LINES: [$ERR]"
elif [[ "$ERR" != *"could not delete branch $BRANCH"* ]] || [[ "$ERR" != *removed* ]]; then
  fail "$label" "err=[$ERR]"
else
  pass "$label"
fi

# --- end to end: flat install, real setup and launch binding ---

HOOKS_SRC="$REPO_ROOT/agent-agnostic/hooks"

new_repo
must git -C "$MAIN" worktree remove "$PARENT"
must git -C "$MAIN" branch -q -d feature/job
INSTALL="$T/hooks"
mkdir -p "$INSTALL"
must cp -p "$SCRIPT" "$HOOKS_SRC/resolve-config.sh" "$HOOKS_SRC/lane-bind.sh" \
  "$REPO_ROOT/agent-specific/claude/hooks/lane-bind-on-launch.sh" "$INSTALL/"
SCRIPT="$INSTALL/remove-lane.py"
(cd "$MAIN" && must "$HOOKS_SRC/workflow-setup.sh" --type feature --name job) || exit 2
(cd "$MAIN" && must "$HOOKS_SRC/workflow-setup.sh" --parent feature/job --type feature --name job-l1) || exit 2
LANE="$WF/job-l1"
BRANCH="feature/job-l1"

launch() {
  printf '{"tool_input":{"subagent_type":"builder","prompt":"lane-id: l1\\nrun-dir: %s"},"tool_response":{"agentId":"%s"}}' \
    "$PARENT/.artifacts" "$1" | must "$INSTALL/lane-bind-on-launch.sh" || exit 2
  [ "$(cat "$PARENT/.artifacts/lanes/l1.agent")" = "$1" ] || exit 2
}

real_report() {
  local sha
  sha=$(git -C "$LANE" rev-parse --short HEAD)
  mkdir -p "$PARENT/.artifacts/reports"
  printf '# Exit report\n\n```\nstatus: success\nsubphases: 1.1\n```\n\n## Files touched\n\n- work.txt\n\n## Tests\n\n- ran: true @ %s -> pass\n\n## Evidence\n\nok\n' \
    "$sha" >"$PARENT/.artifacts/reports/l1-exit.md"
  must "$HOOKS_SRC/validate-report.sh" --kind exit "$PARENT/.artifacts/reports/l1-exit.md"
}

launch first
echo work >"$LANE/work.txt"
must git -C "$LANE" add work.txt
must git -C "$LANE" commit -q -m work
must git -C "$PARENT" merge -q "$BRANCH"
real_report
CWD="$PARENT"
set_times 1 '2020-01-01 00:00:00' '2020-01-02 00:00:00' '2020-01-03 00:00:00'
launch second
expect_refused "26: a relaunched lane is unfinished until it reports again" "older than" "$LANE"
real_report
stamp "$PARENT/.artifacts/reports/l1-exit.md" 'now + 1 minute'
expect_removed "27: installed script removes a lane made and bound by the real scripts" "$LANE"
SCRIPT="$REPO_ROOT/$REL"

# --- source ---

if [ -f "$SCRIPT" ]; then
  if [ "$(head -n 1 "$SCRIPT")" = "#!/usr/bin/env python3" ]; then
    pass "30: first line is the python3 line"
  else
    fail "30: first line is the python3 line" "it is not"
  fi
  if [ -x "$SCRIPT" ]; then pass "31: file is executable"; else fail "31: file is executable" "no x bit"; fi
  mode=$(git -C "$REPO_ROOT" ls-files -s -- "$REL" | cut -d' ' -f1)
  if [ "$mode" = 100755 ]; then
    pass "32: git records mode 100755"
  else
    fail "32: git records mode 100755" "mode=[$mode]"
  fi
  for banned in --force -D; do
    grep -qF -e "$banned" "$SCRIPT"
    rc=$?
    if [ "$rc" -eq 1 ]; then
      pass "33: source has no $banned"
    else
      fail "33: source has no $banned" "grep exit $rc"
    fi
  done
else
  fail "30-33: source checks" "$REL is missing"
fi

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
