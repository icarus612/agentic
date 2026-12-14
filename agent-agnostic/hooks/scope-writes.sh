#!/usr/bin/env bash
# scope-writes.sh — PreToolUse hook denying file writes outside the run's
# allowed write roots.
#
# SYNOPSIS  (wired as a PreToolUse hook; reads the tool-call JSON on stdin)
#   scope-writes.sh
#
# DESCRIPTION
#   Self-configuring: no env var, no invocation-time setup. On every
#   Write/Edit/NotebookEdit-shaped call the hook takes the write target
#   path and walks UP its ancestors looking for a dae run (see
#   dae-run-detect.sh: a linked worktree under the workflows dir on a
#   `<type>/<name>` branch). Two shapes are recognized:
#     - the run's PARENT worktree, or a main checkout carrying
#       `.artifacts/progress-log.md` (a `ship: chat` run's scratch marker)
#       — see `find_parent_worktree` below.
#     - a lane child worktree (named `<parent-name>-l<n>`, a SIBLING of its
#       parent, never nested inside it) whose sibling parent is a dae run
#       — see `find_lane_root` below.
#   A target with neither anywhere above it is INERT (exit 0
#   unconditionally) — an ordinary checkout or worktree outside the run.
#
#   The role comes ONLY from the harness-supplied `agent_type` in the hook
#   payload plus the root's topology (see `resolve_role` below); no file is
#   ever read for it. Per role:
#     - `orchestrator` (no recognized `agent_type`, linked parent
#       worktree): allowed only under the plans root, and only for a path
#       whose basename matches `*-review.md` or is exactly
#       `sync-report.md`; plus the run dir's own explore-map and a
#       committee's own claims files.
#     - `planner`: allowed only inside the resolved plans root.
#     - `builder` (`builder`, `coder`, `contract-tester`, or an unrecognized
#       agent at a lane root): allowed EVERYWHERE inside its lane worktree
#       except the plans root and docs root. A builder-family write outside
#       a lane worktree but inside a marked parent worktree is denied (the
#       lane-root backstop), with one carve-out: the bound builder's own
#       `<parent>/.artifacts/contracts/l<n>.md` and
#       `<parent>/.artifacts/reports/l<n>-exit.md`, allowed while
#       `lanes/l<n>.agent` equals the payload's `agent_id`.
#     - `scratch` (anything but a documenter at a main checkout marked
#       root): allowed only under `<marked>/.artifacts`.
#     - `documenter`: the docs root plus `plan.md` and `spec.md` under the
#       plans root; nothing else.
#   A write outside the applicable role's allowed scope is DENIED (exit 2;
#   stderr fed back to the model, naming the rule, the offending path, and
#   the specific allowed/denied root(s) for that role).
#
#   Hooks enforce, skills judge. Reads outside these roots are always
#   fine — this guards mutations only. Bash is NOT intercepted (a
#   PreToolUse hook cannot see inside a shell command);
#   `parent-tree-guard.sh` is the Bash-side backstop.
#
#   Shared abstraction note. The helpers `find_parent_worktree`,
#   `find_lane_root`, `resolve_role` and `resolve_root_dir` are duplicated
#   VERBATIM into `parent-tree-guard.sh` so each hook runs standalone; the
#   copies MUST stay byte-identical. Change one, change all, in the same
#   commit. Both source `dae-run-detect.sh` for the run-detection helpers.
#
# EXIT CODES
#   0 - allowed (no run found above the write target / not a write
#       tool / no path in input / malformed or empty stdin)
#   2 - denied: write target outside the run's allowed write roots
set -uo pipefail

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# The helpers below are copied verbatim between scope-writes.sh and
# parent-tree-guard.sh — keep the two copies byte-identical.
source "$hookdir/dae-run-detect.sh"

# find_parent_worktree <start-path>
# Prints the nearest enclosing dae run parent worktree (or a main-checkout
# marked root) and returns 0, or returns 1 with nothing printed. Pure string
# ascent, so a not-yet-existing <start-path> is fine.
find_parent_worktree() {
  local dir
  dir=$(realpath -m -- "$1" 2>/dev/null) || dir="$1"
  while [ -n "$dir" ]; do
    if [ "$(dae_worktree_kind "$dir")" = "parent" ] || dae_main_marker "$dir"; then
      printf '%s\n' "$dir"
      return 0
    fi
    [ "$dir" = "/" ] && break
    dir=$(dirname -- "$dir")
  done
  return 1
}

