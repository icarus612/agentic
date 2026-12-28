#!/usr/bin/env bash
# parent-tree-guard.sh — PostToolUse (Bash) / Stop hook denying product-file
# changes made directly in a dae run's PARENT worktree.
#
# SYNOPSIS  (wired as a PostToolUse hook on Bash, and as a Stop hook; reads
#            the tool-call/stop JSON payload on stdin)
#   parent-tree-guard.sh
#
# DESCRIPTION
#   scope-writes.sh (sibling in this dir) denies Write/Edit/NotebookEdit
#   calls outside an allowlist, but it is a PreToolUse hook and explicitly
#   does NOT intercept Bash — a PreToolUse hook cannot see inside a shell
#   command (`sed -i`, `>`, heredocs, `tee`, `python -c`, ...), so a Bash
#   call can mutate the product tree straight past it. This hook closes
#   that gap the way workflow-diff-check.sh closes an analogous one for
#   tests: rather than trying to parse the command, it inspects the
#   ARTIFACT afterwards — the git status of the run's marked PARENT
#   worktree — and denies if that status shows a product-file change.
#
#   Roles and roots come from scope-writes.sh's shared helpers; each role's
#   allowed set is the same, applied to every `git status` path as an offender check.

#   Plans/docs ledger: verdicts stick to (hash, path); planner/documenter `src`
#   lines are inherited under plans_root; Write-family payloads only credit it.

#   A Bash command that names another run parent worktree by path also scans it: planner
#   and documenter calls only credit the ledger there; an orchestrator call judges it fully.

#   Cheap and safe to run often: no run found, or `git status` itself
#   fails (not a repo, git missing), both fail OPEN (exit 0) rather than
#   deny — this hook only ever blocks on an actual product-file diff inside
#   a confirmed parent worktree.
#
# EXIT CODES
#   0 - clean (or hook inert: no run found, git status unavailable,
#       stop_hook_active already true, cwd outside any repo)
#   2 - denied: one or more product files changed in the marked parent
#       worktree; stderr names every offending path
set -uo pipefail

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

payload=$(cat 2>/dev/null || true)

sfield() { # flat "name":"value"
  printf '%s' "$payload" \
    | grep -oE "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" \
    | head -1 | sed -E "s/\"$1\"[[:space:]]*:[[:space:]]*\"(.*)\"\$/\1/"
}
bfield() { # flat "name":true|false -> the bool token
  printf '%s' "$payload" \
    | grep -oE "\"$1\"[[:space:]]*:[[:space:]]*(true|false)" \
    | head -1 | grep -oE "(true|false)"
}

# Avoid the Stop-hook loop cap: if we already blocked once, let the stop proceed.
[ "$(bfield stop_hook_active)" = "true" ] && exit 0

cwd=$(sfield cwd)
[ -n "$cwd" ] || cwd="$PWD"
agent_type=$(sfield agent_type)
tool_name=$(sfield tool_name)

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

set_roots() {
  plans_root=$(resolve_root_dir CLAUDE_PROJECT_PLANS_DIR /project-plans/ "$marked")
  docs_root=$(resolve_root_dir CLAUDE_DOCS_DIR /docs "$marked" --expect path)
  artifacts_root=$(realpath -m -- "$marked/.artifacts" 2>/dev/null || printf '%s/.artifacts' "$marked"); artifacts_root="${artifacts_root%/}"
  ledger="$artifacts_root/plans-ledger"
  baseline="$artifacts_root/scratch-baseline"
}

# baseline_covers <hash> <abs>: scratch role only; the path was seeded and is unchanged since.
baseline_covers() {
  local marker_log="$artifacts_root/progress-log.md" want have
  [ "$role" = scratch ] || return 1
  case "$1" in "" | absent) return 1 ;; esac
  [ -f "$baseline" ] && [ ! -L "$baseline" ] || return 1
  [ -f "$marker_log" ] || return 1
  want=$(grep -E '^baseline-sha256: [0-9a-f]{64}$' "$marker_log" 2>/dev/null)
  [ "$(printf '%s\n' "$want" | grep -c .)" = 1 ] || return 1
  have=$(sha256sum <"$baseline" 2>/dev/null | cut -d' ' -f1)
  [ -n "$have" ] && [ "$want" = "baseline-sha256: $have" ] || return 1
  grep -qxF -- "$1 $2" "$baseline" 2>/dev/null
}

