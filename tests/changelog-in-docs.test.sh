#!/usr/bin/env bash
# Run via tests/run-isolated.sh. [RED] cases fail before the change; [GREEN] hold before and after.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SW="$REPO_ROOT/agent-agnostic/hooks/scope-writes.sh"
PTG="$REPO_ROOT/agent-agnostic/hooks/parent-tree-guard.sh"
VRS="$REPO_ROOT/agent-agnostic/hooks/verify-run-scope.sh"
DOC_FORMAT="$REPO_ROOT/agent-agnostic/rules/doc-format.md"
DOC_SKILL="$REPO_ROOT/agent-agnostic/skills/document-local/SKILL.md"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

export HOME="$SCRATCH/home"
export XDG_CACHE_HOME="$SCRATCH/xdg"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
unset CLAUDE_WORKFLOWS_DIR CLAUDE_DOCS_DIR CLAUDE_PROJECT_PLANS_DIR CLAUDE_BASE_BRANCH

ERRF="$SCRATCH/err.txt"
OUTF="$SCRATCH/out.txt"
CODE=0
M="" P="" L="" WT="" BASE="" RUNDIR=""

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

finish() {
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  [ "$TOTAL_FAIL" -eq 0 ]
  exit $?
}

g() { git -c user.name=t -c user.email=t@example.com "$@"; }

put() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "$2" >"$1"
}

REAL_LOGS="games/one/CHANGELOG.md games/one/CHANGELOG games/one/changelog.txt games/one/CHANGELOG.markdown"

mk_fx() {
  local f
  M=$(mktemp -d -p "$SCRATCH")
  g -C "$M" init -q -b main
  put "$M/.gitignore" $'.workflows/\n.artifacts/'
  put "$M/docs/changelog" $'line1 base\nline2'
  put "$M/docs/games/one/CHANGELOG.md" $'one base\ntwo'
  put "$M/docs/games/two/CHANGELOG.md" "linked"
  for f in $REAL_LOGS games/three/CHANGELOG.md; do
    put "$M/$f" "real base"
  done
  put "$M/games/four/notes.md" "no changelog here"
  mkdir -p "$M/games/two"
  ln -s ../../docs/games/two/CHANGELOG.md "$M/games/two/CHANGELOG.md"
  put "$M/src/changelog.ts" "export const x = 1;"
  put "$M/src/changelog/page.md" "page"
  g -C "$M" add .gitignore docs games src
  g -C "$M" commit -q -m init
  mkdir -p "$M/.workflows"
  P="$M/.workflows/run"
  L="$M/.workflows/run-l1"
  g -C "$M" worktree add -q -b feature/run "$P" >/dev/null 2>&1
  g -C "$M" worktree add -q -b feature/run-l1 "$L" feature/run >/dev/null 2>&1
  mkdir -p "$P/.artifacts/lanes"
  printf -- '# Progress log\n\n- Stage: build\n- Base: main\n\n## Gates\n- none\n' >"$P/.artifacts/progress-log.md"
}

mk_conflict_fx() {
  mk_fx
  put "$L/docs/games/one/CHANGELOG.md" $'one lane\ntwo'
  put "$L/games/three/CHANGELOG.md" "real lane"
  g -C "$L" add docs games
  g -C "$L" commit -q -m lane
  put "$M/docs/games/one/CHANGELOG.md" $'one main\ntwo'
  put "$M/games/three/CHANGELOG.md" "real main"
  g -C "$M" add docs games
  g -C "$M" commit -q -m main-side
  g -C "$M" update-ref refs/remotes/origin/main main
  g -C "$L" merge -q --no-edit origin/main >/dev/null 2>&1
  return 0
}

control() {
  if g -C "$L" ls-files -u | grep -qF -- "$1"; then
    pass "control: $1 is in conflict"
  else
    fail "control: $1 is in conflict" "ls-files -u: $(g -C "$L" ls-files -u | head -c 300)"
  fi
}

sw() {
  local tool="$1" at="$2" path="$3" cwd="${4:-$L}"
  printf '{"tool_name":"%s","file_path":"%s","cwd":"%s","agent_type":"%s","agent_id":"a1"}' \
    "$tool" "$path" "$cwd" "$at" | "$SW" >"$OUTF" 2>"$ERRF"
  CODE=$?
}

chk() {
  if [ "$CODE" -eq "$2" ]; then
    pass "$1"
  else
    fail "$1" "code=$CODE want=$2 err=$(head -c 300 "$ERRF")"
  fi
}

