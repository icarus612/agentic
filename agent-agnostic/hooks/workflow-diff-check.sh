#!/usr/bin/env bash
# workflow-diff-check.sh — Stop/SubagentStop gate for dae-pipeline worktrees.
#
# Simplified replacement for the record-changed.sh + test-changed.sh pair:
# the workflow runs on a dedicated worktree branch, so changed files come
# straight from git diff (committed since base + staged + unstaged) — no
# per-session state, no locking, no PostToolUse recorder.
#
# Wired globally (Stop hook in settings.json), self-scoped to a dae run by
# the run detection below (`find_parent_worktree`, via dae-run-detect.sh) — inert on a builder lane.
#
# EXIT CODES
#   0 - checks passed, nothing changed, nothing runnable, or a look-only run
#       (never blocks for infrastructure reasons)
#   2 - test failures on changed files; stderr tells Claude what to fix
#
# No jq dependency; fields are grepped from the flat JSON payload.
set -uo pipefail

payload=$(cat)

sfield() { # flat "name":"value"
  printf '%s' "$payload" \
    | grep -oE "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" \
    | head -1 | sed -E "s/\"$1\"[[:space:]]*:[[:space:]]*\"(.*)\"$/\1/"
}
bfield() { # flat "name":true|false -> the bool token
  printf '%s' "$payload" \
    | grep -oE "\"$1\"[[:space:]]*:[[:space:]]*(true|false)" \
    | head -1 | grep -oE "(true|false)"
}

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$hookdir/dae-run-detect.sh"

# find_parent_worktree <start-path>
# Prints the enclosing dae run parent worktree's path, or returns 1.
find_parent_worktree() {
  local dir left=0
  dir=$(realpath -m -- "$1" 2>/dev/null) || dir="$1"
  while [ -n "$dir" ]; do
    if [ "$(dae_worktree_kind "$dir")" = "parent" ] || { [ "$left" = 0 ] && dae_main_marker "$dir"; }; then
      printf '%s\n' "$dir"
      return 0
    fi
    dae_linked_worktree "$dir" && left=1
    [ "$dir" = "/" ] && break
    dir=$(dirname -- "$dir")
  done
  return 1
}

# Avoid the Stop-hook loop cap: if we already blocked once, let the stop proceed.
[ "$(bfield stop_hook_active)" = "true" ] && exit 0

cwd=$(sfield cwd)
{ [ -n "$cwd" ] && [ -d "$cwd" ]; } || cwd="$PWD"
parent=$(find_parent_worktree "$cwd") || exit 0
if record=$(dae_run_read "$(sfield session_id)"); then
  [ "$(printf '%s\n' "$record" | dae_run_get MODE)" = "look-only" ] && exit 0
fi
cd "$cwd" || exit 0
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root"

# --- changed files: committed-since-base + staged + unstaged + untracked ---
run_base() {
  local log="$parent/.artifacts/progress-log.md" name="" gcd
  if [ -f "$log" ]; then
    name=$(awk '/^## /{exit} /^- Base:/{sub(/^- Base:[ \t]*/,""); print; exit}' "$log" 2>/dev/null) || name=""
    name="${name//\`/}"
    name="${name#"${name%%[![:space:]]*}"}"
    name="${name%"${name##*[![:space:]]}"}"
  fi
  if [ -z "$name" ]; then
    gcd=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
    name=$("$hookdir/resolve-config.sh" CLAUDE_BASE_BRANCH --base-branch-default \
      --root "$(dirname -- "$gcd")" 2>/dev/null) || return 1
  fi
  case "$name" in "" | -*) return 1 ;; esac
  if git rev-parse --verify -q "origin/$name" >/dev/null 2>&1; then printf '%s\n' "origin/$name"
  elif git rev-parse --verify -q "$name" >/dev/null 2>&1; then printf '%s\n' "$name"
  else return 1
  fi
}
base=$(run_base) || base=""

# while-read instead of mapfile: macOS system bash is 3.2, which lacks mapfile.
changed=()
while IFS= read -r line; do changed+=("$line"); done < <(
  {
    if [ -n "$base" ]; then
      mb=$(git merge-base "$base" HEAD 2>/dev/null) && git diff --name-only "$mb" 2>/dev/null
    fi
    git diff --name-only
    git diff --name-only --cached
    git ls-files --others --exclude-standard
  } | sort -u | grep -v '^$'
)
[ ${#changed[@]} -eq 0 ] && exit 0

# Keep only files that still exist (renames/deletes drop out).
js=(); go=(); py=()
for f in "${changed[@]}"; do
  [ -f "$f" ] || continue
  case "$f" in
    *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs|*.svelte) js+=("$f") ;;
    *.go)                                       go+=("$f") ;;
    *.py)                                       py+=("$f") ;;
  esac
done

fail=0
report=""
add_fail() { report+="── $1 ──"$'\n'"$2"$'\n'; fail=1; }

