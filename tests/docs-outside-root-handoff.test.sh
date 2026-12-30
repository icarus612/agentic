#!/usr/bin/env bash
# Contract test: doc files outside the docs root, from lane scan to the docs agent's move.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HYGIENE="$REPO_ROOT/agent-agnostic/hooks/check-diff-hygiene.sh"
RUNSCOPE="$REPO_ROOT/agent-agnostic/hooks/verify-run-scope.sh"
VR="$REPO_ROOT/agent-agnostic/hooks/validate-report.sh"
RENDER="$REPO_ROOT/agent-agnostic/skills/comment-pr/scripts/render-pr-comment.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

export HOME="$SCRATCH/home"
export XDG_CACHE_HOME="$SCRATCH/cache"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
unset CLAUDE_WORKFLOWS_DIR CLAUDE_DOCS_DIR CLAUDE_PROJECT_PLANS_DIR CLAUDE_BASE_BRANCH

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

OUT="" CODE=0
run() {
  OUT=$("$@" </dev/null 2>&1)
  CODE=$?
}

expect_code() {
  if [ "$CODE" -eq "$2" ]; then pass "$1"; else fail "$1" "code=$CODE out=[$OUT]"; fi
}

expect_rejected() {
  if [ "$CODE" -eq 1 ] && printf '%s\n' "$OUT" | grep -qF "DOC OUTSIDE DOCS ROOT: $2"; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=[$OUT]"
  fi
}

expect_run_scope_ok() {
  if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qF "OK:" \
    && ! printf '%s\n' "$OUT" | grep -qF "UNCLAIMED"; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=[$OUT]"
  fi
}

WT="" RUNDIR="" BASE=""

g() { git -C "$WT" "$@"; }

commit_all() {
  g add -A
  g commit -q -m "$1" >/dev/null
}

put() {
  mkdir -p "$(dirname "$WT/$1")"
  printf '%s\n' "$2" >"$WT/$1"
}

new_repo() {
  WT=$(mktemp -d -p "$SCRATCH")
  RUNDIR=$(mktemp -d -p "$SCRATCH")
  mkdir -p "$RUNDIR/reports" "$RUNDIR/notes/l1"
  g init -q
  g symbolic-ref HEAD refs/heads/main
  g config user.email "handoff-test@example.com"
  g config user.name "handoff-test"
  put README.md "top"
  put src/app.ts "export const a = 1;"
  put apps/web/src/index.ts "export const w = 1;"
}

start_lane() {
  commit_all "base files"
  BASE=$(g rev-parse HEAD)
  g checkout -q -b bug/x
  g checkout -q -b bug/x-l1
  put src/app.ts "export const a = 2;"
}

write_exit_report() {
  printf '# l1 exit report\n\n```\nstatus: success\n```\n\n## Files touched\n- src/app.ts\n\n## Docs to move\n- %s -> %s\n\n## Tests\n- skipped: tests/docs.test.sh -> waits for the docs agent'"'"'s move\n\n## Evidence\n- AC1: the note reads "new text"\n' \
    "$1" "$RUNDIR/notes/l1/note.md" >"$RUNDIR/reports/l1-exit.md"
  printf 'new text\n' >"$RUNDIR/notes/l1/note.md"
}

lane_scan() { run "$HYGIENE" --base bug/x --repo-dir "$WT" --scope all; }

merge_lane() {
  g checkout -q bug/x
  g merge -q --no-ff -m "merge lane" bug/x-l1 >/dev/null
}

parent_checks() {
  run "$HYGIENE" --base main --repo-dir "$WT" --scope all
  expect_code "$1: scan passes on the parent after the move" 0
  run "$RUNSCOPE" "$WT" "$BASE" "$RUNDIR"
  expect_run_scope_ok "$1: run-scope OK with no claim on the moved file"
}

new_repo
put apps/web/README.md "old text"
start_lane
put apps/web/README.md "new text"
commit_all "lane work"
lane_scan
expect_rejected "w1: changed real README is rejected in the lane" "apps/web/README.md"
g checkout -q bug/x -- apps/web/README.md
commit_all "take doc change out"
lane_scan
expect_code "w1: lane scan passes with the change taken out" 0
write_exit_report apps/web/README.md
run "$VR" --kind exit "$RUNDIR/reports/l1-exit.md"
expect_code "e1: exit report with a Docs to move section passes" 0
merge_lane
mkdir -p "$WT/docs/apps/web"
g mv apps/web/README.md docs/apps/web/README.md
put docs/apps/web/README.md "new text"
ln -s ../../docs/apps/web/README.md "$WT/apps/web/README.md"
commit_all "move doc"
parent_checks "w1"

