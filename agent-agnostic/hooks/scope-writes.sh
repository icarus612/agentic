#!/usr/bin/env bash
# scope-writes.sh — PreToolUse hook denying file writes outside the run's
# allowed write roots.
#
# SYNOPSIS  (wired as a PreToolUse hook; reads the tool-call JSON on stdin)
#   scope-writes.sh
#
# DESCRIPTION
#   Walks UP the write target's ancestors for a dae run parent or lane
#   child worktree; a target with neither above it is INERT (exit 0).

#   Role comes ONLY from the harness `agent_type` plus root topology
#   (`resolve_role`). Out-of-scope writes are DENIED (exit 2).

#   Bash is NOT intercepted; `parent-tree-guard.sh` is the Bash-side backstop.

#   The helpers `find_parent_worktree`, `find_lane_root`, `resolve_role`
#   and `resolve_root_dir` have counterparts in `parent-tree-guard.sh`.

# EXIT CODES
#   0 - allowed (no run found above the write target / not a write
#       tool / no path in input / malformed or empty stdin)
#   2 - denied: write target outside the run's allowed write roots
set -uo pipefail

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# The helpers below have counterparts in parent-tree-guard.sh — keep them in step.
source "$hookdir/dae-run-detect.sh"

# find_parent_worktree <start-path>
# Prints the nearest enclosing run parent worktree or marked root, else returns 1.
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

# find_lane_root <start-path>
# A lane child "<parent-name>-l<n>" is a SIBLING of its parent; prints the child's own dir.
find_lane_root() {
  local dir base sib
  dir=$(realpath -m -- "$1" 2>/dev/null) || dir="$1"
  while [ -n "$dir" ] && [ "$dir" != "/" ]; do
    base=$(basename -- "$dir")
    if [[ "$base" =~ ^(.+)-l[0-9]+$ ]]; then
      sib="$(dirname -- "$dir")/${BASH_REMATCH[1]}"
      if [ "$(dae_worktree_kind "$sib")" = "parent" ]; then
        printf '%s\n' "$dir"
        return 0
      fi
    fi
    dir=$(dirname -- "$dir")
  done
  return 1
}

# resolve_role <marked-root> <is-lane: 0|1> [agent_type]
# Role from the harness agent_type and root topology only; main checkout is scratch.
# Unrecognized agent: builder at a lane root, orchestrator at a linked parent.
resolve_role() {
  local marked="$1" is_lane="$2" agent_type="${3:-}" gd gcd main_checkout=0
  gd=$(git -C "$marked" rev-parse --path-format=absolute --git-dir 2>/dev/null) || gd=""
  gcd=$(git -C "$marked" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || gcd=""
  [ -n "$gd" ] && [ "$gd" = "$gcd" ] && main_checkout=1
  if [ "$main_checkout" = 1 ] && [ "$agent_type" != "documenter" ]; then
    printf '%s\n' "scratch"
    return 0
  fi
  case "$agent_type" in
    documenter | planner | committee)
      if [ "$is_lane" = 1 ]; then
        printf '%s\n' "builder"
      else
        printf '%s\n' "$agent_type"
      fi
      ;;
    builder | coder | contract-tester) printf '%s\n' "builder" ;;
    *)
      if [ "$is_lane" = 1 ]; then
        printf '%s\n' "builder"
      else
        printf '%s\n' "orchestrator"
      fi
      ;;
  esac
}

# resolve_root_dir <VAR> <default> <marked-worktree> [--expect path]
# Prints an absolute path; on any resolve-config.sh error falls back to <default> (fail OPEN).
resolve_root_dir() {
  local var="$1" default="$2" root="$3"; shift 3
  local raw
  raw=$("$hookdir/resolve-config.sh" "$var" --default "$default" --root "$root" "$@" 2>/dev/null) || raw="$default"
  raw=$(printf '%s' "$raw" | sed -E 's/^\.?\///; s/\/+$//')
  realpath -m -- "$root/$raw" 2>/dev/null || printf '%s/%s' "$root" "$raw"
}

input=$(cat 2>/dev/null || true)
[ -n "$input" ] || exit 0

# tool_name, without jq (env block-style flat extraction, same as resolve-config.sh)
tool=$(printf '%s' "$input" | grep -oE '"tool_name"[[:space:]]*:[[:space:]]*"[^"]*"' \
  | head -1 | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/')
case "$tool" in
  Write | Edit | MultiEdit | NotebookEdit | \
    write_to_file | *:write_to_file | \
    replace_file_content | *:replace_file_content | \
    multi_replace_file_content | *:multi_replace_file_content) : ;;
  *) exit 0 ;;
esac

