#!/usr/bin/env bash
# Contract test for the turbo / pnpm-workspace affected-checks rules and their layer indexes.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TB="$REPO_ROOT/tool-based"
CACHE_RULE="$TB/turbo/rules/turbo-worktree-cache.md"
TURBO_RULE="$TB/turbo/rules/turbo-affected-checks.md"
PNPM_RULE="$TB/typescript/rules/pnpm-workspace-affected-checks.md"
VITEST_RULE="$TB/vitest/rules/vitest-changed-tests.md"
TURBO_AGENTS="$TB/turbo/AGENTS.md"
TS_AGENTS="$TB/typescript/AGENTS.md"
VITEST_AGENTS="$TB/vitest/AGENTS.md"
TB_AGENTS="$TB/AGENTS.md"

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
rel() { printf '%s' "${1#"$REPO_ROOT"/}"; }

SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT

NEW_RULES=("$CACHE_RULE" "$TURBO_RULE" "$PNPM_RULE")
ALL_FILES=("${NEW_RULES[@]}" "$VITEST_RULE" "$TURBO_AGENTS" "$TS_AGENTS" "$VITEST_AGENTS" "$TB_AGENTS")

for f in "${ALL_FILES[@]}"; do
  check "exists: $(rel "$f")" test -f "$f"
done

frontmatter() { awk 'NR==1 && $0!="---" {exit 1} NR>1 && $0=="---" {exit 0} NR>1 {print}' "$1"; }
fm_has_line() { frontmatter "$1" | grep -Eq -- "$2"; }

FM_CONTROL="$SCRATCH/fm.md"
printf -- '---\nname: sample\ndescription: some text\ndomain: turbo\n---\nbody\n' >"$FM_CONTROL"
check "frontmatter control: name hit" fm_has_line "$FM_CONTROL" '^name:[[:space:]]*sample[[:space:]]*$'
check "frontmatter control: description hit" fm_has_line "$FM_CONTROL" '^description:[[:space:]]*[^[:space:]]'
check "frontmatter control: domain hit" fm_has_line "$FM_CONTROL" '^domain:[[:space:]]*turbo[[:space:]]*$'

frontmatter_checks() {
  local f="$1" domain="$2" name
  name="$(basename "$f" .md)"
  check "$name opens with --- fence" test "$(head -n1 "$f" 2>/dev/null)" = "---"
  check "$name frontmatter closes" frontmatter "$f"
  check "$name frontmatter name" fm_has_line "$f" "^name:[[:space:]]*${name}[[:space:]]*\$"
  check "$name frontmatter description" fm_has_line "$f" '^description:[[:space:]]*[^[:space:]]'
  check "$name frontmatter domain" fm_has_line "$f" "^domain:[[:space:]]*${domain}[[:space:]]*\$"
}

frontmatter_checks "$CACHE_RULE" turbo
frontmatter_checks "$TURBO_RULE" turbo
frontmatter_checks "$PNPM_RULE" typescript
check "vitest rule frontmatter domain" fm_has_line "$VITEST_RULE" '^domain:[[:space:]]*vitest[[:space:]]*$'

contains_all() {
  local f="$1" tok
  shift
  for tok in "$@"; do
    check "$(rel "$f") contains: $tok" has "$f" "$tok"
  done
}

contains_all "$CACHE_RULE" 'cacheDir' 'worktree' '2.8' 'absolute' 'turbo.json'
contains_all "$TURBO_RULE" "--filter='...[<parent>]'" '!<pkg>' 'typecheck' 'lint' 'test' 'vitest-changed-tests' 'turbo.json'
contains_all "$PNPM_RULE" 'pnpm-workspace.yaml' 'turbo.json' 'turbo-affected-checks' "--filter '...[<parent>]'" '!<pkg>' 'typecheck' 'lint' 'test' 'vitest-changed-tests'
contains_all "$VITEST_RULE" 'turbo-affected-checks' 'pnpm-workspace-affected-checks' '<parent>'