new_repo
start_lane
put apps/web/docs/setup.md "new text"
commit_all "lane work"
lane_scan
expect_rejected "w2: new page in a new docs folder is rejected" "apps/web/docs/setup.md"
g rm -q apps/web/docs/setup.md
commit_all "take doc change out"
lane_scan
expect_code "w2: lane scan passes with the new page removed" 0
write_exit_report apps/web/docs/setup.md
merge_lane
put docs/apps/web/setup.md "new text"
rm -rf "$WT/apps/web/docs"
ln -s ../../docs/apps/web "$WT/apps/web/docs"
commit_all "move doc"
parent_checks "w2"

new_repo
put apps/web/docs/setup.md "old text"
put apps/web/docs/other.md "other"
start_lane
put apps/web/docs/setup.md "new text"
commit_all "lane work"
lane_scan
expect_rejected "w3: changed page in a docs folder is rejected" "apps/web/docs/setup.md"
g checkout -q bug/x -- apps/web/docs/setup.md
commit_all "take doc change out"
lane_scan
expect_code "w3: lane scan passes with the page restored" 0
write_exit_report apps/web/docs/setup.md
merge_lane
mkdir -p "$WT/docs/apps/web"
g mv apps/web/docs/setup.md docs/apps/web/setup.md
put docs/apps/web/setup.md "new text"
ln -s ../../../docs/apps/web/setup.md "$WT/apps/web/docs/setup.md"
commit_all "move doc"
parent_checks "w3"

HEADING='### Doc files outside the docs root'
REPORT="$SCRATCH/pr-review.md"

round() {
  printf '## Round %s — 12-29-26\n\n```\nverdict: ready\nnext: proceed\nblocking: 0\nnon-blocking: 0\n```\n\n### Findings\n- none\n\n' "$1"
}

doc_section() {
  printf '%s\n- apps/web/README.md\n- apps/api/README.md\n\n' "$HEADING"
}

strip_section() {
  grep -vxF -e "$HEADING" -e '- apps/web/README.md' -e '- apps/api/README.md' -e ''
}

{ printf '# PR review\n\n'; round 1; } >"$REPORT"
run "$RENDER" "$REPORT"
expect_code "r1: report without the section renders" 0
PLAIN="$OUT"
if printf '%s\n' "$PLAIN" | grep -qF "Doc files outside the docs root"; then
  fail "r2: no heading when the round has no section" "out=[$PLAIN]"
else
  pass "r2: no heading when the round has no section"
fi

{ printf '# PR review\n\n'; round 1; doc_section; } >"$REPORT"
run "$RENDER" "$REPORT"
if [ "$CODE" -eq 0 ] && printf '%s\n' "$OUT" | grep -qxF -e "$HEADING" \
  && printf '%s\n' "$OUT" | grep -qxF -e '- apps/web/README.md' \
  && printf '%s\n' "$OUT" | grep -qxF -e '- apps/api/README.md'; then
  pass "r3: section heading and bullets are printed"
else
  fail "r3: section heading and bullets are printed" "code=$CODE out=[$OUT]"
fi
if [ "$(printf '%s\n' "$OUT" | strip_section)" = "$(printf '%s\n' "$PLAIN" | strip_section)" ]; then
  pass "r4: rest of the comment is unchanged by the section"
else
  fail "r4: rest of the comment is unchanged by the section" "with=[$OUT] without=[$PLAIN]"
fi

{ printf '# PR review\n\n'; round 1; doc_section; round 2; } >"$REPORT"
run "$RENDER" "$REPORT"
if [ "$CODE" -eq 0 ] && ! printf '%s\n' "$OUT" | grep -qF "Doc files outside the docs root"; then
  pass "r5: an earlier round's section is not printed"
else
  fail "r5: an earlier round's section is not printed" "code=$CODE out=[$OUT]"
fi

flat() { tr -s '[:space:]' ' ' <"$1"; }

has_text() {
  if [ -f "$REPO_ROOT/$2" ] && flat "$REPO_ROOT/$2" | grep -qiE -e "$3"; then
    pass "$1"
  else
    fail "$1" "no match for [$3] in $2"
  fi
}

for f in agent-agnostic/agents/builder.md agent-agnostic/agents/documenter.md \
  agent-agnostic/skills/dae/build.md agent-agnostic/skills/review-code/SKILL.md \
  agent-agnostic/skills/document-local/SKILL.md agent-agnostic/skills/review-pr/SKILL.md; do
  has_text "t: $f names the Docs to move section" "$f" '## Docs to move'
done
has_text "t: build.md says counts as delivered" agent-agnostic/skills/dae/build.md 'counts as delivered'
has_text "t: review-code says counts as delivered" agent-agnostic/skills/review-code/SKILL.md 'counts as delivered'
has_text "t: document-local merges with an existing page" agent-agnostic/skills/document-local/SKILL.md \
  '(already exists|existing)[^#]{0,160}merge|merge[^#]{0,80}(already exist|existing)'

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