# target path: file_path (Write/Edit) or notebook_path (NotebookEdit) or TargetFile (Antigravity)
path=$(printf '%s' "$input" | grep -oE '"(file_path|notebook_path|TargetFile)"[[:space:]]*:[[:space:]]*"[^"]*"' \
  | head -1 | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/')
[ -n "$path" ] || exit 0
path=$(realpath -m -- "$path" 2>/dev/null || printf '%s' "$path")

agent_type=$(printf '%s' "$input" | grep -oE '"agent_type"[[:space:]]*:[[:space:]]*"[^"]*"' \
  | head -1 | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/')

agent_id=$(printf '%s' "$input" | grep -oE '"agent_id"[[:space:]]*:[[:space:]]*"[^"]*"' \
  | head -1 | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/')

if [[ "$path" =~ /\.artifacts/(.*/)?confirmations/ ]]; then
  echo "scope-writes: DENIED — $tool to '$path' targets a confirmation record. Confirmation records are written only by the hook that records an AskUserQuestion answer; no agent or session writes one directly. Ask the user with AskUserQuestion instead." >&2
  exit 2
fi

run_store=$(realpath -m -- "$(dae_run_store)" 2>/dev/null || dae_run_store)
if [ "$path" = "$run_store" ] || [[ "$path" == "$run_store"/* ]]; then
  echo "scope-writes: DENIED — $tool to '$path' targets the run record store. Run records are written only by the recorder hook after a resolve-type.sh call; no agent or session writes one directly. Start or switch a run through resolve-type.sh instead." >&2
  exit 2
fi

# A builder may write only its own lane's contract/exit report/notes, and only
# while lanes/l<n>.agent binds that lane to the harness-supplied agent_id.
lane_note=""
lane_dir=$(dirname -- "$path"); lane_base=$(basename -- "$path"); lane_n=""; lane_run_dir=""
if [ "$(basename -- "$lane_dir")" = "contracts" ] && [[ "$lane_base" =~ ^l([0-9]+)\.md$ ]]; then
  lane_n="${BASH_REMATCH[1]}"
  lane_run_dir=$(dirname -- "$lane_dir")
elif [ "$(basename -- "$lane_dir")" = "reports" ] && [[ "$lane_base" =~ ^l([0-9]+)-exit\.md$ ]]; then
  lane_n="${BASH_REMATCH[1]}"
  lane_run_dir=$(dirname -- "$lane_dir")
elif [[ "$path" =~ ^(.*)/\.artifacts/notes/l([0-9]+)/.+$ ]]; then
  lane_n="${BASH_REMATCH[2]}"
  lane_run_dir="${BASH_REMATCH[1]}/.artifacts"
fi
if [ -n "$lane_n" ]; then
  if [ "$(basename -- "$lane_run_dir")" = ".artifacts" ] \
     && [ "$(dae_worktree_kind "$(dirname -- "$lane_run_dir")")" = "parent" ] \
     && [ "$agent_type" = "builder" ]; then
    bound=$(cat "$lane_run_dir/lanes/l$lane_n.agent" 2>/dev/null | tr -d '[:space:]') || bound=""
    if [ -z "$agent_id" ]; then
      lane_note="no agent_id in hook input"
    elif [ -z "$bound" ]; then
      lane_note="lane l$lane_n has no binding (not recorded yet -- retry after your next step)"
    elif [ "$bound" != "$agent_id" ]; then
      lane_note="lane l$lane_n is bound to a different agent"
    else
      exit 0
    fi
  fi
fi

marked=""; is_lane=0
if marked=$(find_parent_worktree "$path"); then
  is_lane=0
elif marked=$(find_lane_root "$path"); then
  is_lane=1
else
  session_id=$(printf '%s' "$input" | grep -oE '"session_id"[[:space:]]*:[[:space:]]*"[^"]*"' \
    | head -1 | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/')
  record=$(dae_run_read "$session_id") || exit 0
  dae_run_touch "$session_id"
  run_mode=$(printf '%s\n' "$record" | dae_run_get MODE)
  run_type=$(printf '%s\n' "$record" | dae_run_get TYPE)
  run_scratch=$(printf '%s\n' "$record" | dae_run_get SCRATCHDIR)
  memory_ok=0
  case "$path" in
    "$HOME"/.claude/projects/*/memory/*) memory_ok=1 ;;
  esac
  if [ "$memory_ok" = 1 ]; then
    exit 0
  fi
  if [ "$run_mode" = "look-only" ]; then
    if [ -n "$run_scratch" ]; then
      run_scratch=$(realpath -m -- "$run_scratch" 2>/dev/null || printf '%s' "$run_scratch")
      run_scratch="${run_scratch%/}"
      if [ "$path" = "$run_scratch" ] || [[ "$path" == "$run_scratch"/* ]]; then
        exit 0
      fi
    fi
    echo "scope-writes: DENIED — $tool to '$path' is outside this look-only run's write scope (run type '${run_type:-unknown}'); this run only looks. To write its report, get the report folder from 'resolve-scratch.sh --slug <slug>' first. To change other files, start a build type through resolve-type.sh and follow its workflow." >&2
    exit 2
  fi
  harness_tmp=$(realpath -m -- "${TMPDIR:-/tmp}/claude-$(id -u)" 2>/dev/null || printf '%s' "${TMPDIR:-/tmp}/claude-$(id -u)")
  if [ "$path" = "$harness_tmp" ] || [[ "$path" == "$harness_tmp"/* ]]; then
    exit 0
  fi
  echo "scope-writes: DENIED — $tool to '$path' is outside this build run's write scope (run type '${run_type:-unknown}'). Build inside the run's worktree through its builders." >&2
  exit 2
fi
role=$(resolve_role "$marked" "$is_lane" "$agent_type")

case "$role" in
  builder)
    if [ "$is_lane" = 0 ]; then
      echo "scope-writes: DENIED — $tool to '$path' is outside any lane worktree (this is the lane-root rule). A ${agent_type:-builder} writes only inside its own lane child worktree (<parent>-l<n>), never in the run's parent worktree; its only exceptions are its own bound lane contract, exit report and notes under the run dir.${lane_note:+ Lane-file write refused: $lane_note.}" >&2
      exit 2
    fi
    # Deny-list: everything is allowed except the plans/docs roots, which
    # would collide with the real trees on merge-back.
    plans_root=$(resolve_root_dir CLAUDE_PROJECT_PLANS_DIR /project-plans/ "$marked")
    docs_root=$(resolve_root_dir CLAUDE_DOCS_DIR /docs "$marked" --expect path)
    plans_root="${plans_root%/}"
    docs_root="${docs_root%/}"
    if [[ "$path" == "$docs_root"/* ]] && { [ "$agent_type" = "builder" ] || [ "$agent_type" = "coder" ]; } \
       && dae_merge_conflict_path "$marked" "$path"; then
      exit 0
    fi
    if [ "$path" = "$plans_root" ] || [[ "$path" == "$plans_root"/* ]] || \
       [ "$path" = "$docs_root" ] || [[ "$path" == "$docs_root"/* ]]; then
      echo "scope-writes: DENIED — $tool to '$path' is inside a builder's excluded roots (this is the builder write-scope guard). Denied roots: '$plans_root', '$docs_root'. A lane builds product code only; plans/docs changes belong to the planner/orchestrator, not a lane — report the scope gap instead of working around it. Exception: a docs file git lists as in conflict during a base merge may be written by a builder or coder until the merge commit." >&2
      exit 2
    fi
    base=$(basename -- "$path")
    if [[ "${base,,}" =~ ^changelog(\.(md|markdown|txt|rst|adoc|asciidoc))?$ ]]; then
      if { [ "$agent_type" = "builder" ] || [ "$agent_type" = "coder" ]; } \
         && dae_merge_conflict_path "$marked" "$path"; then
        exit 0
      fi
      echo "scope-writes: DENIED — $tool to '$path' is a changelog outside the docs root (this is the builder write-scope guard). Changelogs live in the docs root, '$docs_root', and only the docs agent writes them — report the scope gap instead of working around it. Exception: a changelog git lists as in conflict during a base merge may be written by a builder or coder until the merge commit." >&2
      exit 2
    fi
    exit 0
    ;;
  planner)
    # Allow-list: the plans dir, plus (Fix B) the run dir's own explore-map.
    plans_root=$(resolve_root_dir CLAUDE_PROJECT_PLANS_DIR /project-plans/ "$marked")
    plans_root="${plans_root%/}"
    artifacts_root=$(realpath -m -- "$marked/.artifacts" 2>/dev/null || printf '%s/.artifacts' "$marked")
    artifacts_root="${artifacts_root%/}"
    if [ "$(dirname -- "$path")" = "$artifacts_root" ] && [[ "$(basename -- "$path")" == explore-map-*.md ]]; then
      exit 0
    fi
    # (Fix C) Plus a committee's own claims/accepted/reverify files, below.
    committees_root=$(realpath -m -- "$marked/.artifacts/committees" 2>/dev/null || printf '%s/.artifacts/committees' "$marked")
    committees_root="${committees_root%/}"
    base=$(basename -- "$path")
    if [ "$(dirname -- "$(dirname -- "$path")")" = "$committees_root" ] && \
       { [ "$base" = "accepted.md" ] || [ "$base" = "reverify.md" ] || [[ "$base" =~ ^claims-c[0-9]+\.md$ ]]; }; then
      exit 0
    fi
    if [ "$path" = "$plans_root" ] || [[ "$path" == "$plans_root"/* ]]; then
      exit 0
    fi
    echo "scope-writes: DENIED — $tool to '$path' is outside the planner's allowed write scope (this is the planner write-scope guard). Allowed root: '$plans_root'. The planner writes only the plans dir; delegate other changes or report the scope gap instead of working around it." >&2
    exit 2
    ;;
  scratch)
    # Allow-list of exactly <marked>/.artifacts, the directory whose
    # progress-log.md marks this root. A `ship: chat` run's scratch tree
    # lives under it; nothing outside it is legitimate here.
    artifacts_root=$(realpath -m -- "$marked/.artifacts" 2>/dev/null || printf '%s/.artifacts' "$marked")
    artifacts_root="${artifacts_root%/}"
    if [ "$path" = "$artifacts_root" ] || [[ "$path" == "$artifacts_root"/* ]]; then
      exit 0
    fi
    echo "scope-writes: DENIED — $tool to '$path' is outside the scratch run's allowed write scope (this is the scratch write-scope guard). Allowed root: '$artifacts_root'. A ship:chat run writes only its own scratch tree; report the scope gap instead of working around it." >&2
    exit 2
    ;;
  documenter)
    # Allow-list: the full docs root, plus exactly plan.md or spec.md under the
    # plans root (the active plan's syllabus and spec statuses, written on close-out).
    docs_root=$(resolve_root_dir CLAUDE_DOCS_DIR /docs "$marked" --expect path)
    plans_root=$(resolve_root_dir CLAUDE_PROJECT_PLANS_DIR /project-plans/ "$marked")
    docs_root="${docs_root%/}"
    plans_root="${plans_root%/}"
    base=$(basename -- "$path")
    if [ "$path" = "$docs_root" ] || [[ "$path" == "$docs_root"/* ]]; then
      exit 0
    fi
    if { [ "$path" = "$plans_root" ] || [[ "$path" == "$plans_root"/* ]]; } && { [ "$base" = "plan.md" ] || [ "$base" = "spec.md" ]; }; then
      exit 0
    fi
    echo "scope-writes: DENIED — $tool to '$path' is outside the documenter's allowed write scope (this is the documenter write-scope guard). Allowed roots: '$docs_root' (full), and any 'plan.md' or 'spec.md' under '$plans_root'. A documenter records docs, ticks the plan syllabus and marks spec statuses, nothing else; report the scope gap instead of working around it." >&2
    exit 2
    ;;
  orchestrator|*)
    # Allow-list of exactly the run's own gate reports under the plans
    # root (also the rule for a committee agent and any unexpected role).
    # (Fix B) Plus the run dir's own explore-map file, below.
    plans_root=$(resolve_root_dir CLAUDE_PROJECT_PLANS_DIR /project-plans/ "$marked")
    plans_root="${plans_root%/}"
    base=$(basename -- "$path")
    artifacts_root=$(realpath -m -- "$marked/.artifacts" 2>/dev/null || printf '%s/.artifacts' "$marked")
    artifacts_root="${artifacts_root%/}"
    if [ "$(dirname -- "$path")" = "$artifacts_root" ] && [[ "$base" == explore-map-*.md ]]; then
      exit 0
    fi
    # The user's words: main session only.
    if [ "$role" = "orchestrator" ] && [ -z "$agent_id" ] \
       && [ "$(dirname -- "$path")" = "$artifacts_root/asks" ] && [[ "$base" =~ ^[0-9]+\.md$ ]]; then
      exit 0
    fi
    # (Fix C) Plus a committee's own claims/accepted/reverify files, below.
    committees_root=$(realpath -m -- "$marked/.artifacts/committees" 2>/dev/null || printf '%s/.artifacts/committees' "$marked")
    committees_root="${committees_root%/}"
    if [ "$(dirname -- "$(dirname -- "$path")")" = "$committees_root" ] && \
       { [ "$base" = "accepted.md" ] || [ "$base" = "reverify.md" ] || [[ "$base" =~ ^claims-c[0-9]+\.md$ ]]; }; then
      exit 0
    fi
    if { [ "$path" = "$plans_root" ] || [[ "$path" == "$plans_root"/* ]]; } \
        && { [[ "$base" == *-review.md ]] || [ "$base" = "sync-report.md" ]; }; then
      exit 0
    fi
    echo "scope-writes: DENIED — $tool to '$path' is outside the orchestrator's allowed write scope (this is the orchestrator write-scope guard). Zero outside this run's own gate reports: '*-review.md' or 'sync-report.md' under '$plans_root'. The user's words go in '$artifacts_root/asks/<number>.md', main session only. Use progress-log.sh, plan-lifecycle.sh, or report-verdict.sh for the orchestrator's other artifact mutations instead of a direct write — the plan file's own syllabus is never the orchestrator's to touch, at any stage: that write belongs to the documenter agent at Record, via mark-syllabus.sh.${lane_note:+ Lane-file write refused: $lane_note.}" >&2
    exit 2
    ;;
esac
