#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/check-diff-hygiene.sh (docs scope).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/check-diff-hygiene.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT

mkdir -p "$TMP_ROOT/home" "$TMP_ROOT/cache"
export HOME="$TMP_ROOT/home"
export XDG_CACHE_HOME="$TMP_ROOT/cache"
unset CLAUDE_WORKFLOWS_DIR CLAUDE_DOCS_DIR CLAUDE_PROJECT_PLANS_DIR CLAUDE_BASE_BRANCH

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

ALL_OUT=""
CODE=0
REPO=""
BASE=main
SCOPE=docs

REJECT='DOC OUTSIDE DOCS ROOT'
WARN='WARNING: real doc file outside the docs root (not blocking): '

new_repo() {
  REPO=$(mktemp -d "$TMP_ROOT/repo.XXXXXX")
  BASE=main
  SCOPE=docs
  git -C "$REPO" init -q -b main
  git -C "$REPO" config user.name test
  git -C "$REPO" config user.email test@example.com
  put src/seed.ts 'const seed = 1;'
}

put() {
  mkdir -p "$(dirname "$REPO/$1")"
  printf '%s\n' "${2:-text of $1}" >"$REPO/$1"
}

link() {
  mkdir -p "$(dirname "$REPO/$1")"
  ln -s "$2" "$REPO/$1"
}

commit_all() {
  git -C "$REPO" add -A
  git -C "$REPO" commit -q --allow-empty -m "$1"
}

start_feature() {
  commit_all base
  git -C "$REPO" checkout -q -b feat
}

# main gains the given files after the parent branch was cut; the lane then merges main
base_merge() {
  local f
  commit_all base
  git -C "$REPO" branch parent
  for f in "$@"; do
    put "$f"
  done
  commit_all on-main
  git -C "$REPO" checkout -q -b lane parent
  put src/lane.ts 'const lane = 1;'
  commit_all lane-work
  git -C "$REPO" merge -q --no-edit main
  BASE=parent
}

run_check() {
  ALL_OUT=$("$SCRIPT" --base "$BASE" --repo-dir "$REPO" --scope "$SCOPE" 2>&1)
  CODE=$?
}

expect_code() {
  if [ "$CODE" -eq "$2" ]; then
    pass "$1 -> exit $2"
  else
    fail "$1 -> exit $2" "code=$CODE out=[$ALL_OUT]"
  fi
}

has_reject() {
  printf '%s\n' "$ALL_OUT" | grep -F -- "$REJECT: $2" >/dev/null
  if [ $? -eq 0 ]; then
    pass "$1 -> rejects $2"
  else
    fail "$1 -> rejects $2" "out=[$ALL_OUT]"
  fi
}

no_reject() {
  if printf '%s\n' "$ALL_OUT" | grep -F -- "$REJECT" >/dev/null; then
    fail "$1 -> no $REJECT" "out=[$ALL_OUT]"
  else
    pass "$1 -> no $REJECT"
  fi
}

has_warn() {
  if printf '%s\n' "$ALL_OUT" | grep -xF -- "$WARN$2" >/dev/null; then
    pass "$1 -> warns $2"
  else
    fail "$1 -> warns $2" "out=[$ALL_OUT]"
  fi
}

warn_count() {
  local got
  got=$(printf '%s\n' "$ALL_OUT" | grep -c '^WARNING: real doc file')
  if [ "$got" -eq "$2" ]; then
    pass "$1 -> $2 warning line(s)"
  else
    fail "$1 -> $2 warning line(s)" "got=$got out=[$ALL_OUT]"
  fi
}

expect_rejected() {
  local label="$1" path
  shift
  run_check
  expect_code "$label" 1
  for path in "$@"; do
    has_reject "$label" "$path"
  done
  warn_count "$label" 0
}

# exit 0, nothing rejected, nothing warned
expect_silent() {
  run_check
  expect_code "$1" 0
  no_reject "$1"
  warn_count "$1" 0
}

# --- rejected ---

new_repo
start_feature
put games/one/CHANGELOG.md
commit_all add
expect_rejected "new real changelog" games/one/CHANGELOG.md

lower=$(printf '%s' "$ALL_OUT" | tr '[:upper:]' '[:lower:]')
if [[ "$lower" == *builder* && ("$lower" == *"docs agent"* || "$lower" == *documenter*) && "$lower" == *link* ]]; then
  pass "rejection message names builder, docs agent and link"
else
  fail "rejection message names builder, docs agent and link" "out=[$ALL_OUT]"
fi

SCOPE=all
run_check
expect_code "new real changelog, scope all" 1
has_reject "new real changelog, scope all" games/one/CHANGELOG.md

SCOPE=attribution
run_check
expect_code "new real changelog, scope attribution" 0
no_reject "new real changelog, scope attribution"