# ---- JavaScript / TypeScript: vitest related ------------------------------
if [ ${#js[@]} -gt 0 ] && [ -x "$root/node_modules/.bin/vitest" ]; then
  out=$("$root/node_modules/.bin/vitest" related --run "${js[@]}" 2>&1) \
    || add_fail "vitest ($root)" "$(printf '%s\n' "$out" | tail -30)"
fi
# No local vitest → nothing to run; stay silent (don't block the stop).

# ---- Go: go test per nearest go.mod, on the packages of changed files -----
# nearest_go_mod <repo-relative-dir>: prints the module dir (relative, "." for
# the root), walking up to and never above $root; returns 1 when none.
nearest_go_mod() {
  local d=$1
  while :; do
    [ -f "$d/go.mod" ] && { printf '%s\n' "$d"; return 0; }
    [ "$d" = "." ] && return 1
    d=$(dirname -- "$d")
  done
}
if [ ${#go[@]} -gt 0 ] && command -v go >/dev/null 2>&1; then
  pairs=""
  for f in "${go[@]}"; do
    pd=$(dirname -- "$f")
    mod=$(nearest_go_mod "$pd") || continue
    if [ "$mod" = "." ]; then rel="./$pd"
    elif [ "$pd" = "$mod" ]; then rel="."
    else rel="./${pd#"$mod"/}"; fi
    pairs+="$mod"$'\t'"$rel"$'\n'
  done
  pairs=$(printf '%s' "$pairs" | sort -u)
  mods=$(printf '%s\n' "$pairs" | cut -f1 | grep -v '^$' | sort -u)
  while IFS= read -r mod; do
    [ -n "$mod" ] || continue
    pkgs=()
    while IFS= read -r line; do pkgs+=("$line"); done \
      < <(printf '%s\n' "$pairs" | awk -F'\t' -v m="$mod" '$1 == m { print $2 }')
    if [ "$mod" = "." ]; then label="$root"; else label="$root/$mod"; fi
    out=$(cd "$root/$mod" && go test "${pkgs[@]}" 2>&1) \
      || add_fail "go test ($label)" "$(printf '%s\n' "$out" | tail -30)"
  done <<< "$mods"
fi

# ---- Python: pytest on changed test files / dirs of changed sources -------
# Tests may sit inside, beside, or at the root of a package - hence the walk up.
if [ ${#py[@]} -gt 0 ]; then
  pyrun=""
  if command -v pytest >/dev/null 2>&1; then pyrun="pytest"
  elif command -v python >/dev/null 2>&1 && python -m pytest --version >/dev/null 2>&1; then pyrun="python -m pytest"; fi
  if [ -n "$pyrun" ]; then
    # depth 2 catches both loose test files and a tests/ subdir one level down.
    dir_has_tests() {
      [ -n "$(find "$1" -maxdepth 2 \( -name 'test_*.py' -o -name '*_test.py' \) \
              -print -quit 2>/dev/null)" ]
    }
    # Nearest enclosing tests dir, walking up to and including the repo root.
    nearest_test_dir() {
      d=$1
      while :; do
        for c in "$d/tests" "$d/test"; do
          if [ -d "$c" ]; then printf '%s' "${c#./}"; return 0; fi
        done
        [ "$d" = "." ] && return 1
        d=$(dirname "$d")
      done
    }
    targets=()
    for f in "${py[@]}"; do
      b=$(basename "$f")
      case "$b" in
        test_*.py|*_test.py) targets+=("$f") ;;
        *)
          d=$(dirname "$f")
          if dir_has_tests "$d"; then
            targets+=("$d")
          elif t=$(nearest_test_dir "$d"); then
            targets+=("$t")
          fi
          # Nothing above it holds tests -> nothing runnable; add no target.
          ;;
      esac
    done
    if [ ${#targets[@]} -gt 0 ]; then
      uniq_targets=()
      while IFS= read -r line; do uniq_targets+=("$line"); done \
        < <(printf '%s\n' "${targets[@]}" | sort -u)
      targets=("${uniq_targets[@]}")
      # Drop a file target already covered by a directory target, or pytest
      # collects it twice and reports one failure as two.
      final=()
      for t in "${targets[@]}"; do
        skip=""
        if [ -f "$t" ]; then
          for u in "${targets[@]}"; do
            [ -d "$u" ] || continue
            case "$t" in "$u"/*) skip=1; break ;; esac
          done
        fi
        [ -n "$skip" ] || final+=("$t")
      done
      targets=("${final[@]}")
      out=$($pyrun -q "${targets[@]}" 2>&1); rc=$?
      # rc 5 is pytest's "no tests collected" - nothing runnable, not a failure.
      if [ "$rc" -ne 0 ] && [ "$rc" -ne 5 ]; then
        add_fail "pytest ($root)" "$(printf '%s\n' "$out" | tail -30)"
      fi
    fi
  fi
fi

if [ "$fail" -ne 0 ]; then
  {
    echo "Tests are failing on this workflow branch's changed files — fix before stopping:"
    echo
    printf '%s' "$report"
  } >&2
  exit 2
fi

exit 0