# Paths are stripped first so the file name itself cannot satisfy the match.
chk_message() {
  local name="$1" rel="$2" msg
  msg=$(cat "$ERRF")
  msg=${msg//"$L/$rel"/}
  msg=${msg//"$rel"/}
  if [ "$CODE" -eq 2 ] && grep -qi 'changelog' <<<"$msg" && grep -qi 'docs' <<<"$msg"; then
    pass "$name"
  else
    fail "$name" "code=$CODE msg=$(head -c 300 <<<"$msg")"
  fi
}

ptg() {
  local at="$1" at_dir="$2" ident=""
  [ -n "$at" ] && ident=",\"agent_type\":\"$at\",\"agent_id\":\"a1\""
  (cd "$at_dir" && printf '{"cwd":"%s","tool_name":"Bash"%s}' "$at_dir" "$ident" | "$PTG") >"$OUTF" 2>"$ERRF"
  CODE=$?
}

echo "== A. real changelog outside docs, lane worktree =="
mk_fx
for role in builder coder; do
  for tool in Write Edit; do
    for rel in $REAL_LOGS; do
      sw "$tool" "$role" "$L/$rel"
      chk "[RED] $role $tool of real $rel refused" 2
      chk_message "[RED] $role $tool of $rel: message names changelog and docs" "$rel"
    done
  done
  for rel in games/four/CHANGELOG.md games/four/ChangeLog.rst games/four/changelog.adoc games/four/CHANGELOG.asciidoc; do
    sw Write "$role" "$L/$rel"
    chk "[RED] $role Write of new $rel refused" 2
  done
done

echo "== B. written rule and documenter skill =="
bullet=$(awk '
  /^- \*\*Changelogs live in the docs root\.\*\*/ { on = 1; print; next }
  on && /^[[:space:]]+[^[:space:]]/ { print; next }
  { on = 0 }
' "$DOC_FORMAT")

has() {
  if [ -n "$2" ] && grep -qiE -- "$3" <<<"$2"; then
    pass "$1"
  else
    fail "$1" "no match for [$3] in: $(head -c 300 <<<"$2")"
  fi
}

has "[RED] doc-format has the changelog bullet" "$bullet" 'Changelogs live in the docs root\.'
has "[RED] doc-format bullet: anywhere else" "$bullet" 'anywhere else'
has "[RED] doc-format bullet: only a symlink" "$bullet" 'only a symlink'
has "[RED] doc-format bullet: only the documenter writes them" "$bullet" 'only the documenter writes'
has "[RED] doc-format bullet: builder only for a merge conflict" "$bullet" 'builder.*only.*merge conflict'

step() {
  awk -v n="$1" '
    function marker(k) { return "^(#+[ \t]+)?([*][*])?(Step[ \t]+)?" k "([.):]|[ \t]+[^a-zA-Z0-9 \t])" }
    !on && $0 ~ marker(n) { on = 1; print; next }
    on && ($0 ~ marker(n + 1) || /^## /) { exit }
    on { print }
  ' "$DOC_SKILL" | tr '\n' ' '
}

step5=$(step 5)
step6=$(step 6)
has "[GREEN] control: document-local step 5 found (symlink step)" "$step5" 'link'
has "[GREEN] control: document-local step 6 found (changelog step)" "$step6" 'changelog'
has "[RED] step 5 covers a real changelog" "$step5" 'changelog'
has "[RED] step 5 moves it into its mirrored docs folder" "$step5" 'mov'
has "[RED] step 6 names the mirrored docs folder" "$step6" 'mirror'
has "[RED] step 6 covers a project's own changelog" "$step6" "(project|app|package)('s)? own|own changelog|project's"

echo "== C. PR check =="
new_pr_fx() {
  WT=$(mktemp -d -p "$SCRATCH")
  RUNDIR=$(mktemp -d -p "$SCRATCH")
  mkdir -p "$RUNDIR/reports"
  g -C "$WT" init -q -b main
  put "$WT/docs/changelog" "base"
  put "$WT/docs/games/two/CHANGELOG.md" "base"
}

pr_base() {
  g -C "$WT" add -A
  g -C "$WT" commit -q -m base
  BASE=$(g -C "$WT" rev-parse HEAD)
}

pr_run() {
  g -C "$WT" add -A
  g -C "$WT" commit -q -m change
  "$VRS" "$WT" "$BASE" "$RUNDIR" </dev/null >"$OUTF" 2>"$ERRF"
  CODE=$?
}

pr_ok() {
  if [ "$CODE" -eq 0 ] && grep -qF 'OK:' "$OUTF" && ! grep -qF 'UNCLAIMED' "$OUTF"; then
    pass "$1"
  else
    fail "$1" "code=$CODE out=$(head -c 300 "$OUTF") err=$(head -c 300 "$ERRF")"
  fi
}

new_pr_fx
put "$WT/docs/games/one/CHANGELOG.md" "base"
pr_base
put "$WT/docs/changelog" "changed"
put "$WT/docs/games/one/CHANGELOG.md" "changed"
pr_run
pr_ok "[GREEN] PR check: docs changelogs changed with no claim is OK"

new_pr_fx
put "$WT/games/one/CHANGELOG.md" "real"
pr_base
mkdir -p "$WT/docs/games/one"
mv "$WT/games/one/CHANGELOG.md" "$WT/docs/games/one/CHANGELOG.md"
ln -s ../../docs/games/one/CHANGELOG.md "$WT/games/one/CHANGELOG.md"
pr_run
pr_ok "[GREEN] PR check: changelog moved into docs and linked is OK"

new_pr_fx
put "$WT/games/one/CHANGELOG.md" "real"
pr_base
put "$WT/games/one/CHANGELOG.md" "changed"
pr_run
if [ "$CODE" -eq 1 ] && grep -qF 'UNCLAIMED: games/one/CHANGELOG.md' "$OUTF"; then
  pass "[GREEN] PR check: unclaimed real changelog change is UNCLAIMED"
else
  fail "[GREEN] PR check: unclaimed real changelog change is UNCLAIMED" "code=$CODE out=$(head -c 300 "$OUTF")"
fi

echo "== C. docs root and link, no merge =="
mk_fx
for role in builder coder; do
  for rel in docs/changelog docs/games/one/CHANGELOG.md; do
    for tool in Write Edit; do
      sw "$tool" "$role" "$L/$rel"
      chk "[GREEN] $role $tool of $rel with no merge refused" 2
    done
  done
done
sw Write builder "$L/games/two/CHANGELOG.md"
chk "[GREEN] builder Write through a link into the docs root refused" 2

echo "== C. conflict during a base merge =="
mk_conflict_fx
control docs/games/one/CHANGELOG.md
control games/three/CHANGELOG.md
sw Write builder "$L/docs/games/one/CHANGELOG.md"
chk "[GREEN] builder Write of conflicted docs changelog allowed" 0
for role in builder coder; do
  for tool in Write Edit; do
    sw "$tool" "$role" "$L/games/three/CHANGELOG.md"
    chk "[GREEN] $role $tool of conflicted real changelog outside docs allowed" 0
  done
done
sw Write builder "$L/games/one/CHANGELOG.md"
chk "[RED] builder Write of a non-conflicted real changelog during the merge refused" 2

echo "== contract-tester =="
mk_fx
sw Write contract-tester "$L/games/one/CHANGELOG.md"
chk "[RED] contract-tester Write of real games/one/CHANGELOG.md refused" 2

echo "== C. names that are not changelogs =="
for role in builder coder; do
  for rel in src/changelog.ts src/changelog/page.md; do
    sw Write "$role" "$L/$rel"
    chk "[GREEN] $role Write of $rel allowed" 0
  done
done

echo "== C. documenter in the parent worktree =="
mk_fx
for rel in docs/changelog docs/games/one/CHANGELOG.md; do
  sw Write documenter "$P/$rel" "$P"
  chk "[GREEN] documenter Write of $rel allowed" 0
done
sw Write documenter "$P/games/one/CHANGELOG.md" "$P"
chk "[GREEN] documenter Write of real changelog outside docs refused" 2

mv "$P/games/three/CHANGELOG.md" "$SCRATCH/three.md"
mkdir -p "$P/docs/games/three"
mv "$SCRATCH/three.md" "$P/docs/games/three/CHANGELOG.md"
ln -s ../../docs/games/three/CHANGELOG.md "$P/games/three/CHANGELOG.md"
ptg documenter "$P"
chk "[GREEN] parent-tree-guard does not blame the documenter's move" 0
ptg "" "$P"
chk "[GREEN] parent-tree-guard does not blame the orchestrator's next command" 0

put "$L/docs/changelog" "lane edit"
ptg builder "$L"
chk "[GREEN] control: parent-tree-guard does flag a builder docs change" 2

finish