new_repo
put games/one/CHANGELOG.md 'first'
start_feature
put games/one/CHANGELOG.md 'second'
commit_all change
expect_rejected "changed real changelog" games/one/CHANGELOG.md

new_repo
start_feature
put apps/web/README.md
commit_all add
expect_rejected "new app README" apps/web/README.md

new_repo
start_feature
put apps/web/docs/setup.md
commit_all add
expect_rejected "new page in a nested docs folder" apps/web/docs/setup.md

new_repo
put docs/apps/web/README.md
link apps/web/README.md ../../docs/apps/web/README.md
start_feature
rm "$REPO/apps/web/README.md"
put apps/web/README.md 'now a real file'
commit_all unlink
expect_rejected "docs link replaced by a real file" apps/web/README.md

new_repo
start_feature
names=(CHANGELOG games/a/changelog.txt games/b/CHANGELOG.markdown games/c/ChangeLog.rst
  games/d/changelog.adoc games/e/CHANGELOG.asciidoc pkg/readme pkg/two/ReadMe.rst
  pkg/docs/page.txt pkg/docs/deep/page.rst)
for f in "${names[@]}"; do
  put "$f"
done
commit_all add
expect_rejected "name variants" "${names[@]}"

# --- passes ---

new_repo
start_feature
put docs/games/one/CHANGELOG.md
link games/one/CHANGELOG.md ../../docs/games/one/CHANGELOG.md
put docs/apps/web/README.md
link apps/web/README.md ../../docs/apps/web/README.md
put docs/apps/web/setup.md
link apps/web/docs ../../docs/apps/web
commit_all links
expect_silent "links to the docs copy"

new_repo
start_feature
put docs/changelog
put docs/games/one/CHANGELOG.md
put docs/apps/web/README.md
put docs/apps/web/docs/setup.md
commit_all docs
expect_silent "files under the docs root"

new_repo
put apps/web/README.md
start_feature
mkdir -p "$REPO/docs/apps/web"
mv "$REPO/apps/web/README.md" "$REPO/docs/apps/web/README.md"
link apps/web/README.md ../../docs/apps/web/README.md
commit_all move
expect_silent "move into docs leaving a link"

new_repo
put games/one/CHANGELOG.md
start_feature
rm "$REPO/games/one/CHANGELOG.md"
commit_all delete
expect_silent "deleted real file"

new_repo
put apps/web/README.md
start_feature
put src/a.ts 'const a = 1;'
commit_all other
run_check
expect_code "untouched real file" 0
no_reject "untouched real file"
warn_count "untouched real file" 1
has_warn "untouched real file" apps/web/README.md

SCOPE=all
run_check
expect_code "untouched real file, scope all" 0
has_warn "untouched real file, scope all" apps/web/README.md

new_repo
start_feature
put README.md
commit_all readme
expect_silent "top README"

new_repo
start_feature
for f in AGENTS.md CLAUDE.md apps/web/AGENTS.md apps/web/CLAUDE.md skills/x/SKILL.md rules/x.md \
  agents/x.md skills/x/README.md skills/x/sub/README.md skills/x/docs/page.md skills/x/CHANGELOG.md \
  project-plans/thing/README.md project-plans/docs/note.md; do
  put "$f"
done
commit_all agent-files
expect_silent "agent files, skill folder and plans dir"

new_repo
start_feature
put src/changelog.ts 'export const c = 1;'
put src/changelog/page.md
put src/routes/docs/page.svelte '<p>hi</p>'
commit_all code
expect_silent "names that are not doc items"

new_repo
start_feature
put .gitattributes 'lib/imported/** linguist-vendored'
for d in addons/foo vendor/foo third_party/foo third-party/foo lib/imported; do
  put "$d/README.md"
  put "$d/CHANGELOG.md"
done
commit_all vendored
expect_silent "vendored README and CHANGELOG"

new_repo
start_feature
put src/a.ts 'const a = 1;'
commit_all other
expect_silent "clean repo"

new_repo
start_feature
put src/a.ts 'const a = 1;'
commit_all other
put apps/web/README.md
expect_silent "uncommitted file is not read"

# --- integration base ---

new_repo
base_merge apps/web/README.md
run_check
expect_code "base merge brought file in" 0
no_reject "base merge brought file in"
warn_count "base merge brought file in" 1
has_warn "base merge brought file in" apps/web/README.md

put apps/web/README.md 'changed by the lane'
commit_all edit
expect_rejected "file from base merge, then changed" apps/web/README.md

new_repo
commit_all base
git -C "$REPO" checkout -q -b upstream
put apps/web/README.md 'shared text'
commit_all upstream
git -C "$REPO" update-ref refs/remotes/origin/main upstream
git -C "$REPO" checkout -q -b feat main
put apps/web/README.md 'shared text'
commit_all same
run_check
expect_code "identical to origin copy of the base" 0
no_reject "identical to origin copy of the base"
has_warn "identical to origin copy of the base" apps/web/README.md

