#!/usr/bin/env bash
# parent-tree-guard.test.sh
#
# SYNOPSIS
#   bash tests/parent-tree-guard.test.sh
#
# DESCRIPTION
#   Blind contract test for agent-agnostic/hooks/parent-tree-guard.sh (Packet
#   2, subphase 4.2): a PostToolUse/Stop hook that walks up from the JSON
#   payload's "cwd" (or the process's actual $PWD if cwd is missing/the
#   payload can't be parsed) looking for an ancestor directory containing
#   .artifacts/progress-log.md (the "marker", same convention as the sibling
#   hook scope-writes.sh). No marker anywhere in the ancestry -> exit 0,
#   inert. A marker found -> that ancestor is the "marked parent worktree";
#   `git status --porcelain` there is classified path by path into ALLOWED
#   (resolves under the resolved CLAUDE_PROJECT_PLANS_DIR or CLAUDE_DOCS_DIR,
#   both worktree-root-relative via resolve-config.sh) or a PRODUCT CHANGE.
#   Zero product changes -> exit 0; one or more -> exit 2 naming every
#   offending path on stderr.
#
#   Written from the contract text alone. Never reads
#   agent-agnostic/hooks/parent-tree-guard.sh's source, in any mode -- nor
#   scope-writes.sh's or verify-scope.sh's. resolve-config.sh IS read and
#   shelled out to (a pattern/tool, not the implementation under test) to
#   learn the real resolved plans/docs dirs for fixtures.
#
# EXIT CODES
#   0  every case passed
#   1  at least one case failed (or the bash -n sanity precondition failed)
#
# Runnable as `bash tests/parent-tree-guard.test.sh` from any working
# directory.

set -uo pipefail

# ---------------------------------------------------------------------------
# Locate the script under test relative to this file's own location.
# ---------------------------------------------------------------------------
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/parent-tree-guard.sh"
RESOLVE_CONFIG="$REPO_ROOT/agent-agnostic/hooks/resolve-config.sh"

# ---------------------------------------------------------------------------
# Bookkeeping
# ---------------------------------------------------------------------------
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

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

# ---------------------------------------------------------------------------
# Fixture helpers
# ---------------------------------------------------------------------------

git_init_repo() {
  local dir="$1"
  git -C "$dir" init -q
  git -C "$dir" config user.email "parent-tree-guard-test@example.com"
  git -C "$dir" config user.name "parent-tree-guard-test"
}

commit_all() {
  local dir="$1" msg="$2"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m "$msg" >/dev/null
}

# resolved_plans_dir / resolved_docs_dir <marked-root> -- shell out to the
# real resolve-config.sh (a tool, not the implementation under test) to
# learn where the hook is contractually supposed to look, exactly as the
# contract specifies the hook itself must call it.
resolved_plans_dir() {
  local root="$1" rel
  rel=$("$RESOLVE_CONFIG" CLAUDE_PROJECT_PLANS_DIR --default /project-plans/ --root "$root" 2>/dev/null)
  printf '%s' "${root%/}${rel}"
}

resolved_docs_dir() {
  local root="$1" rel
  rel=$("$RESOLVE_CONFIG" CLAUDE_DOCS_DIR --default /docs --root "$root" --expect path 2>/dev/null)
  printf '%s' "${root%/}${rel}"
}

# new_parent_worktree -- prints a fresh scratch dir path: git init'd, one
# baseline commit (README.md, a committed .gitignore containing
# `.artifacts/` -- the real repo's own convention per artifact-locations --
# and an ordinary tracked product file under agent-agnostic/hooks/), then the
# .artifacts/progress-log.md marker created (untracked -- the hook detects
# the marker by file EXISTENCE via -f, not via git). A main checkout: role
# `scratch`.
#
# .artifacts/ is gitignored in EVERY fixture built by this helper, not just
# case06's: the contract explicitly says behavior is UNSPECIFIED for a path
# under an un-gitignored, untracked .artifacts/ (case06 alone tests that
# directory's git-visible content). Leaving it un-gitignored here would make
# every "clean" / exit-0 assertion depend on that unspecified classification
# instead of on the acceptance criterion actually being tested.
new_parent_worktree() {
  local dir
  dir=$(new_scratch)
  git_init_repo "$dir"
  printf '# fixture repo\n' >"$dir/README.md"
  printf '.artifacts/\n' >"$dir/.gitignore"
  mkdir -p "$dir/agent-agnostic/hooks"
  printf 'echo baseline\n' >"$dir/agent-agnostic/hooks/some-file.sh"
  commit_all "$dir" "baseline"
  mkdir -p "$dir/.artifacts"
  printf 'baseline progress\n' >"$dir/.artifacts/progress-log.md"
  printf '%s' "$dir"
}

# new_parent_worktree_with_role <role> -- a REAL linked run parent at
# <container>/.workflows/run on branch feature/run (container has no marker of
# its own). The role is delivered via agent_type in run_guard's default
# payload; "orchestrator" means no agent_type.
LINKED_WT_COUNTER=0
new_container() {
  local dir
  dir=$(new_scratch)
  git_init_repo "$dir"
  printf '# fixture repo\n' >"$dir/README.md"
  printf '.artifacts/\n.workflows/\n' >"$dir/.gitignore"
  mkdir -p "$dir/agent-agnostic/hooks"
  printf 'echo baseline\n' >"$dir/agent-agnostic/hooks/some-file.sh"
  commit_all "$dir" "baseline"
  printf '%s' "$dir"
}

ROLE_DIR=$(new_scratch)
role_file_for() { printf '%s/%s' "$ROLE_DIR" "$(printf '%s' "$1" | sha1sum | cut -d' ' -f1)"; }
set_agent_type() {
  local path="$1" role="$2"
  if [ "$role" = "orchestrator" ] || [ -z "$role" ]; then
    rm -f "$(role_file_for "$path")"
  else
    printf '%s' "$role" >"$(role_file_for "$path")"
  fi
}

new_parent_worktree_linked_with_role() {
  local role="$1" container target
  container=$(new_container)
  target="$container/.workflows/run"
  LINKED_WT_COUNTER=$((LINKED_WT_COUNTER + 1))
  git -C "$container" worktree add -q -b "feature/run" "$target" >/dev/null 2>&1
  mkdir -p "$target/.artifacts"
  printf 'baseline progress\n' >"$target/.artifacts/progress-log.md"
  set_agent_type "$target" "$role"
  printf '%s' "$target"
}

new_parent_worktree_with_role() { new_parent_worktree_linked_with_role "$1"; }

# new_lane_root_pair -- prints "<parent-path> <child-path>": a linked run parent
# at <container>/.workflows/run (feature/run, progress-log.md present) and its
# lane child at <container>/.workflows/run-l1 (feature/run-l1).
new_lane_root_pair() {
  local container parent child
  container=$(new_container)
  parent="$container/.workflows/run"
  child="$container/.workflows/run-l1"
  git -C "$container" worktree add -q -b "feature/run" "$parent" >/dev/null 2>&1
  git -C "$container" worktree add -q -b "feature/run-l1" "$child" "feature/run" >/dev/null 2>&1
  mkdir -p "$parent/.artifacts"
  printf 'baseline progress\n' >"$parent/.artifacts/progress-log.md"
  printf '%s %s' "$parent" "$child"
}

# run_guard <cwd-dir> [stdin-json] -- invokes the hook with cwd set to
# <cwd-dir>; the default payload carries the fixture's agent_type, if any.
OUT=""
ERR=""
CODE=0
run_guard() {
  local cwd_dir="$1" stdin_json="${2-}" role_f ident=""
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  if [ -z "${2+x}" ]; then
    role_f=$(role_file_for "$cwd_dir")
    [ -f "$role_f" ] && ident=$(printf ', "agent_type": "%s"' "$(cat "$role_f")")
    stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash"%s}' "$cwd_dir" "$ident")
  fi
  ( cd "$cwd_dir" && printf '%s' "$stdin_json" | "$SCRIPT" ) >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}


# ---------------------------------------------------------------------------
# Case 00: bash -n sanity precondition (script must at least parse)
# ---------------------------------------------------------------------------
SYN_ERR_FILE=$(mktemp)
if bash -n "$SCRIPT" 2>"$SYN_ERR_FILE"; then
  pass "00: bash -n parent-tree-guard.sh exits 0"
else
  fail "00: bash -n parent-tree-guard.sh exits 0" "syntax error: $(cat "$SYN_ERR_FILE")"
  rm -f "$SYN_ERR_FILE"
  echo "sanity failed: nothing else can be trusted, stopping."
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
rm -f "$SYN_ERR_FILE"

