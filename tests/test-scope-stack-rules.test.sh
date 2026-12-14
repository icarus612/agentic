#!/usr/bin/env bash
# Contract test for affected-only test scoping in the godot, vitest and svelte stack rules.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_RULE="$REPO_ROOT/tool-based/godot/rules/godot-affected-tests.md"
GODOT_AGENTS="$REPO_ROOT/tool-based/godot/AGENTS.md"
VITEST_RULE="$REPO_ROOT/tool-based/vitest/rules/vitest-changed-tests.md"
VITEST_AGENTS="$REPO_ROOT/tool-based/vitest/AGENTS.md"
SVELTE_RULE="$REPO_ROOT/tool-based/svelte/rules/component-testing.md"

PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

check() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}

has() { grep -qF -- "$2" "$1"; }
lacks() { ! grep -qF -- "$2" "$1"; }

SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT

for f in "$GODOT_RULE" "$GODOT_AGENTS" "$VITEST_RULE" "$VITEST_AGENTS" "$SVELTE_RULE"; do
  check "exists: ${f#"$REPO_ROOT"/}" test -f "$f"
done

FORBIDDEN=(
  'once, at integration'
  'before a PR goes ready'
  'full suite passes'
  'before the PR is marked ready'
)

CONTROL="$SCRATCH/control.md"
printf '%s\n' "${FORBIDDEN[@]}" >"$CONTROL"
for phrase in "${FORBIDDEN[@]}"; do
  check "positive control hits: $phrase" has "$CONTROL" "$phrase"
done

for f in "$VITEST_RULE" "$VITEST_AGENTS" "$SVELTE_RULE"; do
  for phrase in "${FORBIDDEN[@]}"; do
    check "${f#"$REPO_ROOT"/} lacks: $phrase" lacks "$f" "$phrase"
  done
done

frontmatter() { awk 'NR==1 && $0!="---" {exit 1} NR>1 && $0=="---" {exit 0} NR>1 {print} END{}' "$1"; }

fm_has_line() {
  local f="$1" re="$2"
  frontmatter "$f" | grep -Eq -- "$re"
}

check "godot rule opens with --- fence" test "$(head -n1 "$GODOT_RULE" 2>/dev/null)" = "---"
check "godot rule frontmatter closes" frontmatter "$GODOT_RULE"
check "godot rule frontmatter name" fm_has_line "$GODOT_RULE" '^name:[[:space:]]*godot-affected-tests[[:space:]]*$'
check "godot rule frontmatter description" fm_has_line "$GODOT_RULE" '^description:[[:space:]]*[^[:space:]]'
check "godot rule frontmatter domain" fm_has_line "$GODOT_RULE" '^domain:[[:space:]]*godot[[:space:]]*$'

check "godot rule contains -a" grep -Eq -- '(^|[^A-Za-z0-9_-])-a([^A-Za-z0-9_-]|$)' "$GODOT_RULE"
check "godot rule contains runtest.sh" has "$GODOT_RULE" 'runtest.sh'
check "godot rule mentions selector" grep -qi -- 'selector' "$GODOT_RULE"
check "godot rule mentions test-scope" has "$GODOT_RULE" 'test-scope'
check "godot AGENTS names godot-affected-tests" has "$GODOT_AGENTS" 'godot-affected-tests'

unnegated_full_suite() {
  grep -iE -- 'run the (full|whole)' "$1" | grep -ivE -- "never|not|n't"
}

NEG_CONTROL="$SCRATCH/neg.md"
printf 'Run the full suite at the end.\nNever run the whole suite.\nDo not run the full suite.\n' >"$NEG_CONTROL"
check "full-suite control: unnegated line detected" unnegated_full_suite "$NEG_CONTROL"
if [ "$(unnegated_full_suite "$NEG_CONTROL" | wc -l)" -eq 1 ]; then
  ok "full-suite control: negated lines filtered"
else
  bad "full-suite control: negated lines filtered"
fi
check "godot rule has no unnegated run-the-full/whole" bash -c '! grep -iE -- "run the (full|whole)" "$1" | grep -ivE -- "never|not|n'"'"'t" | grep -q .' _ "$GODOT_RULE"

for tok in '--changed' 'related'; do
  check "vitest rule names $tok" has "$VITEST_RULE" "$tok"
  check "vitest AGENTS names $tok" has "$VITEST_AGENTS" "$tok"
done
check "vitest rule mentions CI" has "$VITEST_RULE" 'CI'

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