new_repo
put .claude/settings.json '{"env":{"CLAUDE_BASE_BRANCH":"dev"}}'
commit_all base
git -C "$REPO" branch parent
git -C "$REPO" checkout -q -b dev
put apps/web/README.md
commit_all on-dev
git -C "$REPO" checkout -q -b lane parent
put src/lane.ts 'const lane = 1;'
commit_all lane-work
git -C "$REPO" merge -q --no-edit dev
BASE=parent
run_check
expect_code "configured base branch" 0
no_reject "configured base branch"
has_warn "configured base branch" apps/web/README.md

new_repo
put .claude/settings.json '{"env":{"CLAUDE_BASE_BRANCH":"nosuch"}}'
base_merge apps/web/README.md
expect_rejected "missing base branch, only --base counts" apps/web/README.md

# --- configured docs root ---

new_repo
put .claude/settings.json '{"env":{"CLAUDE_DOCS_DIR":"/documentation"}}'
start_feature
put documentation/games/one/CHANGELOG.md
put documentation/apps/web/README.md
commit_all in-root
expect_silent "configured docs root"

put docs/page.md
commit_all out-of-root
expect_rejected "docs folder outside a configured root" docs/page.md

# --- warnings ---

new_repo
many=()
for i in 01 02 03 04 05 06 07 08 09 10 11 12; do
  put "apps/app$i/README.md"
  many+=("apps/app$i/README.md")
done
start_feature
put src/a.ts 'const a = 1;'
commit_all other
run_check
expect_code "12 untouched files" 0
warn_count "12 untouched files" 12
for f in "${many[@]}"; do
  has_warn "12 untouched files" "$f"
done

new_repo
put apps/web/README.md
start_feature
put games/one/CHANGELOG.md
commit_all add
run_check
expect_code "one rejected, one untouched" 1
has_reject "one rejected, one untouched" games/one/CHANGELOG.md
warn_count "one rejected, one untouched" 1
has_warn "one rejected, one untouched" apps/web/README.md

new_repo
put apps/web/README.md
start_feature
git -C "$REPO" commit -q --allow-empty -m empty
run_check
expect_code "no changes against --base" 0
no_reject "no changes against --base"
warn_count "no changes against --base" 1
has_warn "no changes against --base" apps/web/README.md

new_repo
put README.md
put docs/apps/web/README.md
link apps/web/README.md ../../docs/apps/web/README.md
put vendor/foo/README.md
put AGENTS.md
start_feature
put src/a.ts 'const a = 1;'
commit_all other
expect_silent "links, vendored and top README on the base"

# --- integration base of a run ---

MAIN=""
RUN_DIR=""

run_fixture() {
  new_repo
  MAIN=$REPO
  RUN_DIR=$MAIN/.workflows/run
  put .gitignore $'.workflows/\n.artifacts/'
  commit_all base
  git -C "$MAIN" checkout -q -b dev
  put src/dev.ts 'const dev = 1;'
  commit_all dev-ahead
  git -C "$MAIN" worktree add -q -b bug/run "$RUN_DIR" dev
  git -C "$MAIN" worktree add -q -b bug/run-l1 "$MAIN/.workflows/run-l1" dev
  put apps/web/README.md
  commit_all on-dev
  git -C "$MAIN" checkout -q main
  REPO=$MAIN/.workflows/run-l1
  BASE=bug/run
  put src/lane.ts 'const lane = 1;'
  commit_all lane-work
  git -C "$REPO" merge -q --no-edit dev
}

run_log() {
  mkdir -p "$RUN_DIR/.artifacts"
  printf '%s\n' '# Progress log' '' "- Base: \`$1\`" '' '## Stage' '' 'build' \
    >"$RUN_DIR/.artifacts/progress-log.md"
}

local_base() {
  mkdir -p "$MAIN/.claude"
  printf '{"env":{"CLAUDE_BASE_BRANCH":"%s"}}\n' "$1" >"$MAIN/.claude/settings.local.json"
}

expect_base_skip() {
  run_check
  expect_code "$1" 0
  no_reject "$1"
  warn_count "$1" 1
  has_warn "$1" apps/web/README.md
}

run_fixture
run_log dev
expect_base_skip "lane, base from the parent's progress log"

put apps/web/README.md 'changed by the lane'
commit_all edit
expect_rejected "lane changes the README after the merge" apps/web/README.md

run_fixture
local_base dev
expect_base_skip "lane, base from the main checkout's local settings"

run_fixture
run_log dev
local_base main
expect_base_skip "lane, progress log wins over settings"

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