never_add_turbo() { grep -qiE -- 'never[[:space:]]+add[[:space:]]+turbo' "$1"; }
NAT_CONTROL="$SCRATCH/nat.md"
printf 'Never ADD turbo to a project.\n' >"$NAT_CONTROL"
check "never-add-turbo control hits" never_add_turbo "$NAT_CONTROL"
NAT_MISS="$SCRATCH/nat-miss.md"
printf 'Add turbo freely.\n' >"$NAT_MISS"
check "never-add-turbo control misses plain text" bash -c '! grep -qiE -- "never[[:space:]]+add[[:space:]]+turbo" "$1"' _ "$NAT_MISS"
check "turbo-affected-checks has never-add-turbo line" never_add_turbo "$TURBO_RULE"
check "pnpm-workspace-affected-checks has never-add-turbo line" never_add_turbo "$PNPM_RULE"

unnegated_add_turbo() { grep -iE -- 'add turbo' "$1" | grep -ivE -- 'never'; }
PM_RE='(^|[^[:alnum:]_-])(npm|yarn) '
unnegated_pm() { grep -E -- "$PM_RE" "$1" | grep -ivE -- 'never|not'; }

NEG_CONTROL="$SCRATCH/neg.md"
printf 'Add turbo to the repo.\nNever add turbo.\nRun npm install.\nUse yarn add foo.\nDo not use npm run.\nNever use yarn here.\n' >"$NEG_CONTROL"
check "add-turbo control: unnegated detected" unnegated_add_turbo "$NEG_CONTROL"
check "pm control: unnegated detected" unnegated_pm "$NEG_CONTROL"
[ "$(unnegated_add_turbo "$NEG_CONTROL" | wc -l)" -eq 1 ] && ok "add-turbo control: negated filtered" || bad "add-turbo control: negated filtered"
[ "$(unnegated_pm "$NEG_CONTROL" | wc -l)" -eq 2 ] && ok "pm control: negated filtered" || bad "pm control: negated filtered"
PNPM_CONTROL="$SCRATCH/pnpm.md"
printf 'pnpm exec turbo run lint\nRun pnpm install.\n' >"$PNPM_CONTROL"
check "pm control: pnpm lines not flagged" bash -c '! grep -E -- "$2" "$1" | grep -q .' _ "$PNPM_CONTROL" "$PM_RE"

for f in "${NEW_RULES[@]}"; do
  check "$(rel "$f") has no unnegated 'add turbo'" bash -c '! { test -f "$1" && grep -iE -- "add turbo" "$1" | grep -ivE -- "never" | grep -q .; } || test ! -f "$1"' _ "$f"
  check "$(rel "$f") has no unnegated npm/yarn use" bash -c '! { test -f "$1" && grep -E -- "$2" "$1" | grep -ivE -- "never|not" | grep -q .; } || test ! -f "$1"' _ "$f" "$PM_RE"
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
for f in "${NEW_RULES[@]}" "$VITEST_RULE" "$VITEST_AGENTS"; do
  for phrase in "${FORBIDDEN[@]}"; do
    check "$(rel "$f") lacks: $phrase" lacks "$f" "$phrase"
  done
done

check "turbo AGENTS names turbo-worktree-cache" has "$TURBO_AGENTS" 'turbo-worktree-cache'
check "turbo AGENTS names turbo-affected-checks" has "$TURBO_AGENTS" 'turbo-affected-checks'
check "typescript AGENTS names pnpm-workspace-affected-checks" has "$TS_AGENTS" 'pnpm-workspace-affected-checks'
check "vitest AGENTS names turbo-affected-checks" has "$VITEST_AGENTS" 'turbo-affected-checks'
check "vitest AGENTS names pnpm-workspace-affected-checks" has "$VITEST_AGENTS" 'pnpm-workspace-affected-checks'
check "tool-based AGENTS row names turbo-worktree-cache" grep -Eq -- '^\|.*turbo-worktree-cache' "$TB_AGENTS"

TABLE_CONTROL="$SCRATCH/table.md"
printf '| turbo | `turbo-worktree-cache` | note |\n' >"$TABLE_CONTROL"
check "table-row control hits" grep -Eq -- '^\|.*turbo-worktree-cache' "$TABLE_CONTROL"

check "this script passes bash -n" bash -n "${BASH_SOURCE[0]}"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
