#!/usr/bin/env bash
# resolve-scratch.sh — resolve the report scratch dir for a ship: chat run.
#
# SYNOPSIS
#   resolve-scratch.sh --slug <slug> [--runid <id>] [--root <path>]
#   resolve-scratch.sh --release <notes-folder>
#
# DESCRIPTION
#   A `ship: chat` report run has no branch and no worktree, therefore no
#   run dir (agent-agnostic/skills/dae/report.md). Its explore map, committee
#   claim files, and report land in a scratch dir instead, resolved across
#   three rungs, first hit wins:
#     1. CLAUDE_SCRATCH_DIR, read via resolve-config.sh (the four-scope
#        settings chain), normalized to an absolute path.
#     2. Inside a git repo: <main-checkout-root>/.artifacts/reports/.
#     3. Otherwise: ${XDG_CACHE_HOME:-$HOME/.cache}/dae/reports/.
#   Every resolved path is suffixed <slug>-<runid>, where <runid> defaults
#   to a per-process-unique id ($(date +%Y%m%d-%H%M%S)-$$) so the same
#   question run twice concurrently, or the same question run from two
#   different repos, never collide on the same directory — the two live
#   bugs this script replaces prose with code to fix. --runid lets a test
#   pin an exact path; it is not for orchestrator use.
#   No jq dependency: the settings chain is read by resolve-config.sh,
#   which uses only awk/sed/grep against Claude Code's flat env block.
#   Creating the marker first seeds .artifacts/scratch-baseline (hash + path
#   of each dirty file) for parent-tree-guard.sh; --release removes it too.
#   --release removes the folder's .live, then the scratch marker once no
#   other run holds one. Notes are kept; always exits 0.
#
# EXIT CODES
#   0 - resolved and created (path on stdout; resolution source on stderr)
#   1 - bad usage, or the directory could not be created
set -uo pipefail

err() { echo "resolve-scratch: $*" >&2; exit 1; }

slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g'
}

slug_raw=""; have_slug=0
runid=""; have_runid=0
root=""
release_dir=""; have_release=0

while [ $# -gt 0 ]; do
  case "$1" in
    --slug)
      [ $# -ge 2 ] || err "--slug requires a value"
      slug_raw="$2"; have_slug=1; shift 2 ;;
    --runid)
      [ $# -ge 2 ] || err "--runid requires a value"
      runid="$2"; have_runid=1; shift 2 ;;
    --root)
      [ $# -ge 2 ] || err "--root requires a value"
      root="$2"; shift 2 ;;
    --release)
      [ $# -ge 2 ] || err "--release requires a notes folder"
      release_dir="$2"; have_release=1; shift 2 ;;
    -*) err "unknown flag: $1" ;;
    *) err "unexpected argument: $1 (usage: resolve-scratch.sh --slug <slug> [--runid <id>] [--root <path>] | --release <notes-folder>)" ;;
  esac
done

marker_first_line="# Chat/report scratch marker"

release_scratch() {
  local dir="$1" probe top reports other d first
  [ -n "$dir" ] || return 0
  [ -d "$dir" ] || return 0
  dir=$(cd "$dir" 2>/dev/null && pwd -P) || return 0
  probe="$dir"
  top=$(git -C "$probe" rev-parse --show-toplevel 2>/dev/null) || return 0
  top=$(cd "$top" 2>/dev/null && pwd -P) || return 0
  reports="$top/.artifacts/reports"
  case "$dir" in
    "$reports"/*) ;;
    *) return 0 ;;
  esac
  if [ -f "$dir/.live" ] && [ ! -L "$dir/.live" ]; then
    rm -f "$dir/.live" 2>/dev/null || true
  fi
  other=0
  for d in "$reports"/*/; do
    [ -d "$d" ] || continue
    if [ -f "${d}.live" ] && [ ! -L "${d}.live" ]; then other=1; break; fi
  done
  [ "$other" = 0 ] || return 0
  marker_log="$top/.artifacts/progress-log.md"
  if [ -f "$marker_log" ] && [ ! -L "$marker_log" ]; then
    first=$(head -n 1 "$marker_log" 2>/dev/null) || return 0
    if [ "$first" = "$marker_first_line" ]; then
      rm -f "$marker_log" 2>/dev/null
      if [ -f "$top/.artifacts/scratch-baseline" ] && [ ! -L "$top/.artifacts/scratch-baseline" ]; then
        rm -f "$top/.artifacts/scratch-baseline" 2>/dev/null || true
      fi
    fi
  fi
  return 0
}

source "$(dirname "${BASH_SOURCE[0]}")/dae-run-detect.sh"