# Classify a changed absolute path against the active role's rule
# (see the Role table above).
role_allows() {
  local abs="$1" base
  case "$role" in
    builder)
      # Outside a lane root a builder-family agent has no write scope at all.
      [ "$is_lane" = 1 ] || return 1
      # At a lane root: clean everywhere except a plans/docs collision.
      case "$abs" in
        "$plans_root" | "$plans_root"/* | "$docs_root" | "$docs_root"/*) return 1 ;;
      esac
      return 0
      ;;
    planner)
      case "$abs" in
        "$plans_root" | "$plans_root"/*) return 0 ;;
      esac
      ;;
    scratch)
      case "$abs" in
        "$artifacts_root" | "$artifacts_root"/*) return 0 ;;
      esac
      ;;
    documenter)
      # Clean under docs_root ($abs is already realpath -m'd through any
      # symlink), or exactly plan.md or spec.md under plans_root.
      case "$abs" in
        "$docs_root" | "$docs_root"/*) return 0 ;;
      esac
      if [[ "$abs" == "$plans_root"/* ]] && { [ "$(basename -- "$abs")" = "plan.md" ] || [ "$(basename -- "$abs")" = "spec.md" ]; }; then
        return 0
      fi
      ;;
    orchestrator|*)
      # Also the rule for a committee agent and any unexpected role — one
      # rule, no separate permissive copy.
      base=$(basename -- "$abs")
      case "$abs" in
        "$plans_root" | "$plans_root"/*)
          case "$base" in
            *-review.md | sync-report.md) return 0 ;;
          esac
          ;;
      esac
      ;;
  esac
  return 1
}


in_ledger_scope() {
  case "$1" in
    "$plans_root"/* | "$docs_root"/*) return 0 ;;
  esac
  return 1
}

# ledger_tail <abs>: the ledger lines after the last "clear <abs>" (all of it when none).
ledger_tail() {
  local n
  [ -f "$ledger" ] || return 0
  n=$(grep -nxF -- "clear $1" "$ledger" 2>/dev/null | tail -1 | cut -d: -f1)
  if [ -n "$n" ]; then
    tail -n "+$((n + 1))" -- "$ledger"
  else
    cat -- "$ledger"
  fi
}

# Prints deny|ok|nothing. A non-absent hash: deny wins. absent: latest line wins.
# Only lines after the path's last clear count.
ledger_verdict() { # <hash> <abs>
  local tail_lines
  tail_lines=$(ledger_tail "$2")
  if [ "$1" = absent ]; then
    printf '%s\n' "$tail_lines" | grep -xF -e "ok $1 $2" -e "deny $1 $2" 2>/dev/null | tail -1 | cut -d' ' -f1
    return 0
  fi
  if printf '%s\n' "$tail_lines" | grep -qxF -- "deny $1 $2"; then
    printf 'deny\n'
  elif printf '%s\n' "$tail_lines" | grep -qxF -- "ok $1 $2"; then
    printf 'ok\n'
  fi
  return 0
}

# path_equals_head <root> <abs>: the tree state of the path equals its HEAD state,
# read from the real file and the HEAD tree (never git status or index flags).
path_equals_head() {
  local rel head_blob tree_blob
  case "$2" in "$1"/*) rel="${2#"$1"/}" ;; *) return 1 ;; esac
  head_blob=$(git -C "$1" rev-parse -q --verify "HEAD:$rel" 2>/dev/null) || head_blob=""
  if [ ! -e "$2" ] && [ ! -L "$2" ]; then
    [ -z "$head_blob" ]
    return
  fi
  [ -n "$head_blob" ] || return 1
  if [ -L "$2" ]; then
    tree_blob=$(readlink -- "$2" | tr -d '\n' | git -C "$1" hash-object --stdin 2>/dev/null) || return 1
  elif [ -f "$2" ]; then
    tree_blob=$(git -C "$1" hash-object -- "$2" 2>/dev/null) || return 1
  else
    return 1
  fi
  [ "$tree_blob" = "$head_blob" ]
}

# clear_resolved_denies <root> <status>: a deny whose path is back at its HEAD state is cleared.
clear_resolved_denies() {
  local kind hash path
  [ -f "$ledger" ] || return 0
  while IFS=' ' read -r kind hash path; do
    in_ledger_scope "$path" || continue
    ledger_tail "$path" | grep -qxF -- "deny $hash $path" || continue
    path_equals_head "$1" "$path" || continue
    printf 'clear %s\n' "$path" >>"$ledger" 2>/dev/null
  done < <(grep -E '^deny ' -- "$ledger" 2>/dev/null)
}

record_ok() { # <hash> <abs>
  printf 'ok %s %s\n' "$1" "$2" >>"$ledger" 2>/dev/null
  case "$role" in
    planner | documenter)
      [ "$1" != absent ] && printf 'src %s %s\n' "$1" "$2" >>"$ledger" 2>/dev/null
      ;;
  esac
  return 0
}

inherits_source() { # <hash> <abs>
  local kind hash path
  case "$2" in "$plans_root"/*) ;; *) return 1 ;; esac
  case "$1" in absent | link:*) return 1 ;; esac
  [ -f "$ledger" ] || return 1
  while IFS=' ' read -r kind hash path; do
    [ "$kind" = src ] && [ "$hash" = "$1" ] && [[ "$path" == "$plans_root"/* ]] && return 0
  done <"$ledger"
  return 1
}

is_lane=0
case "$tool_name" in
  Write | Edit | MultiEdit | NotebookEdit)
    target=$(sfield file_path)
    [ -n "$target" ] || target=$(sfield notebook_path)
    [ -n "$target" ] || exit 0
    [ "${target:0:1}" = "/" ] || target="$cwd/$target"
    marked=$(find_parent_worktree "$target") || exit 0
    role=$(resolve_role "$marked" 0 "$agent_type")
    set_roots
    abs=$(realpath -m -- "$target" 2>/dev/null) || exit 0
    if in_ledger_scope "$abs" && role_allows "$abs"; then
      hash=$(dae_content_hash "$target")
      [ -z "$(ledger_verdict "$hash" "$abs")" ] && record_ok "$hash" "$abs"
    fi
    exit 0
    ;;
esac

denied=0
report_text=""

# scan_root <marked> <is-lane> <full|credit> <named: 0|1>   ($role already set)
scan_root() {
  marked="$1"; is_lane="$2"
  local mode="$3" named="$4" status line path abs in_plans hash base_merge=""
  local offenders=() ledger_offenders=()
  status=$(git -C "$marked" -c core.quotePath=false status --porcelain -uall 2>/dev/null) || return 0
  set_roots
  clear_resolved_denies "$marked" "$status"
  [ -n "$status" ] || return 0
  while IFS= read -r line; do
  [ -n "$line" ] || continue
  path=$(dae_porcelain_path "$line") || continue
  abs=$(dae_porcelain_abs "$marked" "$line") || continue
  if [ "$mode" = credit ]; then
    if in_ledger_scope "$abs"; then
      hash=$(dae_content_hash "$marked/$path")
      if [ -z "$(ledger_verdict "$hash" "$abs")" ] && role_allows "$abs"; then
        record_ok "$hash" "$abs"
      fi
    fi
    continue
  fi
  if [ "$role" = scratch ] && baseline_covers "$(dae_content_hash "$marked/$path")" "$abs"; then
    continue
  fi
  in_plans=0
  if [ "$is_lane" = 0 ] && in_ledger_scope "$abs"; then
    in_plans=1
  fi
  hash=""
  if [ "$in_plans" = 1 ]; then
    hash=$(dae_content_hash "$marked/$path")
    case "$(ledger_verdict "$hash" "$abs")" in
      ok) continue ;;
      deny)
        if [ "$hash" != absent ] || [ "$role" != documenter ] || ! role_allows "$abs"; then
          offenders+=("$abs")
          ledger_offenders+=("$abs")
          continue
        fi
        ;;
      *)
        if inherits_source "$hash" "$abs"; then
          printf 'ok %s %s\n' "$hash" "$abs" >>"$ledger" 2>/dev/null
          continue
        fi
        ;;
    esac
  fi
  if role_allows "$abs"; then
    [ "$in_plans" = 1 ] && record_ok "$hash" "$abs"
    continue
  fi
  if [ "$is_lane" = 1 ] && [ "${line:0:2}" != '??' ]; then
    if [ -z "$base_merge" ]; then
      base_merge=0
      dae_base_merge_running "$marked" && base_merge=1
    fi
    if [ "$base_merge" = 1 ]; then
      case "$abs" in
        "$plans_root"/* | "$docs_root"/*) dae_merge_untouched_path "$marked" "$marked/$path" && continue ;;
      esac
      case "$abs" in
        "$docs_root"/*) dae_merge_conflict_path "$marked" "$marked/$path" && continue ;;
      esac
    fi
  fi
  [ "$in_plans" = 1 ] && printf 'deny %s %s\n' "$hash" "$abs" >>"$ledger" 2>/dev/null
  offenders+=("$abs")
  done <<< "$status"

  [ "${#offenders[@]}" -eq 0 ] && return 0
  denied=1
  report_text+="$(emit_report "$named")"$'\n'
  return 0
}

emit_report() { # <named: 0|1>; reads scan_root's locals
  local o
  [ "$1" = 1 ] && echo "parent-tree-guard: named parent worktree $marked judged as role: $role"
  for o in "${offenders[@]}"; do
    echo "parent-tree-guard: DENIED — product file changed in the run's parent worktree: $o"
  done
  if [ "${#ledger_offenders[@]}" -gt 0 ]; then
    echo "parent-tree-guard: the change(s) above flagged from the plans-ledger ($ledger) were denied when they first appeared, under the role active then; that verdict sticks to the content hash and is not a judgment under the current role. Revert them, or commit them through the owning stage."
  fi
  [ "${#offenders[@]}" -gt "${#ledger_offenders[@]}" ] && case "$role" in
    builder)
      if [ "$is_lane" = 1 ]; then
        echo "parent-tree-guard: a builder writes everywhere except the plans/docs roots (they collide with the real trees on merge-back); revert the change(s) above."
      else
        echo "parent-tree-guard: builder-family agents write only inside their lane worktree, never the run's parent worktree; revert the change(s) above."
      fi
      ;;
    planner)
      echo "parent-tree-guard: the planner writes only the plans dir; revert the change(s) above."
      ;;
    scratch)
      # Reachable: the classification loop above only continues for a path
      # under $marked/.artifacts, so anything else (e.g. a product file at
      # the marked root) lands here.
      echo "parent-tree-guard: a scratch run writes only its own .artifacts directory; revert the change(s) above."
      ;;
    documenter)
      echo "parent-tree-guard: a documenter writes only the docs root, the plan's own plan.md and spec.md, and symlinks into the docs root; revert the change(s) above."
      ;;
    orchestrator|*)
      echo "parent-tree-guard: the orchestrator writes only this run's own gate reports ('*-review.md' or 'sync-report.md' under the plans dir); revert the change(s) above."
      ;;
  esac
}

# names_path <command> <abs-path>: abs, ~/ or $HOME/ form, ending at a path boundary
names_path() {
  local cmd="$1" abs="$2" form rest after next forms=()
  forms=("$abs")
  if [ -n "${HOME:-}" ] && [[ "$abs" == "$HOME"/* ]]; then
    forms+=("~/${abs#"$HOME"/}" "\$HOME/${abs#"$HOME"/}")
  fi
  for form in "${forms[@]}"; do
    rest="$cmd"
    while [[ "$rest" == *"$form"* ]]; do
      after="${rest#*"$form"}"
      next="${after:0:1}"
      case "$next" in
        "" | / | [[:space:]] | '"' | "'" | ';' | '|' | '&' | ')' | '<' | '>' | '\') return 0 ;;
      esac
      rest="$after"
    done
  done
  return 1
}

scan_named_parents() {
  local command line w mode
  command=$(printf '%s' "$payload" | python3 -c 'import json,sys; sys.stdout.write(json.load(sys.stdin)["tool_input"]["command"])' 2>/dev/null) || return 0
  [ -n "$command" ] || return 0
  while IFS= read -r line; do
    case "$line" in "worktree "*) ;; *) continue ;; esac
    w="${line#worktree }"
    [ "$w" != "$cwd_marked" ] || continue
    [ "$(dae_worktree_kind "$w")" = "parent" ] || continue
    names_path "$command" "$w" || continue
    role=$(resolve_role "$w" 0 "$agent_type")
    case "$role" in
      planner | documenter) mode=credit ;;
      orchestrator)
        [ -z "$agent_type" ] || continue
        mode=full
        ;;
      *) continue ;;
    esac
    scan_root "$w" 0 "$mode" 1
  done < <(git -C "$cwd" worktree list --porcelain 2>/dev/null)
}

cwd_marked=""
if marked=$(find_parent_worktree "$cwd"); then
  is_lane=0
elif marked=$(find_lane_root "$cwd"); then
  is_lane=1
else
  marked=""
fi
if [ -n "$marked" ]; then
  cwd_marked="$marked"
  role=$(resolve_role "$marked" "$is_lane" "$agent_type")
  scan_root "$marked" "$is_lane" full 0
fi

if [ "$tool_name" = "Bash" ] && command -v python3 >/dev/null 2>&1; then
  scan_named_parents
fi

# scan_run_repo: the session's run record names a main checkout; flag changes made there after the type resolved.
scan_run_repo() {
  local sid rec repo type bl rp status line path abs hash base_hash cur_hash
  local offenders=()
  sid=$(sfield session_id)
  [ -n "$sid" ] || return 0
  rec=$(dae_run_read "$sid") || return 0
  repo=$(printf '%s\n' "$rec" | dae_run_get REPO) || return 0
  [ -n "$repo" ] && [ -d "$repo" ] || return 0
  rp=$(realpath -m -- "$repo" 2>/dev/null) || rp="$repo"
  [ -z "$cwd_marked" ] || [ "$(realpath -m -- "$cwd_marked" 2>/dev/null)" != "$rp" ] || return 0
  type=$(printf '%s\n' "$rec" | dae_run_get TYPE) || type="unknown"
  bl="$(dae_run_path "$sid").baseline"
  status=$(git -C "$repo" -c core.quotePath=false status --porcelain -uall 2>/dev/null) || return 0
  [ -n "$status" ] || return 0
  base_hash=$(grep -E '^gitignore-stripped [0-9a-f]{64}$' "$bl" 2>/dev/null | head -1 | cut -d' ' -f2)
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    path=$(dae_porcelain_path "$line") || continue
    abs=$(dae_porcelain_abs "$repo" "$line") || continue
    case "$abs" in "$rp/.artifacts" | "$rp/.artifacts"/*) continue ;; esac
    hash=$(dae_content_hash "$repo/$path")
    dae_baseline_has "$bl" "$hash" "$abs" && continue
    if [ "$path" = ".gitignore" ] && [ -n "$base_hash" ]; then
      cur_hash=$(dae_gitignore_stripped_hash "$repo")
      [ "$cur_hash" = "$base_hash" ] && continue
    fi
    offenders+=("$abs")
  done <<< "$status"
  [ "${#offenders[@]}" -gt 0 ] || return 0
  denied=1
  for abs in "${offenders[@]}"; do
    report_text+="parent-tree-guard: DENIED — file changed in the main checkout during a $type run: $abs"$'\n'
  done
  report_text+="parent-tree-guard: the change(s) above landed outside the run's worktree; revert them and build through the run's builders."$'\n'
}

scan_run_repo

[ "$denied" = 1 ] || exit 0
printf '%s' "$report_text" >&2
exit 2