# find_lane_root <start-path>
# A lane's child worktree is named "<parent-name>-l<n>" and is a SIBLING of
# its parent, so find_parent_worktree's ascent cannot reach the parent from
# inside it. Walks ancestors, matches the lane-suffix shape, and confirms the
# sibling is a dae run parent. Prints the CHILD's own directory (its local
# plans/docs paths are the ones that collide on merge-back).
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
# The role comes only from the harness-supplied agent_type (stdin, not
# forgeable from inside the tree) and the root's topology; no file is read.
#   main checkout marked root: scratch (documenter excepted)
#   documenter|planner|committee: that role
#   builder|coder|contract-tester: builder
#   anything else: builder at a lane root, orchestrator at a linked parent
# A lane root with a more restrictive agent_type keeps that role.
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
    documenter | planner | committee) printf '%s\n' "$agent_type" ;;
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
# Prints an absolute, realpath -m'd path. Never fails the caller: on any
# resolve-config.sh error (rejected value, missing script, anything) it
# falls back to <default> joined the same way — fail OPEN, never deny
# because config resolution had a problem.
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

# A builder may write only its own lane's contract/exit report, and only
# while lanes/l<n>.agent binds that lane to the harness-supplied agent_id.
lane_note=""
lane_dir=$(dirname -- "$path"); lane_base=$(basename -- "$path"); lane_n=""
if [ "$(basename -- "$lane_dir")" = "contracts" ] && [[ "$lane_base" =~ ^l([0-9]+)\.md$ ]]; then
  lane_n="${BASH_REMATCH[1]}"
elif [ "$(basename -- "$lane_dir")" = "reports" ] && [[ "$lane_base" =~ ^l([0-9]+)-exit\.md$ ]]; then
  lane_n="${BASH_REMATCH[1]}"
fi
if [ -n "$lane_n" ]; then
  lane_run_dir=$(dirname -- "$lane_dir")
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
  exit 0
fi
role=$(resolve_role "$marked" "$is_lane" "$agent_type")

case "$role" in
  builder)
    if [ "$is_lane" = 0 ]; then
      echo "scope-writes: DENIED — $tool to '$path' is outside any lane worktree (this is the lane-root rule). A ${agent_type:-builder} writes only inside its own lane child worktree (<parent>-l<n>), never in the run's parent worktree; its only exception is its own bound lane contract and exit report under the run dir.${lane_note:+ Lane-file write refused: $lane_note.}" >&2
      exit 2
    fi
    # Deny-list: everything is allowed except the plans/docs roots, which
    # would collide with the real trees on merge-back.
    plans_root=$(resolve_root_dir CLAUDE_PROJECT_PLANS_DIR /project-plans/ "$marked")
    docs_root=$(resolve_root_dir CLAUDE_DOCS_DIR /docs "$marked" --expect path)
    plans_root="${plans_root%/}"
    docs_root="${docs_root%/}"
    if [ "$path" = "$plans_root" ] || [[ "$path" == "$plans_root"/* ]] || \
       [ "$path" = "$docs_root" ] || [[ "$path" == "$docs_root"/* ]]; then
      echo "scope-writes: DENIED — $tool to '$path' is inside a builder's excluded roots (this is the builder write-scope guard). Denied roots: '$plans_root', '$docs_root'. A lane builds product code only; plans/docs changes belong to the planner/orchestrator, not a lane — report the scope gap instead of working around it." >&2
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
    echo "scope-writes: DENIED — $tool to '$path' is outside the orchestrator's allowed write scope (this is the orchestrator write-scope guard). Zero outside this run's own gate reports: '*-review.md' or 'sync-report.md' under '$plans_root'. Use progress-log.sh, plan-lifecycle.sh, or report-verdict.sh for the orchestrator's other artifact mutations instead of a direct write — the plan file's own syllabus is never the orchestrator's to touch, at any stage: that write belongs to the documenter agent at Record, via mark-syllabus.sh.${lane_note:+ Lane-file write refused: $lane_note.}" >&2
    exit 2
    ;;
esac