# ---------------------------------------------------------------------------
# Case 01: clean parent worktree -> exit 0
# ---------------------------------------------------------------------------
case01() {
  local label="01: clean parent worktree (git status --porcelain reports nothing) -> exit 0"
  local wt
  wt=$(new_parent_worktree)
  run_guard "$wt"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case01

# ---------------------------------------------------------------------------
# Case 02: modified tracked product file -> exit 2, stderr names it
# ---------------------------------------------------------------------------
case02() {
  local label="02: modified tracked product file -> exit 2, stderr names it"
  local wt
  wt=$(new_parent_worktree_with_role "orchestrator")
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label -> stderr contains the literal path" "err=[$ERR]"
    return
  fi
  pass "$label"
}
case02

# ---------------------------------------------------------------------------
# Case 03: untracked product file -> exit 2, stderr names it
# ---------------------------------------------------------------------------
case03() {
  local label="03: untracked product file -> exit 2, stderr names it"
  local wt
  wt=$(new_parent_worktree_with_role "orchestrator")
  printf 'echo brand new\n' >"$wt/agent-agnostic/hooks/new-file.sh"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/new-file.sh"; then
    fail "$label -> stderr contains the literal path" "err=[$ERR]"
    return
  fi
  pass "$label"
}
case03

# ---------------------------------------------------------------------------
# Case 04 (Packet C fallout): modified file under the resolved plans dir,
# named existing-plan.md (not *-review.md/sync-report.md) -> exit 2
# (offender). Positive control in the same fixture shape: a *-review.md
# change instead is still clean (exit 0).
# ---------------------------------------------------------------------------
case04() {
  local label="04: modified file under the resolved plans dir (non-matching name) -> exit 2 (offender)"
  local wt plans_dir plan_file
  wt=$(new_parent_worktree_with_role "orchestrator")
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir"
  plan_file="$plans_dir/existing-plan.md"
  printf '# plan\n' >"$plan_file"
  commit_all "$wt" "add plan file under plans dir"
  printf '# plan v2\n' >"$plan_file"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE plans_dir=[$plans_dir] out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "existing-plan.md"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label"

  local wt2 plans_dir2 review_file
  wt2=$(new_parent_worktree_with_role "orchestrator")
  plans_dir2=$(resolved_plans_dir "$wt2")
  if [ -z "$plans_dir2" ]; then
    fail "04: positive control (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir2"
  review_file="$plans_dir2/existing-plan-review.md"
  printf '# review\n' >"$review_file"
  commit_all "$wt2" "add review file under plans dir"
  printf '# review v2\n' >"$review_file"
  run_guard "$wt2"
  if [ "$CODE" -ne 0 ]; then
    fail "04: positive control -- *-review.md change under plans dir still clean" "code=$CODE plans_dir=[$plans_dir2] out=[$OUT] err=[$ERR]"
    return
  fi
  pass "04: positive control -- *-review.md change under plans dir still clean"
}
case04

# ---------------------------------------------------------------------------
# Case 05 (Packet C fallout): modified file under the resolved docs dir ->
# exit 2, unconditionally -- the docs root is never clean for orchestrator's
# rule. A positive control isn't possible for docs itself; instead, a
# *-review.md change under the PLANS dir in an otherwise-identical fresh
# fixture is shown still clean, proving the hook isn't just broken/
# blanket-denying.
# ---------------------------------------------------------------------------
case05() {
  local label="05: modified file under the resolved docs dir -> exit 2 (docs root never clean for orchestrator's rule)"
  local wt docs_dir doc_file
  wt=$(new_parent_worktree_with_role "orchestrator")
  docs_dir=$(resolved_docs_dir "$wt")
  if [ -z "$docs_dir" ]; then
    fail "$label (prereq: resolve docs dir)" "resolve-config.sh could not resolve CLAUDE_DOCS_DIR"
    return
  fi
  mkdir -p "$docs_dir"
  doc_file="$docs_dir/existing-doc.md"
  printf '# doc\n' >"$doc_file"
  commit_all "$wt" "add doc file under docs dir"
  printf '# doc v2\n' >"$doc_file"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE docs_dir=[$docs_dir] out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "existing-doc.md"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label"

  local wt2 plans_dir2 review_file
  wt2=$(new_parent_worktree_with_role "orchestrator")
  plans_dir2=$(resolved_plans_dir "$wt2")
  if [ -z "$plans_dir2" ]; then
    fail "05: positive control (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir2"
  review_file="$plans_dir2/existing-plan-review.md"
  printf '# review\n' >"$review_file"
  commit_all "$wt2" "add review file under plans dir"
  printf '# review v2\n' >"$review_file"
  run_guard "$wt2"
  if [ "$CODE" -ne 0 ]; then
    fail "05: positive control -- *-review.md change under plans dir still clean (hook isn't blanket-denying)" "code=$CODE plans_dir=[$plans_dir2] out=[$OUT] err=[$ERR]"
    return
  fi
  pass "05: positive control -- *-review.md change under plans dir still clean (hook isn't blanket-denying)"
}
case05

# ---------------------------------------------------------------------------
# Case 06: dirty only under a .gitignore'd .artifacts/ -> exit 0
# ---------------------------------------------------------------------------
case06() {
  local label="06: dirty only under a .gitignore'd .artifacts/ -> exit 0"
  local wt
  wt=$(new_scratch)
  git_init_repo "$wt"
  printf '# fixture repo\n' >"$wt/README.md"
  mkdir -p "$wt/agent-agnostic/hooks"
  printf 'echo baseline\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  printf '.artifacts/\n' >"$wt/.gitignore"
  commit_all "$wt" "baseline with .artifacts/ gitignored"
  mkdir -p "$wt/.artifacts"
  printf 'progress\n' >"$wt/.artifacts/progress-log.md"
  # Modify a second, uncommitted file under .artifacts/ too, to make sure
  # the dirt is entirely gitignored and produces nothing in git status.
  printf 'scratch\n' >"$wt/.artifacts/scratch.txt"

  # Sanity: confirm git status is actually clean under this fixture (the
  # contract's own caveat) before trusting the exit-0 assertion below.
  local porcelain
  porcelain=$(git -C "$wt" status --porcelain)
  if [ -n "$porcelain" ]; then
    fail "$label (prereq: git status --porcelain reports nothing)" "porcelain=[$porcelain]"
    return
  fi

  run_guard "$wt"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case06

# ---------------------------------------------------------------------------
# Case 07: rename outside plans/docs -> exit 2, stderr contains the NEW path
# ---------------------------------------------------------------------------
case07() {
  local label="07: git mv rename outside plans/docs -> exit 2, stderr contains the new path"
  local wt
  wt=$(new_parent_worktree_with_role "orchestrator")
  git -C "$wt" mv "agent-agnostic/hooks/some-file.sh" "agent-agnostic/hooks/renamed-file.sh"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/renamed-file.sh"; then
    fail "$label -> stderr contains the new path" "err=[$ERR]"
    return
  fi
  pass "$label"
}
case07

# ---------------------------------------------------------------------------
# Case 08: cwd with NO marker in its ancestry (child-worktree stand-in) ->
# exit 0. Built as a git worktree of the parent so it has its own
# ancestry chain that never crosses the parent's .artifacts/ marker.
# ---------------------------------------------------------------------------
case08() {
  local label="08: cwd with no marker in its ancestry (child worktree stand-in) -> exit 0"
  local wt child
  wt=$(new_parent_worktree)
  child="$(new_scratch)/child-wt"
  if ! git -C "$wt" worktree add -q -b "case08-child" "$child" >/dev/null 2>&1; then
    fail "$label (prereq: git worktree add)" "could not create child worktree at $child"
    return
  fi
  # The child worktree must genuinely have no marker anywhere in its own
  # ancestry up to filesystem root for this case to test what it claims.
  if [ -f "$child/.artifacts/progress-log.md" ]; then
    fail "$label (prereq: child has no marker of its own)" "unexpected marker present"
    return
  fi
  run_guard "$child"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case08

# ---------------------------------------------------------------------------
# Case 09: cwd with no git repo and no marker at all -> exit 0
# ---------------------------------------------------------------------------
case09() {
  local label="09: cwd with no git repo and no marker anywhere -> exit 0"
  local dir
  dir=$(new_scratch)
  mkdir -p "$dir/some/nested/plain/dir"
  run_guard "$dir/some/nested/plain/dir"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case09

# ---------------------------------------------------------------------------
# Case 10: missing/empty stdin -> falls back to $PWD. Two sub-cases: the
# actual process cwd has a marker (parent) or doesn't (no marker), each run
# by literally cd-ing the test process there before invoking with empty
# stdin.
# ---------------------------------------------------------------------------
case10() {
  local label_a="10a: empty stdin, \$PWD is a marked parent with a product change -> exit 2 (fallback to \$PWD)"
  local label_b="10b: empty stdin, \$PWD has no marker in its ancestry -> exit 0 (fallback to \$PWD)"
  local wt no_marker_dir prev_pwd
  wt=$(new_parent_worktree_with_role "orchestrator")
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"

  prev_pwd=$(pwd)
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  ( cd "$wt" && : | "$SCRIPT" ) >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"

  if [ "$CODE" -ne 2 ]; then
    fail "$label_a" "code=$CODE out=[$OUT] err=[$ERR]"
  elif ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label_a -> stderr names the path" "err=[$ERR]"
  else
    pass "$label_a"
  fi

  no_marker_dir=$(new_scratch)
  mkdir -p "$no_marker_dir/plain"
  out_f=$(mktemp)
  err_f=$(mktemp)
  ( cd "$no_marker_dir/plain" && : | "$SCRIPT" ) >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"

  if [ "$CODE" -ne 0 ]; then
    fail "$label_b" "code=$CODE out=[$OUT] err=[$ERR]"
  else
    pass "$label_b"
  fi
}
case10

# ---------------------------------------------------------------------------
# Case 11: multiple product changes -> exit 2, stderr names EVERY one
# ---------------------------------------------------------------------------
case11() {
  local label="11: two product changes (one modified, one untracked) -> exit 2, stderr names both"
  local wt
  wt=$(new_parent_worktree_with_role "orchestrator")
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  printf 'echo new\n' >"$wt/agent-agnostic/hooks/another-new-file.sh"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label -> stderr names the modified path" "err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/another-new-file.sh"; then
    fail "$label -> stderr names the untracked path" "err=[$ERR]"
    return
  fi
  pass "$label"
}
case11

# ---------------------------------------------------------------------------
# Case 12: Stop-shape payload (stop_hook_active field, no tool_name) with a
# marked, dirty parent still classifies correctly -> exit 2
# ---------------------------------------------------------------------------
case12() {
  local label="12: Stop-shape payload (stop_hook_active, no tool_name) -> exit 2 on a product change"
  local wt stdin_json
  wt=$(new_parent_worktree_with_role "orchestrator")
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  stdin_json=$(printf '{"cwd": "%s", "stop_hook_active": false}' "$wt")
  run_guard "$wt" "$stdin_json"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label -> stderr names the path" "err=[$ERR]"
    return
  fi
  pass "$label"
}
case12

# ---------------------------------------------------------------------------
# Case 13: unparseable stdin -> falls back to \$PWD, same as missing stdin
# ---------------------------------------------------------------------------
case13() {
  local label="13: unparseable JSON on stdin -> falls back to \$PWD (marked parent, clean -> exit 0)"
  local wt out_f err_f
  wt=$(new_parent_worktree)
  out_f=$(mktemp)
  err_f=$(mktemp)
  ( cd "$wt" && printf 'not json at all {{{' | "$SCRIPT" ) >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case13

# ---------------------------------------------------------------------------
# Case 15: role=planner -> continue (not an offender) only under plans_root;
# anything else (including docs/product) is an offender. Positive control
# (plans_root change allowed) plus negative control (product change denied).
# ---------------------------------------------------------------------------
case15() {
  local label="15: role=planner"
  local wt plans_dir plan_file
  wt=$(new_parent_worktree_with_role "planner")
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir"
  plan_file="$plans_dir/case15-plan.md"
  printf '# plan\n' >"$plan_file"
  run_guard "$wt"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> change under plans_root allowed" "code=$CODE out=[$OUT] err=[$ERR]"
  else
    pass "$label -> change under plans_root allowed"
  fi

  local wt2
  wt2=$(new_parent_worktree_with_role "planner")
  printf 'echo modified\n' >"$wt2/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt2"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> product change denied" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label -> product change denied, stderr names it"
}
case15

# ---------------------------------------------------------------------------
# Case 16: role=orchestrator -> continue only under plans_root AND basename
# matches *-review.md / sync-report.md; anything else is an offender. Two
# positive controls (one per half of the OR) plus a negative control (a
# plans_root change that doesn't match either shape).
# ---------------------------------------------------------------------------
case16() {
  local label="16: role=orchestrator"
  local wt plans_dir review_file
  wt=$(new_parent_worktree_with_role "orchestrator")
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir/case16-plan"
  printf 'keep\n' >"$plans_dir/case16-plan/.keep"
  commit_all "$wt" "seed plans dir"
  review_file="$plans_dir/case16-plan/plan-review.md"
  printf '# review\n' >"$review_file"
  run_guard "$wt"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> *-review.md under plans_root allowed" "code=$CODE out=[$OUT] err=[$ERR]"
  else
    pass "$label -> *-review.md under plans_root allowed"
  fi

  local wt2 plans_dir2 sync_file
  wt2=$(new_parent_worktree_with_role "orchestrator")
  plans_dir2=$(resolved_plans_dir "$wt2")
  mkdir -p "$plans_dir2/case16-plan"
  printf 'keep\n' >"$plans_dir2/case16-plan/.keep"
  commit_all "$wt2" "seed plans dir"
  sync_file="$plans_dir2/case16-plan/sync-report.md"
  printf '# sync\n' >"$sync_file"
  run_guard "$wt2"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> sync-report.md under plans_root allowed" "code=$CODE out=[$OUT] err=[$ERR]"
  else
    pass "$label -> sync-report.md under plans_root allowed"
  fi

  local wt3 plans_dir3 plan_file
  wt3=$(new_parent_worktree_with_role "orchestrator")
  plans_dir3=$(resolved_plans_dir "$wt3")
  mkdir -p "$plans_dir3/case16-plan"
  printf 'keep\n' >"$plans_dir3/case16-plan/.keep"
  commit_all "$wt3" "seed plans dir"
  plan_file="$plans_dir3/case16-plan/plan.md"
  printf '# plan\n' >"$plan_file"
  run_guard "$wt3"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> plan.md under plans_root (non-matching name) denied" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "case16-plan/plan.md"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label -> plan.md under plans_root denied, stderr names it"
}
case16

# ---------------------------------------------------------------------------
# Case 17: role=builder inferred structurally via find_lane_root (a lane
# child worktree, itself unmarked, sibling of a marked parent). Positive
# control (a product change in the child is allowed) plus negative control
# (a change under the CHILD's own local plans dir is denied -- this is the
# actual regression guard: it must resolve against the child's own root,
# not the parent's).
# ---------------------------------------------------------------------------
case17() {
  local label="17: role=builder via lane-root (child worktree, unmarked, sibling of a marked parent)"
  local pair parent child
  pair=$(new_lane_root_pair)
  parent="${pair% *}"
  child="${pair#* }"

  printf 'echo modified\n' >"$child/agent-agnostic/hooks/some-file.sh"
  run_guard "$child"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> product change in child allowed" "code=$CODE out=[$OUT] err=[$ERR]"
  else
    pass "$label -> product change in child allowed"
  fi

  local pair2 parent2 child2 plans_dir plan_file
  pair2=$(new_lane_root_pair)
  parent2="${pair2% *}"
  child2="${pair2#* }"
  plans_dir=$(resolved_plans_dir "$child2")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir"
  printf 'keep\n' >"$plans_dir/.keep"
  commit_all "$child2" "seed plans dir"
  plan_file="$plans_dir/case17-plan.md"
  printf '# plan\n' >"$plan_file"
  run_guard "$child2"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> change under child's own local plans-dir-shaped path denied" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "case17-plan.md"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label -> change under child's own local plans-dir-shaped path denied, stderr names it"
}
case17

# ---------------------------------------------------------------------------
# Case 18: an unrecognized agent_type resolves like an absent one (orchestrator in a
# linked run parent).
# ---------------------------------------------------------------------------
case18() {
  local label="18: role=garbage token falls back to default (absent-role) behavior"
  local wt plans_dir plan_file
  wt=$(new_parent_worktree_linked_with_role "not-a-real-role")
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  # plans_dir must already be a TRACKED, committed directory before the
  # offending file is added -- otherwise git reports the whole brand-new
  # directory as one untracked entry ("?? project-plans/") rather than the
  # individual file inside it, and a filename grep can't match (same
  # seed-then-commit shape as case14/case16/case23's plans_dir setup).
  mkdir -p "$plans_dir"
  printf 'keep\n' >"$plans_dir/.keep"
  commit_all "$wt" "seed plans dir"
  plan_file="$plans_dir/case18-plan.md"
  printf '# plan\n' >"$plan_file"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> change under plans_root (non-matching name) now denied" "code=$CODE out=[$OUT] err=[$ERR]"
  elif ! printf '%s\n' "$ERR" | grep -qF "case18-plan.md"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
  else
    pass "$label -> change under plans_root (non-matching name) now denied, stderr names it"
  fi

  local wt1b plans_dir1b review_file
  wt1b=$(new_parent_worktree_linked_with_role "not-a-real-role")
  plans_dir1b=$(resolved_plans_dir "$wt1b")
  if [ -z "$plans_dir1b" ]; then
    fail "$label (positive-control prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir1b"
  printf 'keep\n' >"$plans_dir1b/.keep"
  commit_all "$wt1b" "seed plans dir"
  review_file="$plans_dir1b/case18-plan-review.md"
  printf '# review\n' >"$review_file"
  run_guard "$wt1b"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> positive control: *-review.md under plans_root allowed" "code=$CODE out=[$OUT] err=[$ERR]"
  else
    pass "$label -> positive control: *-review.md under plans_root allowed"
  fi

  local wt2
  wt2=$(new_parent_worktree_linked_with_role "not-a-real-role")
  printf 'echo modified\n' >"$wt2/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt2"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> product change denied (same as default fallback)" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label -> product change denied (same as default fallback), stderr names it"
}
case18

# ---------------------------------------------------------------------------
# Case 19 (2.3's own required test): the shared helper function bodies
# (find_parent_worktree, find_lane_root, resolve_role, resolve_root_dir)
# must be byte-identical between scope-writes.sh and parent-tree-guard.sh
# per the Shared design section's duplication discipline. Extract each via
# sed, assert every extract is non-empty (positive control -- an empty
# extract from a botched sed range is a false "identical", not a real one),
# then diff the two files' extracts per function.
#
# Documented placement choice: this case lives here in
# parent-tree-guard.test.sh rather than scope-writes.test.sh (the contract
# leaves the choice to the tester).
# ---------------------------------------------------------------------------
case19() {
  local label="19: shared helper function bodies are byte-identical between scope-writes.sh and parent-tree-guard.sh"
  local scope_writes="$REPO_ROOT/agent-agnostic/hooks/scope-writes.sh"
  local fn a b

  if [ ! -f "$scope_writes" ]; then
    fail "$label (prereq: scope-writes.sh exists)" "not found at $scope_writes"
    return
  fi

  for fn in find_parent_worktree find_lane_root resolve_role resolve_root_dir; do
    a=$(sed -n "/^${fn}()/,/^}/p" "$scope_writes")
    b=$(sed -n "/^${fn}()/,/^}/p" "$SCRIPT")

    if [ -z "$a" ]; then
      fail "$label -> $fn extracted non-empty from scope-writes.sh" "empty extract (bad sed range, or function missing/renamed)"
      continue
    fi
    if [ -z "$b" ]; then
      fail "$label -> $fn extracted non-empty from parent-tree-guard.sh" "empty extract (bad sed range, or function missing/renamed)"
      continue
    fi

    if ! diff <(printf '%s\n' "$a") <(printf '%s\n' "$b") >/dev/null 2>&1; then
      fail "$label -> $fn byte-identical between both files" "extracts differ: scope-writes.sh=[$a] parent-tree-guard.sh=[$b]"
      continue
    fi
    pass "$label -> $fn: both extracts non-empty and byte-identical"
  done
}
case19

# Case 20: agent_type=builder in a linked run PARENT (not a lane root) -- a
# product change is an offender.
case20() {
  local label="20: agent_type=builder, linked run parent -- product change is an offender"
  local wt
  wt=$(new_parent_worktree_linked_with_role "builder")
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if [ -z "$ERR" ]; then
    fail "$label -> stderr is non-empty" "err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "some-file.sh"; then
    fail "$label -> stderr names the path" "err=[$ERR]"
    return
  fi
  pass "$label"
}
case20

case21() {
  local label="21: linked run parent, orchestrator, git status clean -> exit 0"
  local wt porcelain
  wt=$(new_parent_worktree_linked_with_role "orchestrator")
  porcelain=$(git -C "$wt" status --porcelain)
  if [ -n "$porcelain" ]; then
    fail "$label (prereq: git status --porcelain reports nothing)" "porcelain=[$porcelain]"
    return
  fi
  run_guard "$wt"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case21

# ---------------------------------------------------------------------------
# Case 22: a stale file claiming `builder` in a linked run parent grants nothing --
# plans-root and docs-root changes are offenders, stderr names the path.
case22() {
  local label="22: stale builder file, linked worktree parent -- plans-root AND docs-root changes now offenders"

  local wt plans_dir plan_file
  wt=$(new_parent_worktree_linked_with_role "orchestrator")
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir"
  plan_file="$plans_dir/case22-plan.md"
  printf '# plan\n' >"$plan_file"
  printf 'builder' >"$wt/.artifacts/dae-role"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> plans-root change flagged as offender" "code=$CODE out=[$OUT] err=[$ERR]"
  elif [ -z "$ERR" ]; then
    fail "$label -> stderr is non-empty" "err=[$ERR]"
  elif ! printf '%s\n' "$ERR" | grep -qF "case22-plan.md"; then
    fail "$label -> stderr names the plans path" "err=[$ERR]"
  else
    pass "$label -> plans-root change flagged as offender, on-topic stderr"
  fi

  local wt2 docs_dir doc_file
  wt2=$(new_parent_worktree_linked_with_role "orchestrator")
  docs_dir=$(resolved_docs_dir "$wt2")
  if [ -z "$docs_dir" ]; then
    fail "$label (prereq: resolve docs dir)" "resolve-config.sh could not resolve CLAUDE_DOCS_DIR"
    return
  fi
  mkdir -p "$docs_dir"
  doc_file="$docs_dir/case22-topic.md"
  printf '# doc\n' >"$doc_file"
  printf 'builder' >"$wt2/.artifacts/dae-role"
  run_guard "$wt2"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> docs-root change flagged as offender" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if [ -z "$ERR" ]; then
    fail "$label -> stderr is non-empty" "err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "case22-topic.md"; then
    fail "$label -> stderr names the docs path" "err=[$ERR]"
    return
  fi
  pass "$label -> docs-root change flagged as offender, on-topic stderr"
}
case22

# ---------------------------------------------------------------------------
# Case 23: same shape as case22, but the marker is forged to a plain garbage
# token ("xyz-garbage") instead of "builder" -- garbage must not behave any
# differently from a rejected `builder` claim. Plans-root AND docs-root
# changes both flagged as offenders.
# ---------------------------------------------------------------------------
case23() {
  local label="23: forged garbage role, linked worktree parent -- plans-root AND docs-root changes now offenders"

  # plans_dir/docs_dir must already be a TRACKED, committed directory before
  # the actual test file is added -- otherwise git reports the whole
  # brand-new directory as one untracked entry ("?? project-plans/") rather
  # than the individual file inside it, and a filename grep can't match.
  # Same seed-then-commit shape as case14/case16's plans_dir setup.
  local wt plans_dir plan_file
  wt=$(new_parent_worktree_linked_with_role "orchestrator")
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir"
  printf 'keep\n' >"$plans_dir/.keep"
  commit_all "$wt" "seed plans dir"
  plan_file="$plans_dir/case23-plan.md"
  printf '# plan\n' >"$plan_file"
  printf 'xyz-garbage' >"$wt/.artifacts/dae-role"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> plans-root change flagged as offender" "code=$CODE out=[$OUT] err=[$ERR]"
  elif ! printf '%s\n' "$ERR" | grep -qF "case23-plan.md"; then
    fail "$label -> stderr names the plans-root offending path" "err=[$ERR]"
  else
    pass "$label -> plans-root change flagged as offender, stderr names it"
  fi

  local wt2 docs_dir doc_file
  wt2=$(new_parent_worktree_linked_with_role "orchestrator")
  docs_dir=$(resolved_docs_dir "$wt2")
  if [ -z "$docs_dir" ]; then
    fail "$label (prereq: resolve docs dir)" "resolve-config.sh could not resolve CLAUDE_DOCS_DIR"
    return
  fi
  mkdir -p "$docs_dir"
  printf 'keep\n' >"$docs_dir/.keep"
  commit_all "$wt2" "seed docs dir"
  doc_file="$docs_dir/case23-topic.md"
  printf '# doc\n' >"$doc_file"
  printf 'xyz-garbage' >"$wt2/.artifacts/dae-role"
  run_guard "$wt2"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> docs-root change flagged as offender" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "case23-topic.md"; then
    fail "$label -> stderr names the docs-root offending path" "err=[$ERR]"
    return
  fi
  pass "$label -> docs-root change flagged as offender, stderr names it"
}
case23

# ---------------------------------------------------------------------------
# Case 24: positive control for the Packet C fix -- a GENUINE `planner`
# token in a linked-worktree parent (same topology as case22/case23), a
# change under the plans root is still clean (exit 0). Proves the plans root
# really is still reachable for a REAL planner -- only the forged/garbage
# path into it is now closed.
# ---------------------------------------------------------------------------
case24() {
  local label="24: genuine planner role, linked worktree parent -- plans-root change still clean (positive control)"
  local wt plans_dir plan_file
  wt=$(new_parent_worktree_linked_with_role "planner")
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir"
  plan_file="$plans_dir/case24-plan.md"
  printf '# plan\n' >"$plan_file"
  run_guard "$wt"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case24

# ---------------------------------------------------------------------------
# Case 25: a main-checkout marked parent is `scratch` -- clean only under
# <marked>/.artifacts; a change outside it is an offender naming the path.
# ---------------------------------------------------------------------------
case25() {
  local label="25: Packet E/G -- main-checkout marked parent (scratch) -- clean only under .artifacts, offender outside it"
  local wt report_file
  wt=$(new_parent_worktree)
  mkdir -p "$wt/.artifacts/reports/case25-slug"
  report_file="$wt/.artifacts/reports/case25-slug/report.md"
  printf '# report\n' >"$report_file"
  run_guard "$wt"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> change under .artifacts/reports/<slug>/report.md clean" "code=$CODE out=[$OUT] err=[$ERR]"
  else
    pass "$label -> change under .artifacts/reports/<slug>/report.md clean"
  fi

  local wt2
  wt2=$(new_parent_worktree)
  printf 'echo modified\n' >"$wt2/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt2"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> change outside .artifacts now an offender" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label -> change outside .artifacts now an offender, stderr names it"
}
case25

# ---------------------------------------------------------------------------
# Case 26 (Packet E forgery reproduction -- the case the coordinator called
# "the one that matters most"): a REAL LINKED WORKTREE parent, role seeded
# legitimately as `orchestrator`, then the marker overwritten via a bare
# `printf 'scratch'` write (no hook -- git status of the marker itself stays
# invisible since .artifacts/ is gitignored in every fixture this file
# builds). `scratch` is a computed value, NEVER read from the file --
# writing the literal string `scratch` must land in the exact same
# unresolved bucket as any other garbage token and be re-derived from the
# marked root's actual git topology (main_checkout=0 in a linked worktree ->
# orchestrator, unchanged by Packet E). A genuine product-file change is
# then made (so there's something for the offender scan to classify) --
# assert it is STILL an offender (exit 2). Note: raw_role here is the
# literal string "scratch", not "builder", so the A2 tamper check's own
# trigger (raw_role == "builder" && role != "builder") does NOT fire; the
# denial must come from the ordinary git-status offender scan classifying
# the product file under orchestrator's resolved role, so stderr is asserted
# to name the specific offending path (same shape as case23's garbage-token
# case, not case20/22's on-topic-only assertion for an actual "builder"
# forgery).
# ---------------------------------------------------------------------------
case26() {
  local label="26: Packet E forgery reproduction (matters most) -- linked worktree parent, orchestrator forged to literal 'scratch', product change made -> STILL an offender"
  local wt
  wt=$(new_parent_worktree_linked_with_role "orchestrator")
  printf 'scratch' >"$wt/.artifacts/dae-role"
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label"
}
case26

# Case 27: agent_type is checked before resolve_role ever reads a marker file.
case27() {
  local label="27: agent_type=documenter, modified file under resolved docs dir -> exit 0"
  local wt docs_dir doc_file stdin_json
  wt=$(new_parent_worktree)
  docs_dir=$(resolved_docs_dir "$wt")
  if [ -z "$docs_dir" ]; then
    fail "$label (prereq: resolve docs dir)" "resolve-config.sh could not resolve CLAUDE_DOCS_DIR"
    return
  fi
  mkdir -p "$docs_dir"
  doc_file="$docs_dir/case27-doc.md"
  printf '# doc\n' >"$doc_file"
  commit_all "$wt" "add doc file under docs dir"
  printf '# doc v2\n' >"$doc_file"
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash", "agent_type": "documenter"}' "$wt")
  run_guard "$wt" "$stdin_json"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "docs_dir=[$docs_dir] code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case27

case28() {
  local label="28: agent_type=documenter, change outside docs root and not plan.md -> exit 2"
  local wt target stdin_json
  wt=$(new_parent_worktree)
  target="$wt/agent-agnostic/hooks/some-file.sh"
  printf 'echo modified\n' >"$target"
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash", "agent_type": "documenter"}' "$wt")
  run_guard "$wt" "$stdin_json"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    fail "$label -> stderr names the offending path" "err=[$ERR]"
    return
  fi
  pass "$label"
}
case28

case29() {
  local label="29: agent_type=documenter, change to <plan-dir>/plan.md under resolved plans root -> exit 0"
  local wt plans_dir plan_file stdin_json
  wt=$(new_parent_worktree)
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir/case29-plan-09-02-26"
  plan_file="$plans_dir/case29-plan-09-02-26/plan.md"
  printf '# plan\n' >"$plan_file"
  commit_all "$wt" "add case29 plan.md baseline"
  printf '# plan v2\n' >"$plan_file"
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash", "agent_type": "documenter"}' "$wt")
  run_guard "$wt" "$stdin_json"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "plans_dir=[$plans_dir] code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case29

# Case 30: symlink outside docs root whose target resolves under it -- the
# doc-format README-mirror case, left untracked so porcelain reports it.
case30() {
  local label="30: agent_type=documenter, symlink outside docs root whose target resolves under docs root -> exit 0"
  local wt docs_dir target_file link_path stdin_json
  wt=$(new_parent_worktree)
  docs_dir=$(resolved_docs_dir "$wt")
  if [ -z "$docs_dir" ]; then
    fail "$label (prereq: resolve docs dir)" "resolve-config.sh could not resolve CLAUDE_DOCS_DIR"
    return
  fi
  mkdir -p "$docs_dir"
  target_file="$docs_dir/case30-target.md"
  printf '# target\n' >"$target_file"
  link_path="$wt/docs-mirror.md"
  ln -s "$target_file" "$link_path"
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash", "agent_type": "documenter"}' "$wt")
  run_guard "$wt" "$stdin_json"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "link_path=[$link_path] target_file=[$target_file] code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case30

case31() {
  local label="31: positive control -- same docs-root change as case27 WITHOUT agent_type (role defaults to orchestrator) -> exit 2"
  local wt docs_dir doc_file
  wt=$(new_parent_worktree_with_role "orchestrator")
  docs_dir=$(resolved_docs_dir "$wt")
  if [ -z "$docs_dir" ]; then
    fail "$label (prereq: resolve docs dir)" "resolve-config.sh could not resolve CLAUDE_DOCS_DIR"
    return
  fi
  mkdir -p "$docs_dir"
  doc_file="$docs_dir/case31-doc.md"
  printf '# doc\n' >"$doc_file"
  commit_all "$wt" "add doc file under docs dir"
  printf '# doc v2\n' >"$doc_file"
  run_guard "$wt"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "docs_dir=[$docs_dir] code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case31

case32() {
  local label="32: planner's proposal, seen under planner, is not re-judged after the flip to orchestrator -> exit 0"
  local wt plans
  wt=$(new_parent_worktree_with_role planner)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/proposals"
  printf '# proposal\n' >"$plans/proposals/p-01-02-26.md"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (planner)" "code=$CODE err=[$ERR]"; return; }
  set_agent_type "$wt" orchestrator
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  printf '# proposal, edited by the orchestrator\n' >"$plans/proposals/p-01-02-26.md"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (later orchestrator edit must deny)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case32

case34() {
  local label="34: a gate report written under the orchestrator is not re-judged under the documenter -> exit 0"
  local wt plans stdin_json
  wt=$(new_parent_worktree_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/x-01-02-26"
  printf 'verdict: ready\n' >"$plans/x-01-02-26/code-review.md"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (orchestrator)" "code=$CODE err=[$ERR]"; return; }
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash", "agent_type": "documenter"}' "$wt")
  run_guard "$wt" "$stdin_json"
  [ "$CODE" -eq 0 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case34

case35() {
  local label="35: positive control -- an unrecorded plans-dir write under the orchestrator still denies"
  local wt plans
  wt=$(new_parent_worktree_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/x-01-02-26"
  printf '# plan\n' >"$plans/x-01-02-26/plan.md"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case35

case36() {
  local label="36: promote of the planner's proposal passes; a later orchestrator edit of the promoted plan denies and the deny sticks across a flip back to planner, naming plans-ledger"
  local wt plans
  wt=$(new_parent_worktree_linked_with_role planner)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/proposals"
  printf '# plan\n' >"$plans/proposals/x-01-02-26.md"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (planner write)" "code=$CODE err=[$ERR]"; return; }
  set_agent_type "$wt" orchestrator
  "$REPO_ROOT/agent-agnostic/hooks/plan-lifecycle.sh" promote "$plans/proposals/x-01-02-26.md" --root "$wt" >/dev/null 2>&1
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (orchestrator promote)" "code=$CODE err=[$ERR]"; return; }
  printf '# plan, edited by the orchestrator\n' >"$plans/x-01-02-26/plan.md"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (orchestrator edit of promoted plan)" "code=$CODE err=[$ERR]"; return; }
  set_agent_type "$wt" planner
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (planner re-run)" "code=$CODE err=[$ERR]"; return; }
  case "$ERR" in
    *plans-ledger*) ;;
    *) fail "$label" "stderr lacks plans-ledger: [$ERR]"; return ;;
  esac
  case "$ERR" in
    *"the planner writes only the plans dir"*) fail "$label" "planner trailer printed: [$ERR]"; return ;;
  esac
  pass "$label"
}
case36

case37() {
  local label="37: control -- a fresh orchestrator product write denies with the orchestrator trailer and no plans-ledger text"
  local wt
  wt=$(new_parent_worktree_with_role orchestrator)
  printf 'echo changed\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  case "$ERR" in
    *"the orchestrator writes only this run's own gate reports"*) ;;
    *) fail "$label" "orchestrator trailer missing: [$ERR]"; return ;;
  esac
  case "$ERR" in
    *plans-ledger*) fail "$label" "unexpected plans-ledger: [$ERR]"; return ;;
  esac
  pass "$label"
}
case37

hash_of() { sha256sum "$1" | cut -d' ' -f1; }
abspath() { realpath -m "$1"; }
ledger_of() { printf '%s' "$1/.artifacts/plans-ledger"; }
ledger_has() { grep -qxF -- "$2" "$(ledger_of "$1")" 2>/dev/null; }
ledger_has_link_ok() {
  awk -v p="$2" '$1=="ok" && $3==p && $2 ~ /^link:[0-9a-f]+$/ && length($2)==69 {f=1} END {exit !f}' "$(ledger_of "$1")" 2>/dev/null
}
write_payload() {
  local cwd="$1" agent="$2" file="$3" ident=""
  [ -n "$agent" ] && ident=$(printf '"agent_type":"%s","agent_id":"a1",' "$agent")
  printf '{"cwd":"%s","tool_name":"Write",%s"tool_input":{"file_path":"%s"}}' "$cwd" "$ident" "$file"
}
bash_payload() {
  local cwd="$1" agent="${2-}" ident=""
  [ -n "$agent" ] && ident=$(printf ',"agent_type":"%s"' "$agent")
  printf '{"cwd":"%s","tool_name":"Bash"%s}' "$cwd" "$ident"
}

case38() {
  local label="38: tracked move of a planner-credited proposal into its plan dir passes under the orchestrator"
  local wt plans
  wt=$(new_parent_worktree_linked_with_role planner)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/proposals"
  printf '# plan\n' >"$plans/proposals/x-01-02-26.md"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (planner write)" "code=$CODE err=[$ERR]"; return; }
  commit_all "$wt" "commit proposal"
  set_agent_type "$wt" orchestrator
  "$REPO_ROOT/agent-agnostic/hooks/plan-lifecycle.sh" promote "$plans/proposals/x-01-02-26.md" --root "$wt" >/dev/null 2>&1
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case38

case39() {
  local label="39: untracked move of a planner-credited proposal into its plan dir passes under the orchestrator"
  local wt plans
  wt=$(new_parent_worktree_linked_with_role planner)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/proposals"
  printf '# plan\n' >"$plans/proposals/x-01-02-26.md"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (planner write)" "code=$CODE err=[$ERR]"; return; }
  set_agent_type "$wt" orchestrator
  mkdir -p "$plans/x-01-02-26"
  mv "$plans/proposals/x-01-02-26.md" "$plans/x-01-02-26/plan.md"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case39

case40() {
  local label="40: orchestrator review file passes without a src line, but a cp of it to plan.md denies (shell path)"
  local wt plans review hash
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/x-01-02-26"
  review=$(abspath "$plans/x-01-02-26/foo-review.md")
  printf 'verdict: ready\n' >"$review"
  hash=$(hash_of "$review")
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (review file)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "ok $hash $review" || { fail "$label" "ledger lacks ok line for review file"; return; }
  if grep -q '^src ' "$(ledger_of "$wt")" 2>/dev/null; then
    fail "$label" "orchestrator content got a src line"
    return
  fi
  cp "$review" "$plans/x-01-02-26/plan.md"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (cp to plan.md)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case40

case41() {
  local label="41: orchestrator review file credited by a Write payload, then cp to plan.md denies (credit path)"
  local wt plans review other
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  other=$(new_scratch)
  mkdir -p "$plans/x-01-02-26"
  review=$(abspath "$plans/x-01-02-26/foo-review.md")
  printf 'verdict: ready\n' >"$review"
  run_guard "$wt" "$(write_payload "$other" "" "$review")"
  [ "$CODE" -eq 0 ] || { fail "$label (write payload)" "code=$CODE err=[$ERR]"; return; }
  cp "$review" "$plans/x-01-02-26/plan.md"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label (cp to plan.md)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case41

case42() {
  local label="42: documenter-written plan.md is inheritable: recorded ok+src, and an orchestrator cp of it to another plan passes"
  local wt plans src other hash
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  other=$(new_scratch)
  mkdir -p "$plans/s1-01-02-26" "$plans/s2-01-02-26"
  src=$(abspath "$plans/s1-01-02-26/plan.md")
  printf '# shared content\n' >"$src"
  hash=$(hash_of "$src")
  run_guard "$wt" "$(write_payload "$other" documenter "$src")"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter write)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "ok $hash $src" || { fail "$label" "ledger lacks ok line"; return; }
  ledger_has "$wt" "src $hash $src" || { fail "$label" "ledger lacks src line"; return; }
  cp "$src" "$plans/s2-01-02-26/plan.md"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 0 ] || { fail "$label (orchestrator cp)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case42

case43() {
  local label="43: fresh orchestrator plans file with no ok line denies, also when the ledger holds an ok for other content at that path"
  local wt plans plan
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/x-01-02-26"
  plan=$(abspath "$plans/x-01-02-26/plan.md")
  printf '# fresh\n' >"$plan"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label (fresh)" "code=$CODE err=[$ERR]"; return; }

  local wt2 plans2 plan2 otherhash
  wt2=$(new_parent_worktree_linked_with_role orchestrator)
  plans2=$(resolved_plans_dir "$wt2")
  mkdir -p "$plans2/x-01-02-26"
  plan2=$(abspath "$plans2/x-01-02-26/plan.md")
  printf '# fresh\n' >"$plan2"
  otherhash=$(printf 'other content\n' | sha256sum | cut -d' ' -f1)
  printf 'ok %s %s\n' "$otherhash" "$plan2" >"$(ledger_of "$wt2")"
  run_guard "$wt2" "$(bash_payload "$wt2")"
  [ "$CODE" -eq 2 ] || { fail "$label (stale ok for other content)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case43

case44() {
  local label="44: a src line for a docs file never clears a plans file with the same bytes"
  local wt plans docs docfile hash
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  docs=$(resolved_docs_dir "$wt")
  mkdir -p "$docs" "$plans/x-01-02-26"
  docfile=$(abspath "$docs/f.md")
  printf '# same bytes\n' >"$docfile"
  commit_all "$wt" "docs file"
  hash=$(hash_of "$docfile")
  printf 'src %s %s\n' "$hash" "$docfile" >"$(ledger_of "$wt")"
  printf '# same bytes\n' >"$plans/x-01-02-26/plan.md"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case44

case45() {
  local label="45: an ok absent line for one plans path does not clear the deletion of another tracked plans file"
  local wt plans
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/b-01-02-26"
  printf '# b\n' >"$plans/b-01-02-26/plan.md"
  commit_all "$wt" "plan b"
  printf 'ok absent %s\n' "$(abspath "$plans/a-01-02-26/plan.md")" >"$(ledger_of "$wt")"
  rm "$plans/b-01-02-26/plan.md"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case45

case46() {
  local label="46: documenter Write credit for a docs file lets a later orchestrator pass through"
  local wt docs docfile other
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  other=$(new_scratch)
  mkdir -p "$docs"
  docfile=$(abspath "$docs/topic.md")
  printf '# topic\n' >"$docfile"
  run_guard "$wt" "$(write_payload "$other" documenter "$docfile")"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter write)" "code=$CODE err=[$ERR]"; return; }
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 0 ] || { fail "$label (orchestrator pass)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case46

case47() {
  local label="47: documenter's symlink to a credited docs file is credited by link text and passes under the orchestrator"
  local wt docs docfile other
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  other=$(new_scratch)
  mkdir -p "$docs/apps/x" "$wt/apps/x"
  printf 'keep\n' >"$wt/apps/x/.keep"
  docfile=$(abspath "$docs/apps/x/README.md")
  printf '# x\n' >"$docfile"
  run_guard "$wt" "$(write_payload "$other" documenter "$docfile")"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter write)" "code=$CODE err=[$ERR]"; return; }
  commit_all "$wt" "docs and apps/x"
  ln -s ../../docs/apps/x/README.md "$wt/apps/x/README.md"
  run_guard "$wt" "$(bash_payload "$wt" documenter)"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter pass)" "code=$CODE err=[$ERR]"; return; }
  ledger_has_link_ok "$wt" "$docfile" || { fail "$label" "ledger lacks ok link:<hash> line for $docfile: $(cat "$(ledger_of "$wt")" 2>/dev/null)"; return; }
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 0 ] || { fail "$label (orchestrator pass)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case47

case48() {
  local label="48: docs credit is per content: an orchestrator edit of a credited docs file denies"
  local wt docs docfile other
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  other=$(new_scratch)
  mkdir -p "$docs"
  docfile=$(abspath "$docs/topic.md")
  printf '# topic\n' >"$docfile"
  run_guard "$wt" "$(write_payload "$other" documenter "$docfile")"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter write)" "code=$CODE err=[$ERR]"; return; }
  printf '# topic, orchestrator edit\n' >"$docfile"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case48

case49() {
  local label="49: fresh orchestrator docs file denies and stderr names it"
  local wt docs
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  mkdir -p "$docs"
  printf '# fresh\n' >"$docs/case49-topic.md"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  case "$ERR" in
    *case49-topic.md*) ;;
    *) fail "$label" "stderr lacks docs path: [$ERR]"; return ;;
  esac
  pass "$label"
}
case49

case50() {
  local label="50: a Write payload from a non-crediting agent_type records no ok and the docs file still denies"
  local wt docs docfile other
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  other=$(new_scratch)
  mkdir -p "$docs"
  docfile=$(abspath "$docs/topic.md")
  printf '# topic\n' >"$docfile"
  run_guard "$wt" "$(write_payload "$other" coder "$docfile")"
  [ "$CODE" -eq 0 ] || { fail "$label (coder write)" "code=$CODE err=[$ERR]"; return; }
  if grep -qF " $docfile" "$(ledger_of "$wt")" 2>/dev/null; then
    fail "$label" "ledger holds an entry for the coder-written docs file"
    return
  fi
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label (next bash)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case50

case51() {
  local label="51: a Write payload whose target has no marker in its ancestry exits 0 and creates no plans-ledger"
  local dir
  dir=$(new_scratch)
  printf 'x\n' >"$dir/file.md"
  run_guard "$dir" "$(write_payload "$dir" documenter "$dir/file.md")"
  [ "$CODE" -eq 0 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  if [ -n "$(find "$dir" -name plans-ledger 2>/dev/null)" ]; then
    fail "$label" "plans-ledger created under $dir"
    return
  fi
  pass "$label"
}
case51

case52() {
  local label="52: documenter deletion of a tracked docs file records ok absent and passes under the orchestrator"
  local wt docs old
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  mkdir -p "$docs"
  printf '# old\n' >"$docs/old.md"
  commit_all "$wt" "docs old"
  old=$(abspath "$docs/old.md")
  git -C "$wt" rm -q "docs/old.md"
  run_guard "$wt" "$(bash_payload "$wt" documenter)"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter pass)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "ok absent $old" || { fail "$label" "ledger lacks ok absent line: $(cat "$(ledger_of "$wt")" 2>/dev/null)"; return; }
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 0 ] || { fail "$label (orchestrator pass)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case52

case53() {
  local label="53: an ok absent for one docs file does not clear the orchestrator's deletion of a different one"
  local wt docs
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  mkdir -p "$docs"
  printf '# old\n' >"$docs/old.md"
  printf '# other\n' >"$docs/other.md"
  commit_all "$wt" "docs"
  printf 'ok absent %s\n' "$(abspath "$docs/old.md")" >"$(ledger_of "$wt")"
  git -C "$wt" rm -q "docs/other.md"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case53

case54() {
  local label="54: orchestrator deletion of a tracked docs file denies"
  local wt docs
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  mkdir -p "$docs"
  printf '# old\n' >"$docs/old.md"
  commit_all "$wt" "docs"
  git -C "$wt" rm -q "docs/old.md"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case54

case55() {
  local label="55: documenter's untracked directory symlink into docs is credited by link text (not absent) and passes under the orchestrator"
  local wt docs target
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  mkdir -p "$docs/apps/x" "$wt/apps/x"
  printf '# x\n' >"$docs/apps/x/README.md"
  printf 'keep\n' >"$wt/apps/x/.keep"
  commit_all "$wt" "docs and apps/x"
  target=$(abspath "$docs/apps/x")
  ln -s ../../docs/apps/x "$wt/apps/x/docs"
  run_guard "$wt" "$(bash_payload "$wt" documenter)"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter pass)" "code=$CODE err=[$ERR]"; return; }
  ledger_has_link_ok "$wt" "$target" || { fail "$label" "ledger lacks ok link:<hash> line for $target: $(cat "$(ledger_of "$wt")" 2>/dev/null)"; return; }
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 0 ] || { fail "$label (orchestrator pass)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case55

case56() {
  local label="56: control -- an orchestrator directory symlink into docs with different link text than the credited one denies"
  local wt docs
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  mkdir -p "$docs/apps/x" "$docs/apps/y" "$wt/apps/x" "$wt/apps/y"
  printf '# x\n' >"$docs/apps/x/README.md"
  printf '# y\n' >"$docs/apps/y/README.md"
  printf 'keep\n' >"$wt/apps/x/.keep"
  printf 'keep\n' >"$wt/apps/y/.keep"
  commit_all "$wt" "docs and apps"
  ln -s ../../docs/apps/x "$wt/apps/x/docs"
  run_guard "$wt" "$(bash_payload "$wt" documenter)"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter pass)" "code=$CODE err=[$ERR]"; return; }
  ln -s ../../docs/apps/y "$wt/apps/y/docs"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case56

case57() {
  local label="57: deny is recorded first -- a documenter pass over an orchestrator-denied plan still denies and adds no src line"
  local wt plans plan hash
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/z-01-02-26"
  plan=$(abspath "$plans/z-01-02-26/plan.md")
  printf '# z\n' >"$plan"
  hash=$(hash_of "$plan")
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label (orchestrator)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "deny $hash $plan" || { fail "$label" "ledger lacks deny line"; return; }
  run_guard "$wt" "$(bash_payload "$wt" documenter)"
  [ "$CODE" -eq 2 ] || { fail "$label (documenter)" "code=$CODE err=[$ERR]"; return; }
  if grep -q "^src $hash " "$(ledger_of "$wt")" 2>/dev/null; then
    fail "$label" "denied content gained a src line"
    return
  fi
  pass "$label"
}
case57

case58() {
  local label="58: documenter deletion supersedes a prior deny absent on the same restored-then-removed docs file"
  local wt docs path
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  docs=$(resolved_docs_dir "$wt")
  mkdir -p "$docs"
  printf '# e\n' >"$docs/e.md"
  commit_all "$wt" "docs e"
  path=$(abspath "$docs/e.md")
  git -C "$wt" rm -q "docs/e.md"
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 2 ] || { fail "$label (orchestrator rm)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "deny absent $path" || { fail "$label" "ledger lacks deny absent line"; return; }
  git -C "$wt" checkout -q HEAD -- "docs/e.md"
  git -C "$wt" rm -q "docs/e.md"
  run_guard "$wt" "$(bash_payload "$wt" documenter)"
  [ "$CODE" -eq 0 ] || { fail "$label (documenter rm)" "code=$CODE err=[$ERR]"; return; }
  run_guard "$wt" "$(bash_payload "$wt")"
  [ "$CODE" -eq 0 ] || { fail "$label (orchestrator pass)" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case58

case59() {
  local label="59: agent_type=documenter, change to <plan-dir>/spec.md under resolved plans root -> exit 0"
  local wt plans_dir spec_file stdin_json
  wt=$(new_parent_worktree)
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir/case59-plan-09-02-26"
  spec_file="$plans_dir/case59-plan-09-02-26/spec.md"
  printf '# spec\n' >"$spec_file"
  commit_all "$wt" "add case59 spec.md baseline"
  printf '# spec v2\n' >"$spec_file"
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash", "agent_type": "documenter"}' "$wt")
  run_guard "$wt" "$stdin_json"
  if [ "$CODE" -ne 0 ]; then
    fail "$label" "plans_dir=[$plans_dir] code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case59

case60() {
  local label="60: orchestrator-role worktree, change to <plan-dir>/spec.md under plans root -> exit 2"
  local wt plans_dir spec_file stdin_json
  wt=$(new_parent_worktree_with_role "orchestrator")
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir/case60-plan-09-02-26"
  spec_file="$plans_dir/case60-plan-09-02-26/spec.md"
  printf '# spec\n' >"$spec_file"
  commit_all "$wt" "add case60 spec.md baseline"
  printf '# spec v2\n' >"$spec_file"
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash"}' "$wt")
  run_guard "$wt" "$stdin_json"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "plans_dir=[$plans_dir] code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case60

case61() {
  local label="61: agent_type=documenter, change to <plan-dir>/notes.md under plans root stays denied -> exit 2"
  local wt plans_dir f stdin_json
  wt=$(new_parent_worktree)
  plans_dir=$(resolved_plans_dir "$wt")
  if [ -z "$plans_dir" ]; then
    fail "$label (prereq: resolve plans dir)" "resolve-config.sh could not resolve CLAUDE_PROJECT_PLANS_DIR"
    return
  fi
  mkdir -p "$plans_dir/case61-plan-09-02-26"
  f="$plans_dir/case61-plan-09-02-26/notes.md"
  printf '# n\n' >"$f"
  commit_all "$wt" "add case61 notes.md baseline"
  printf '# n v2\n' >"$f"
  stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash", "agent_type": "documenter"}' "$wt")
  run_guard "$wt" "$stdin_json"
  if [ "$CODE" -ne 2 ]; then
    fail "$label" "plans_dir=[$plans_dir] code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label"
}
case61

role_expect() {
  local role="$1" root="$2" kind="$3"
  case "$root" in
    parent)
      case "$role" in
        planner) [ "$kind" = plans ] && { echo 0; return; } ;;
        documenter) [ "$kind" = docs ] && { echo 0; return; } ;;
      esac
      echo 2 ;;
    main)
      case "$role" in
        documenter) [ "$kind" = docs ] && { echo 0; return; } ;;
      esac
      echo 2 ;;
    child)
      case "$role" in
        builder|coder|contract-tester|none|unknown) [ "$kind" = product ] && { echo 0; return; } ;;
      esac
      echo 2 ;;
  esac
}

dirty_for() {
  local root_dir="$1" kind="$2" dir
  case "$kind" in
    product) printf 'echo modified\n' >"$root_dir/agent-agnostic/hooks/some-file.sh" ;;
    plans) dir=$(resolved_plans_dir "$root_dir") ;;
    docs) dir=$(resolved_docs_dir "$root_dir") ;;
  esac
  if [ "$kind" != product ]; then
    mkdir -p "$dir"
    printf 'keep\n' >"$dir/.keep"
    commit_all "$root_dir" "seed $kind dir"
    printf '# n\n' >"$dir/notes.md"
  fi
}

case62() {
  local role root kind want agent root_dir pair stdin_json bad=0 n=0
  for role in planner builder coder contract-tester documenter committee none unknown; do
    for root in parent child main; do
      for kind in product plans docs; do
        case "$root" in
          parent) root_dir=$(new_parent_worktree_linked_with_role orchestrator) ;;
          child) pair=$(new_lane_root_pair); root_dir="${pair#* }" ;;
          main) root_dir=$(new_parent_worktree) ;;
        esac
        dirty_for "$root_dir" "$kind"
        agent="$role"
        [ "$role" = none ] && agent=""
        [ "$role" = unknown ] && agent="no-such-agent-type"
        if [ -n "$agent" ]; then
          stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash", "agent_type": "%s"}' "$root_dir" "$agent")
        else
          stdin_json=$(printf '{"cwd": "%s", "tool_name": "Bash"}' "$root_dir")
        fi
        want=$(role_expect "$role" "$root" "$kind")
        case "$root:$role" in
          child:planner|child:documenter|child:committee) [ "$kind" = product ] || continue; want=0 ;;
        esac
        n=$((n + 1))
        run_guard "$root_dir" "$stdin_json"
        if [ "$CODE" -ne "$want" ]; then
          fail "62: role=$role root=$root kind=$kind" "want=$want code=$CODE err=[$ERR]"
          bad=1
        fi
      done
    done
  done
  [ "$n" -gt 40 ] || { fail "62: matrix ran enough cells" "n=$n"; return; }
  [ "$bad" -eq 0 ] && pass "62: agent_type x root x path matrix ($n cells)"
}
case62

case63() {
  local label="63: main checkout with a stale dae-role=builder file and no agent_type grants no builder rights (scratch) -> product change exit 2"
  local wt
  wt=$(new_parent_worktree)
  printf 'builder' >"$wt/.artifacts/dae-role"
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh" || { fail "$label -> names path" "err=[$ERR]"; return; }
  pass "$label"
}
case63

case64() {
  local label="64: planner payload with a stale dae-role=builder file cannot leave a product change -> exit 2"
  local wt
  wt=$(new_parent_worktree_linked_with_role planner)
  printf 'builder' >"$wt/.artifacts/dae-role"
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case64

case65() {
  local label="65: coder payload, product change in the linked run parent -> exit 2"
  local wt
  wt=$(new_parent_worktree_linked_with_role coder)
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label" "code=$CODE err=[$ERR]"; return; }
  pass "$label"
}
case65

case66() {
  local label="66: bound builder Write of its own contracts/l1.md and reports/l1-exit.md in the parent run dir -> exit 0"
  local wt f
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  mkdir -p "$wt/.artifacts/contracts" "$wt/.artifacts/reports" "$wt/.artifacts/lanes"
  printf 'a1' >"$wt/.artifacts/lanes/l1.agent"
  for f in contracts/l1.md reports/l1-exit.md; do
    printf 'x\n' >"$wt/.artifacts/$f"
    run_guard "$wt" "$(write_payload "$wt" builder "$wt/.artifacts/$f")"
    [ "$CODE" -eq 0 ] || { fail "$label ($f)" "code=$CODE err=[$ERR]"; return; }
  done
  pass "$label"
}
case66

case67() {
  local label_a="67a: progress-log.md deleted from a linked run parent -> product change still exit 2"
  local label_b="67b: progress-log.md deleted from the parent of a lane child -> child plans-dir change still exit 2"
  local wt pair parent child plans
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  rm -f "$wt/.artifacts/progress-log.md"
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] && pass "$label_a" || fail "$label_a" "code=$CODE err=[$ERR]"

  pair=$(new_lane_root_pair)
  parent="${pair% *}"
  child="${pair#* }"
  rm -f "$parent/.artifacts/progress-log.md"
  plans=$(resolved_plans_dir "$child")
  mkdir -p "$plans"
  printf 'keep\n' >"$plans/.keep"
  commit_all "$child" "seed plans dir"
  printf '# plan\n' >"$plans/case67-plan.md"
  run_guard "$child"
  [ "$CODE" -eq 2 ] && pass "$label_b" || fail "$label_b" "code=$CODE err=[$ERR]"
}
case67

case68() {
  local label_a="68a: ordinary linked worktree outside the workflows dir (branch feature/x) -> exit 0 despite a product change"
  local label_b="68b: linked worktree under .workflows on a non-matching branch -> exit 0 despite a product change"
  local container target
  container=$(new_container)
  target="$(new_scratch)/elsewhere"
  git -C "$container" worktree add -q -b "feature/x" "$target" >/dev/null 2>&1
  printf 'echo modified\n' >"$target/agent-agnostic/hooks/some-file.sh"
  run_guard "$target"
  [ "$CODE" -eq 0 ] && pass "$label_a" || fail "$label_a" "code=$CODE err=[$ERR]"

  container=$(new_container)
  target="$container/.workflows/plain"
  git -C "$container" worktree add -q -b "wip/plain" "$target" >/dev/null 2>&1
  printf 'echo modified\n' >"$target/agent-agnostic/hooks/some-file.sh"
  run_guard "$target"
  [ "$CODE" -eq 0 ] && pass "$label_b" || fail "$label_b" "code=$CODE err=[$ERR]"
}
case68

FAIL_BEFORE_NEW=$TOTAL_FAIL

bash_cmd_payload() {
  python3 -c 'import json,sys
print(json.dumps({"cwd":sys.argv[1],"tool_name":"Bash","tool_input":{"command":sys.argv[3]},**({"agent_type":sys.argv[2],"agent_id":"a1"} if sys.argv[2] else {})}))' "$1" "$2" "$3"
}

add_parent2() {
  local container="$1" name="$2" target
  target="$container/.workflows/$name"
  git -C "$container" worktree add -q -b "feature/$name" "$target" >/dev/null 2>&1
  mkdir -p "$target/.artifacts"
  printf 'baseline progress\n' >"$target/.artifacts/progress-log.md"
  set_agent_type "$target" orchestrator
  printf '%s' "$target"
}

new_named_parent() {
  local wt
  wt=$(new_parent_worktree_linked_with_role orchestrator)
  printf '%s' "$wt"
}

write_spec() {
  local wt="$1" name="$2" plans
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/proposals"
  printf '# spec %s\n' "$name" >"$plans/proposals/$name"
  printf '%s' "$plans/proposals/$name"
}

ledger_snapshot() { cat "$(ledger_of "$1")" 2>/dev/null || true; }

case69() {
  local label_a="69a: planner from container naming a parent's proposal spec credits it; orchestrator in the parent then exits 0"
  local label_b="69b: without the planner call the orchestrator in the parent exits 2"
  local wt c spec h
  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  spec=$(write_spec "$wt" x-01-02-26.spec.md)
  h=$(hash_of "$spec")
  run_guard "$c" "$(bash_cmd_payload "$c" planner "cat $spec")"
  [ "$CODE" -eq 0 ] || { fail "$label_a" "planner code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "ok $h $(abspath "$spec")" || { fail "$label_a" "ledger lacks ok: $(ledger_snapshot "$wt")"; return; }
  ledger_has "$wt" "src $h $(abspath "$spec")" || { fail "$label_a" "ledger lacks src: $(ledger_snapshot "$wt")"; return; }
  run_guard "$wt"
  [ "$CODE" -eq 0 ] && pass "$label_a" || fail "$label_a" "orchestrator code=$CODE err=[$ERR]"

  wt=$(new_named_parent)
  write_spec "$wt" x-01-02-26.spec.md >/dev/null
  run_guard "$wt"
  [ "$CODE" -eq 2 ] && pass "$label_b" || fail "$label_b" "code=$CODE err=[$ERR]"
}
case69

case70() {
  local label="70: planner whose cwd is a second parent naming the first parent credits the first only"
  local wt c wt2 spec h
  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  wt2=$(add_parent2 "$c" run2)
  spec=$(write_spec "$wt" x-01-02-26.spec.md)
  h=$(hash_of "$spec")
  run_guard "$wt2" "$(bash_cmd_payload "$wt2" planner "cat $spec")"
  [ "$CODE" -eq 0 ] || { fail "$label" "planner code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "ok $h $(abspath "$spec")" || { fail "$label" "W ledger lacks ok"; return; }
  if grep -qF -- "$(abspath "$spec")" "$(ledger_of "$wt2")" 2>/dev/null; then
    fail "$label" "W2 ledger mentions W's path"
    return
  fi
  run_guard "$wt"
  [ "$CODE" -eq 0 ] && pass "$label" || fail "$label" "orchestrator code=$CODE err=[$ERR]"
}
case70

case71() {
  local label="71: documenter from container naming a parent credits its docs change and plan-dir spec; orchestrator then exits 0"
  local wt c docs plans spec
  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  docs=$(resolved_docs_dir "$wt")
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$docs" "$plans/x-01-02-26"
  printf '# d\n' >"$docs/notes.md"
  spec="$plans/x-01-02-26/spec.md"
  printf '# s\n' >"$spec"
  run_guard "$c" "$(bash_cmd_payload "$c" documenter "ls $wt/ && cat $spec")"
  [ "$CODE" -eq 0 ] || { fail "$label" "documenter code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "ok $(hash_of "$docs/notes.md") $(abspath "$docs/notes.md")" || { fail "$label" "docs not credited: $(ledger_snapshot "$wt")"; return; }
  ledger_has "$wt" "ok $(hash_of "$spec") $(abspath "$spec")" || { fail "$label" "spec not credited: $(ledger_snapshot "$wt")"; return; }
  run_guard "$wt"
  [ "$CODE" -eq 0 ] && pass "$label" || fail "$label" "orchestrator code=$CODE err=[$ERR]"
}
case71

case72() {
  local label="72: planner naming a parent with a modified product file exits 0 without a deny; orchestrator then exits 2 naming the file"
  local wt c
  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$c" "$(bash_cmd_payload "$c" planner "ls $wt")"
  [ "$CODE" -eq 0 ] || { fail "$label" "planner code=$CODE err=[$ERR]"; return; }
  if grep -q '^deny ' "$(ledger_of "$wt")" 2>/dev/null; then
    fail "$label" "deny written by planner"
    return
  fi
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label" "orchestrator code=$CODE err=[$ERR]"; return; }
  case "$ERR" in *some-file.sh*) pass "$label" ;; *) fail "$label" "stderr lacks product file: [$ERR]" ;; esac
}
case72

case73() {
  local label="73: a deny left by the orchestrator survives a planner credit pass from the container"
  local wt c spec
  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  spec=$(write_spec "$wt" x-01-02-26.spec.md)
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label" "first orchestrator code=$CODE err=[$ERR]"; return; }
  run_guard "$c" "$(bash_cmd_payload "$c" planner "cat $spec")"
  [ "$CODE" -eq 0 ] || { fail "$label" "planner code=$CODE err=[$ERR]"; return; }
  run_guard "$wt"
  [ "$CODE" -eq 2 ] && pass "$label" || fail "$label" "second orchestrator code=$CODE err=[$ERR]"
}
case73

case74() {
  local label="74: orchestrator payload from the container naming a parent denies its spec change; a later planner call does not clear it"
  local wt c spec h
  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  spec=$(write_spec "$wt" y-01-02-26.spec.md)
  h=$(hash_of "$spec")
  run_guard "$c" "$(bash_cmd_payload "$c" "" "cat $spec")"
  [ "$CODE" -eq 2 ] || { fail "$label" "orchestrator-from-C code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "deny $h $(abspath "$spec")" || { fail "$label" "ledger lacks deny: $(ledger_snapshot "$wt")"; return; }
  run_guard "$c" "$(bash_cmd_payload "$c" planner "cat $spec")"
  [ "$CODE" -eq 0 ] || { fail "$label" "planner code=$CODE err=[$ERR]"; return; }
  run_guard "$wt"
  [ "$CODE" -eq 2 ] && pass "$label" || fail "$label" "final orchestrator code=$CODE err=[$ERR]"
}
case74

case75() {
  local label="75: builder, coder, contract-tester and committee payloads from the container naming a parent leave its ledger untouched"
  local wt c role before after
  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  write_spec "$wt" x-01-02-26.spec.md >/dev/null
  printf 'echo modified\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  for role in builder coder contract-tester committee; do
    before=$(ledger_snapshot "$wt")
    run_guard "$c" "$(bash_cmd_payload "$c" "$role" "cat $wt/agent-agnostic/hooks/some-file.sh")"
    [ "$CODE" -eq 0 ] || { fail "$label ($role)" "code=$CODE err=[$ERR]"; return; }
    after=$(ledger_snapshot "$wt")
    [ "$before" = "$after" ] || { fail "$label ($role)" "ledger changed"; return; }
  done
  pass "$label"
}
case75

case76() {
  local label_a="76a: naming a different parent does not credit this one"
  local label_b="76b: \$HOME/... form credits"
  local label_c="76c: ~/... form credits"
  local label_d="76d: escaped double quotes around the path credit"
  local label_e="76e: payload without tool_input behaves as before (exit 0, ledger unchanged)"
  local wt c wt2 spec h home rel before
  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  wt2=$(add_parent2 "$c" run2)
  spec=$(write_spec "$wt" x-01-02-26.spec.md)
  h=$(hash_of "$spec")
  run_guard "$c" "$(bash_cmd_payload "$c" planner "cat $wt2/file")"
  if ledger_has "$wt" "ok $h $(abspath "$spec")"; then
    fail "$label_a" "W credited"
  else
    run_guard "$wt"
    [ "$CODE" -eq 2 ] && pass "$label_a" || fail "$label_a" "orchestrator code=$CODE err=[$ERR]"
  fi

  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  spec=$(write_spec "$wt" x-01-02-26.spec.md)
  h=$(hash_of "$spec")
  home=$(dirname "$c")
  rel="${wt#"$home"/}"
  HOME="$home" run_guard "$c" "$(bash_cmd_payload "$c" planner "cat \$HOME/$rel/x")"
  ledger_has "$wt" "ok $h $(abspath "$spec")" && pass "$label_b" || fail "$label_b" "CODE=$CODE err=[$ERR] ledger: $(ledger_snapshot "$wt")"

  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  spec=$(write_spec "$wt" x-01-02-26.spec.md)
  h=$(hash_of "$spec")
  home=$(dirname "$c")
  rel="${wt#"$home"/}"
  HOME="$home" run_guard "$c" "$(bash_cmd_payload "$c" planner "cat ~/$rel/x")"
  ledger_has "$wt" "ok $h $(abspath "$spec")" && pass "$label_c" || fail "$label_c" "CODE=$CODE err=[$ERR] ledger: $(ledger_snapshot "$wt")"

  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  spec=$(write_spec "$wt" x-01-02-26.spec.md)
  h=$(hash_of "$spec")
  run_guard "$c" "$(bash_cmd_payload "$c" planner "echo \\\"$wt/x\\\"")"
  ledger_has "$wt" "ok $h $(abspath "$spec")" && pass "$label_d" || fail "$label_d" "CODE=$CODE err=[$ERR] ledger: $(ledger_snapshot "$wt")"

  wt=$(new_named_parent)
  c="${wt%/.workflows/run}"
  write_spec "$wt" x-01-02-26.spec.md >/dev/null
  before=$(ledger_snapshot "$wt")
  run_guard "$c" "$(bash_payload "$c" planner)"
  if [ "$CODE" -eq 0 ] && [ "$before" = "$(ledger_snapshot "$wt")" ]; then
    pass "$label_e"
  else
    fail "$label_e" "code=$CODE err=[$ERR]"
  fi
}
case76

case77() {
  local label="77: all existing cases (including case 19, shared helpers byte-identical) still pass"
  [ "$FAIL_BEFORE_NEW" -eq 0 ] && pass "$label" || fail "$label" "$FAIL_BEFORE_NEW failures before the new cases"
}
case77

export HOME="$(new_scratch)"

add_main_marker() {
  mkdir -p "$1/.artifacts"
  printf 'chat marker\n' >"$1/.artifacts/progress-log.md"
}

case78() {
  local m container pair parent child
  for m in 0 1; do
    pair=$(new_lane_root_pair)
    parent="${pair% *}"
    child="${pair#* }"
    container="${parent%/.workflows/run}"
    [ "$m" = 1 ] && add_main_marker "$container"
    printf 'echo dirty main\n' >"$container/agent-agnostic/hooks/some-file.sh"
    run_guard "$child"
    if [ "$CODE" -eq 0 ] && ! printf '%s\n' "$ERR" | grep -qF "some-file.sh"; then
      pass "78 [marker=$m]: lane run reports nothing about the dirty main checkout"
    else
      fail "78 [marker=$m]: lane run reports nothing about the dirty main checkout" "code=$CODE err=[$ERR]"
    fi
  done
}
case78

case79() {
  local m role pair parent container
  for m in 0 1; do
    for role in orchestrator planner builder; do
      pair=$(new_lane_root_pair)
      parent="${pair% *}"
      container="${parent%/.workflows/run}"
      [ "$m" = 1 ] && add_main_marker "$container"
      set_agent_type "$parent" "$role"
      printf 'echo dirty parent\n' >"$parent/agent-agnostic/hooks/some-file.sh"
      run_guard "$parent"
      if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
        pass "79 [marker=$m role=$role]: dirty product file in a run parent -> exit 2 naming it"
      else
        fail "79 [marker=$m role=$role]: dirty product file in a run parent -> exit 2 naming it" "code=$CODE err=[$ERR]"
      fi
    done
  done
}
case79

case80() {
  local wt
  wt=$(new_parent_worktree)
  printf 'echo dirty chat\n' >"$wt/agent-agnostic/hooks/some-file.sh"
  run_guard "$wt/agent-agnostic"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
    pass "80: chat run, marker in main checkout, start inside it -> dirty product file still flagged"
  else
    fail "80: chat run, marker in main checkout, start inside it -> dirty product file still flagged" "code=$CODE err=[$ERR]"
  fi
}
case80

case81() {
  local m pair parent container subsrc
  for m in 0 1; do
    pair=$(new_lane_root_pair)
    parent="${pair% *}"
    container="${parent%/.workflows/run}"
    [ "$m" = 1 ] && add_main_marker "$container"
    subsrc=$(new_scratch)
    git_init_repo "$subsrc"
    printf 'x\n' >"$subsrc/f.txt"
    commit_all "$subsrc" "sub"
    git -c protocol.file.allow=always -C "$parent" submodule add -q "$subsrc" vendor-sub >/dev/null 2>&1
    git -C "$parent" commit -q -m "add submodule" >/dev/null 2>&1
    printf 'echo dirty parent\n' >"$parent/agent-agnostic/hooks/some-file.sh"
    if [ ! -e "$parent/vendor-sub/.git" ]; then
      fail "81 [marker=$m]: submodule fixture" "submodule not created"
      continue
    fi
    run_guard "$parent/vendor-sub"
    if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "agent-agnostic/hooks/some-file.sh"; then
      pass "81 [marker=$m]: start inside a submodule of a run parent -> parent change still flagged"
    else
      fail "81 [marker=$m]: start inside a submodule of a run parent -> parent change still flagged" "code=$CODE err=[$ERR]"
    fi
  done
}
case81

# Baseline cases (a-h): the real resolve-scratch.sh seeds marker + baseline.
RESOLVE_SCRATCH="$REPO_ROOT/agent-agnostic/hooks/resolve-scratch.sh"

seeded_repo() {
  local repo home root
  repo=$(new_scratch)
  home=$(new_scratch)
  root=$(new_scratch)
  git_init_repo "$repo"
  printf '.artifacts/\n' >"$repo/.gitignore"
  printf 'one\n' >"$repo/tracked.txt"
  printf 'two\n' >"$repo/tracked2.txt"
  commit_all "$repo" "base"
  mkdir -p "$repo/art"
  printf 'png-v1\n' >"$repo/art/hero.png"
  printf 'one changed\n' >"$repo/tracked.txt"
  ( cd "$repo" && unset CLAUDE_SCRATCH_DIR XDG_CACHE_HOME && HOME="$home" "$RESOLVE_SCRATCH" --slug base --root "$root" ) >/dev/null 2>&1
  printf '%s' "$repo"
}

stop_payload() { printf '{"cwd": "%s", "hook_event_name": "Stop"}' "$1"; }

case_baseline_a() {
  local label="baseline-a: only pre-seed dirt -> Bash and Stop payloads exit 0"
  local repo; repo=$(seeded_repo)
  if [ ! -f "$repo/.artifacts/scratch-baseline" ]; then
    fail "$label" "fixture: baseline not created"; return
  fi
  run_guard "$repo"
  local c1=$CODE e1=$ERR
  run_guard "$repo" "$(stop_payload "$repo")"
  if [ "$c1" -eq 0 ] && [ "$CODE" -eq 0 ]; then pass "$label"; else fail "$label" "bash=$c1 [$e1] stop=$CODE [$ERR]"; fi
}
case_baseline_a

case_baseline_b() {
  local label="baseline-b: new untracked file after seed -> exit 2 naming only it"
  local repo; repo=$(seeded_repo)
  printf 'x\n' >"$repo/newfile.txt"
  run_guard "$repo"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "newfile.txt" \
    && ! printf '%s\n' "$ERR" | grep -qF "art/hero.png"; then pass "$label"; else fail "$label" "code=$CODE err=[$ERR]"; fi
}
case_baseline_b

case_baseline_c() {
  local label="baseline-c: seeded file edited again -> exit 2 naming it"
  local repo; repo=$(seeded_repo)
  printf 'png-v2\n' >"$repo/art/hero.png"
  run_guard "$repo"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "art/hero.png"; then pass "$label"; else fail "$label" "code=$CODE err=[$ERR]"; fi
}
case_baseline_c

case_baseline_d() {
  local label="baseline-d: tracked file clean at seed, modified after -> exit 2"
  local repo; repo=$(seeded_repo)
  printf 'two changed\n' >"$repo/tracked2.txt"
  run_guard "$repo"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "tracked2.txt"; then pass "$label"; else fail "$label" "code=$CODE err=[$ERR]"; fi
}
case_baseline_d

case_baseline_e() {
  local label="baseline-e: baseline newer than marker -> ignored, dirt flagged again"
  local repo; repo=$(seeded_repo)
  run_guard "$repo"
  if [ "$CODE" -ne 0 ]; then fail "$label" "precondition exit 0 failed: code=$CODE err=[$ERR]"; return; fi
  printf '0 /nonexistent\n' >>"$repo/.artifacts/scratch-baseline"
  touch -d '@4102444800' "$repo/.artifacts/scratch-baseline"
  run_guard "$repo"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "art/hero.png"; then pass "$label"; else fail "$label" "code=$CODE err=[$ERR]"; fi
}
case_baseline_e

case_baseline_h() {
  local label="baseline-h: hand-written marker, no baseline, pre-existing dirt -> exit 2"
  local repo
  repo=$(new_scratch)
  git_init_repo "$repo"
  printf '.artifacts/\n' >"$repo/.gitignore"
  printf 'one\n' >"$repo/tracked.txt"
  commit_all "$repo" "base"
  mkdir -p "$repo/art" "$repo/.artifacts"
  printf 'png-v1\n' >"$repo/art/hero.png"
  printf '# Chat/report scratch marker\n' >"$repo/.artifacts/progress-log.md"
  run_guard "$repo"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "art/hero.png"; then pass "$label"; else fail "$label" "code=$CODE err=[$ERR]"; fi
}
case_baseline_h

marker_hash_lines() { grep -c '^baseline-sha256: ' "$1/.artifacts/progress-log.md"; }

case_baseline_i() {
  local label="baseline-i: seed trusted regardless of mtimes (equal, or baseline newer) -> exit 0"
  local repo m b; repo=$(seeded_repo)
  m="$repo/.artifacts/progress-log.md"; b="$repo/.artifacts/scratch-baseline"
  if [ ! -f "$b" ]; then fail "$label" "fixture: baseline not created"; return; fi
  touch -r "$m" "$b"
  run_guard "$repo"
  local c1=$CODE e1=$ERR
  touch -d '@4102444800' "$b"
  run_guard "$repo"
  if [ "$c1" -eq 0 ] && [ "$CODE" -eq 0 ]; then pass "$label"; else fail "$label" "equal=$c1 [$e1] newer=$CODE [$ERR]"; fi
}
case_baseline_i

case_baseline_j() {
  local label="baseline-j: baseline appended, marker touched to baseline mtime -> exit 2 naming seeded file"
  local repo m b; repo=$(seeded_repo)
  m="$repo/.artifacts/progress-log.md"; b="$repo/.artifacts/scratch-baseline"
  run_guard "$repo"
  if [ "$CODE" -ne 0 ]; then fail "$label" "precondition exit 0 failed: code=$CODE err=[$ERR]"; return; fi
  printf '0 /nonexistent\n' >>"$b"
  touch -r "$b" "$m"
  run_guard "$repo"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "art/hero.png"; then pass "$label"; else fail "$label" "code=$CODE err=[$ERR]"; fi
}
case_baseline_j

case_baseline_k() {
  local label="baseline-k: marker baseline-sha256 line removed -> baseline ignored, dirt flagged"
  local repo m; repo=$(seeded_repo)
  m="$repo/.artifacts/progress-log.md"
  if [ "$(marker_hash_lines "$repo")" -ne 1 ]; then fail "$label" "fixture: marker lacks exactly one baseline-sha256 line"; return; fi
  grep -v '^baseline-sha256: ' "$m" >"$m.new"
  mv "$m.new" "$m"
  run_guard "$repo"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "art/hero.png"; then pass "$label"; else fail "$label" "code=$CODE err=[$ERR]"; fi
}
case_baseline_k

case_baseline_l() {
  local label="baseline-l: tracked file deleted at seed is not baselined and is still denied"
  local repo home root
  repo=$(new_scratch); home=$(new_scratch); root=$(new_scratch)
  git_init_repo "$repo"
  printf '.artifacts/\n' >"$repo/.gitignore"
  printf 'one\n' >"$repo/tracked.txt"
  printf 'two\n' >"$repo/gone.txt"
  commit_all "$repo" "base"
  mkdir -p "$repo/art"
  printf 'png-v1\n' >"$repo/art/hero.png"
  rm "$repo/gone.txt"
  ( cd "$repo" && unset CLAUDE_SCRATCH_DIR XDG_CACHE_HOME && HOME="$home" "$RESOLVE_SCRATCH" --slug base --root "$root" ) >/dev/null 2>&1
  local b="$repo/.artifacts/scratch-baseline"
  if [ ! -f "$b" ]; then fail "$label" "fixture: baseline not created"; return; fi
  if grep -qF "$repo/gone.txt" "$b" || grep -qE '(^| )absent( |$)' "$b"; then
    fail "$label" "baseline lists deleted file: $(cat "$b")"; return
  fi
  run_guard "$repo"
  if [ "$CODE" -eq 2 ] && printf '%s\n' "$ERR" | grep -qF "gone.txt" \
    && ! printf '%s\n' "$ERR" | grep -qF "art/hero.png"; then pass "$label"; else fail "$label" "code=$CODE err=[$ERR]"; fi
}
case_baseline_l

case_baseline_m() {
  local label="baseline-m: marker carries one baseline-sha256 line equal to the baseline's sha256"
  local repo b want got; repo=$(seeded_repo)
  b="$repo/.artifacts/scratch-baseline"
  want=$(sha256sum "$b" 2>/dev/null | cut -d' ' -f1)
  got=$(grep '^baseline-sha256: ' "$repo/.artifacts/progress-log.md" | sed 's/^baseline-sha256: //')
  if [ -n "$want" ] && [ "$(marker_hash_lines "$repo")" -eq 1 ] && [ "$got" = "$want" ]; then pass "$label"; else fail "$label" "want=[$want] got=[$got]"; fi
}
case_baseline_m

committed_plan_spec() {
  local wt="$1" plans spec
  plans=$(resolved_plans_dir "$wt")
  mkdir -p "$plans/x-01-02-26"
  spec="$plans/x-01-02-26/spec.md"
  printf '# spec\n' >"$spec"
  git -C "$wt" add -- "$spec"
  git -C "$wt" commit -q -m "add spec" >/dev/null 2>&1
  printf '%s' "$spec"
}

case82() {
  local label="82: reverted denied spec clears (exit 0, clear line), then a documenter writing the denied bytes exits 0"
  local wt spec
  wt=$(new_parent_worktree_with_role orchestrator)
  spec=$(committed_plan_spec "$wt")
  printf '# spec, edited\n' >"$spec"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (orchestrator edit)" "code=$CODE err=[$ERR]"; return; }
  git -C "$wt" checkout -- "$spec"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (after revert)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "clear $(abspath "$spec")" || { fail "$label" "ledger lacks clear: $(ledger_snapshot "$wt")"; return; }
  set_agent_type "$wt" documenter
  printf '# spec, edited\n' >"$spec"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] && pass "$label" || fail "$label (documenter rewrite)" "code=$CODE err=[$ERR]"
}
case82

case83() {
  local label="83: a denied spec left in the tree still denies under documenter, naming plans-ledger"
  local wt spec
  wt=$(new_parent_worktree_with_role orchestrator)
  spec=$(committed_plan_spec "$wt")
  printf '# spec, edited\n' >"$spec"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (orchestrator edit)" "code=$CODE err=[$ERR]"; return; }
  set_agent_type "$wt" documenter
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (documenter)" "code=$CODE err=[$ERR]"; return; }
  case "$ERR" in
    *plans-ledger*) pass "$label" ;;
    *) fail "$label" "stderr lacks plans-ledger: [$ERR]" ;;
  esac
}
case83

case84() {
  local label="84: after a clear, the orchestrator repeating the same edit denies again"
  local wt spec
  wt=$(new_parent_worktree_with_role orchestrator)
  spec=$(committed_plan_spec "$wt")
  printf '# spec, edited\n' >"$spec"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (first edit)" "code=$CODE err=[$ERR]"; return; }
  git -C "$wt" checkout -- "$spec"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (after revert)" "code=$CODE err=[$ERR]"; return; }
  printf '# spec, edited\n' >"$spec"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] && pass "$label" || fail "$label (repeat edit)" "code=$CODE err=[$ERR]"
}
case84

case85() {
  local label="85: plan-lifecycle archive --commit of an all-met plan under documenter leaves a clean tree and the guard exits 0"
  local wt plans dir
  wt=$(new_parent_worktree_with_role documenter)
  plans=$(resolved_plans_dir "$wt")
  dir="$plans/x-01-02-26"
  mkdir -p "$dir"
  printf '# plan\n\n## Phase syllabus\n- [x] Phase 1: One\n  - [x] 1.1: Do it\n' >"$dir/plan.md"
  printf '# Spec: x\n\n## Specs\n\n| ID | Spec | Status |\n|----|------|--------|\n| S1 | thing works | `met` |\n\n## Rounds\n\n| Date | Change | Result |\n|------|--------|--------|\n' >"$dir/spec.md"
  git -C "$wt" add -- "$dir/plan.md" "$dir/spec.md"
  git -C "$wt" commit -q -m "add plan" >/dev/null 2>&1
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (before archive)" "code=$CODE err=[$ERR]"; return; }
  "$REPO_ROOT/agent-agnostic/hooks/plan-lifecycle.sh" archive "$dir" --commit --root "$wt" >/dev/null 2>&1
  [ -z "$(git -C "$wt" status --porcelain)" ] || { fail "$label" "tree not clean: $(git -C "$wt" status --porcelain)"; return; }
  run_guard "$wt"
  [ "$CODE" -eq 0 ] && pass "$label" || fail "$label (after archive)" "code=$CODE err=[$ERR]"
}
case85

commit_plan_file() {
  local wt="$1" name="$2" body="$3" f
  f="$(resolved_plans_dir "$wt")/x-01-02-26/$name"
  mkdir -p "$(dirname "$f")"
  printf '%s' "$body" >"$f"
  git -C "$wt" add -- "$f"
  git -C "$wt" commit -q -m "add $name" >/dev/null 2>&1
  printf '%s' "$f"
}

case86() {
  local label="86: hiding a denied spec (assume-unchanged / skip-worktree) never clears; unhidden it still denies a documenter"
  local pair on off wt spec
  for pair in "--assume-unchanged --no-assume-unchanged" "--skip-worktree --no-skip-worktree"; do
    on=${pair% *}; off=${pair#* }
    wt=$(new_parent_worktree_with_role orchestrator)
    spec=$(committed_plan_spec "$wt")
    printf '# spec, edited\n' >"$spec"
    run_guard "$wt"
    [ "$CODE" -eq 2 ] || { fail "$label ($on: orchestrator edit)" "code=$CODE err=[$ERR]"; return; }
    git -C "$wt" update-index "$on" -- "$spec"
    run_guard "$wt"
    ledger_has "$wt" "clear $(abspath "$spec")" && { fail "$label ($on)" "clear written for hidden path"; return; }
    git -C "$wt" update-index "$off" -- "$spec"
    set_agent_type "$wt" documenter
    run_guard "$wt"
    [ "$CODE" -eq 2 ] || { fail "$label ($on: documenter)" "code=$CODE err=[$ERR]"; return; }
    case "$ERR" in
      *plans-ledger*) ;;
      *) fail "$label ($on)" "stderr lacks plans-ledger: [$ERR]"; return ;;
    esac
  done
  pass "$label"
}
case86

case87() {
  local label="87: reverting one of two denied paths clears only that path; the other still denies"
  local wt spec plan
  wt=$(new_parent_worktree_with_role orchestrator)
  spec=$(committed_plan_spec "$wt")
  plan=$(commit_plan_file "$wt" plan.md $'# plan\n')
  printf '# spec, edited\n' >"$spec"
  printf '# plan, edited\n' >"$plan"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (both edited)" "code=$CODE err=[$ERR]"; return; }
  git -C "$wt" checkout -- "$plan"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (one reverted)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "clear $(abspath "$plan")" || { fail "$label" "no clear for reverted path: $(ledger_snapshot "$wt")"; return; }
  ledger_has "$wt" "clear $(abspath "$spec")" && { fail "$label" "clear written for still-denied path"; return; }
  case "$ERR" in
    *spec.md*) pass "$label" ;;
    *) fail "$label" "stderr does not name spec.md: [$ERR]" ;;
  esac
}
case87

case88() {
  local label="88: a denied rename undone clears the destination; a documenter then writes it with exit 0"
  local wt plan dest
  wt=$(new_parent_worktree_with_role orchestrator)
  plan=$(commit_plan_file "$wt" plan.md $'# plan\n')
  dest="$(dirname "$plan")/spec.md"
  git -C "$wt" mv -- "$plan" "$dest"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (rename)" "code=$CODE err=[$ERR]"; return; }
  git -C "$wt" mv -- "$dest" "$plan"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] || { fail "$label (undone)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "clear $(abspath "$dest")" || { fail "$label" "no clear for destination: $(ledger_snapshot "$wt")"; return; }
  set_agent_type "$wt" documenter
  printf '# plan\n' >"$dest"
  run_guard "$wt"
  [ "$CODE" -eq 0 ] && pass "$label" || fail "$label (documenter write)" "code=$CODE err=[$ERR]"
}
case88

case89() {
  local label="89: a denied deletion left deleted keeps denying and is never cleared"
  local wt spec
  wt=$(new_parent_worktree_with_role orchestrator)
  spec=$(committed_plan_spec "$wt")
  rm -f -- "$spec"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (delete)" "code=$CODE err=[$ERR]"; return; }
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (second run)" "code=$CODE err=[$ERR]"; return; }
  ledger_has "$wt" "clear $(abspath "$spec")" && { fail "$label" "clear written for deleted path"; return; }
  pass "$label"
}
case89

case90() {
  local label="90: stash clears a denied edit (exit 0, clear line); stash apply under the orchestrator denies again"
  local wt spec tag sha n
  wt=$(new_parent_worktree_with_role orchestrator)
  spec=$(committed_plan_spec "$wt")
  tag="ptg-case90-$$-$RANDOM"
  printf '# spec, edited\n' >"$spec"
  run_guard "$wt"
  [ "$CODE" -eq 2 ] || { fail "$label (edit)" "code=$CODE err=[$ERR]"; return; }
  git -C "$wt" stash push -u -m "$tag" >/dev/null 2>&1
  sha=$(git -C "$wt" stash list --format='%H %gs' | grep -F -- "$tag" | head -n1 | cut -d' ' -f1)
  [ -n "$sha" ] || { fail "$label" "stash entry not found"; return; }
  run_guard "$wt"
  local c_stashed=$CODE e_stashed=$ERR
  git -C "$wt" stash apply "$sha" >/dev/null 2>&1
  run_guard "$wt"
  local c_applied=$CODE e_applied=$ERR
  n=$(git -C "$wt" stash list --format='%gd %gs' | grep -F -- "$tag" | head -n1 | cut -d' ' -f1)
  [ -z "$n" ] || git -C "$wt" stash drop "$n" >/dev/null 2>&1
  [ "$c_stashed" -eq 0 ] || { fail "$label (stashed)" "code=$c_stashed err=[$e_stashed]"; return; }
  ledger_has "$wt" "clear $(abspath "$spec")" || { fail "$label" "no clear after stash: $(ledger_snapshot "$wt")"; return; }
  [ "$c_applied" -eq 2 ] && pass "$label" || fail "$label (applied)" "code=$c_applied err=[$e_applied]"
}
case90

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
if [ "$TOTAL_FAIL" -eq 0 ]; then
  exit 0
else
  exit 1
fi