# seed_baseline <repo-root> <baseline-file>: one "<content-hash> <abs-path>" line per dirty path.
seed_baseline() {
  local root="$1" out="$2" status line abs path hash
  status=$(git -C "$root" -c core.quotePath=false status --porcelain -uall 2>/dev/null) || return 1
  mkdir -p "$(dirname "$out")" || return 1
  rm -f "$out" || return 1
  : > "$out" || return 1
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    path=$(dae_porcelain_path "$line") || continue
    abs=$(dae_porcelain_abs "$root" "$line") || continue
    hash=$(dae_content_hash "$root/$path")
    case "$hash" in "" | absent) continue ;; esac
    printf '%s %s\n' "$hash" "$abs" >> "$out"
  done <<< "$status"
}

if [ "$have_release" = 1 ]; then
  release_scratch "$release_dir"
  exit 0
fi

[ "$have_slug" = 1 ] || err "--slug is required (usage: resolve-scratch.sh --slug <slug> [--runid <id>] [--root <path>] | --release <notes-folder>)"
slug=$(slugify "$slug_raw")
[ -n "$slug" ] || err "--slug produced an empty slug"

if [ "$have_runid" = 1 ]; then
  [ -n "$runid" ] || err "--runid must not be empty"
  case "$runid" in
    */*) err "--runid must be a single path segment (no '/')" ;;
  esac
else
  runid="$(date +%Y%m%d-%H%M%S)-$$"
fi

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# --- is cwd inside a git repo, and if so its MAIN checkout root ------------
# --git-common-dir, not --show-toplevel: from inside a linked worktree,
# --show-toplevel returns the worktree, which would scatter scratch dirs
# into whichever worktree happened to be current. --git-common-dir always
# points at the main checkout's .git, regardless of which worktree is cwd.
in_repo=0; repo_root=""
if git rev-parse --git-dir >/dev/null 2>&1; then
  in_repo=1
  repo_root=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
  repo_root="${repo_root%/}"
fi

# --- rung 1: the configured var --------------------------------------------
# No --default: an unresolvable var must fall through to rung 2/3, not
# error. resolve-config.sh prints its own "cannot resolve" line on stderr
# on failure, and a fall-through here is normal operation, so that stderr
# is suppressed rather than surfaced.
rc_args=(CLAUDE_SCRATCH_DIR)
[ -n "$root" ] && rc_args+=(--root "$root")

configured=""
if configured=$("$hookdir/resolve-config.sh" "${rc_args[@]}" 2>/dev/null) && [ -n "$configured" ]; then
  case "$configured" in
    "~/"*) configured="$HOME/${configured#\~/}" ;;
    /*) : ;;
    *)
      if [ "$in_repo" = 1 ]; then
        configured="$repo_root/$configured"
      else
        configured="$PWD/$configured"
      fi
      ;;
  esac
  base_dir="${configured%/}"
  source_phrase="configured var"
elif [ "$in_repo" = 1 ]; then
  # --- rung 2: inside a git repo ---
  base_dir="$repo_root/.artifacts/reports"
  source_phrase="git repo root"
else
  # --- rung 3: not a repo ---
  case "${XDG_CACHE_HOME:-}" in
    /*) cachedir="${XDG_CACHE_HOME%/}" ;;
    *) cachedir="$HOME/.cache" ;;
  esac
  base_dir="$cachedir/dae/reports"
  source_phrase="cache fallback"
fi

scratchdir="$base_dir/$slug-$runid"

mkdir -p "$scratchdir" || err "could not create scratch dir: $scratchdir"

# In-repo: seed the chat-run marker progress-log.md only if absent (never
# overwrite), and mark this run live for --release. Failure is never fatal.
if [ "$in_repo" = 1 ]; then
  : > "$scratchdir/.live" 2>/dev/null || true
  marker_dir="$repo_root/.artifacts"
  marker_log="$marker_dir/progress-log.md"
  if [ ! -e "$marker_log" ]; then
    seed_baseline "$repo_root" "$marker_dir/scratch-baseline" || true
    marker_lines=("# Chat/report scratch marker" "" "(not a dae run; see .artifacts/reports/)")
    if [ -f "$marker_dir/scratch-baseline" ] && [ ! -L "$marker_dir/scratch-baseline" ]; then
      marker_lines+=("baseline-sha256: $(sha256sum <"$marker_dir/scratch-baseline" | cut -d' ' -f1)")
    fi
    mkdir -p "$marker_dir" 2>/dev/null && {
      printf '%s\n' "${marker_lines[@]}" > "$marker_log" 2>/dev/null
    } || true
  fi
fi

echo "SCRATCHDIR: $scratchdir"
echo "RUNID: $runid"
echo "resolve-scratch: resolved via $source_phrase" >&2
