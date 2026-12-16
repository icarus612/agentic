# shellcheck shell=bash
# Sourced: a dae run is a linked worktree under the workflows dir on a <type>/<name> or -l<n> branch.

_dae_detect_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

dae_workflows_dir() {
  local main="$1" raw
  raw=$("$_dae_detect_dir/resolve-config.sh" CLAUDE_WORKFLOWS_DIR --default .workflows --root "$main" 2>/dev/null) || raw=""
  [ -n "$raw" ] || raw=".workflows"
  case "$raw" in
    /*) realpath -m -- "$raw" 2>/dev/null || printf '%s' "$raw" ;;
    *)
      raw=$(printf '%s' "$raw" | sed -E 's/^\.?\///; s/\/+$//')
      realpath -m -- "$main/$raw" 2>/dev/null || printf '%s/%s' "$main" "$raw"
      ;;
  esac
}

dae_worktree_kind() {
  local dir="$1" gd gcd main wf real branch
  [ -f "$dir/.git" ] || return 1
  gd=$(git -C "$dir" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
  gcd=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [ -n "$gcd" ] && [ "$gd" != "$gcd" ] || return 1
  main=$(dirname -- "$gcd")
  wf=$(dae_workflows_dir "$main")
  real=$(realpath -m -- "$dir" 2>/dev/null) || real="$dir"
  case "$real" in "${wf%/}"/*) ;; *) return 1 ;; esac
  branch=$(git -C "$dir" symbolic-ref --short -q HEAD 2>/dev/null) || return 1
  if [[ "$branch" =~ ^(feature|bug|hotfix|docs|sync)/[^/]+-l[0-9]+$ ]]; then
    printf '%s\n' "lane"
  elif [[ "$branch" =~ ^(feature|bug|hotfix|docs|sync)/[^/]+$ ]]; then
    printf '%s\n' "parent"
  else
    return 1
  fi
}

dae_linked_worktree() {
  local dir="$1" gd gcd
  gd=$(git -C "$dir" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
  gcd=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [ -n "$gd" ] && [ -n "$gcd" ] && [ "$gd" != "$gcd" ]
}

dae_main_marker() {
  local dir="$1" gd gcd
  [ -f "$dir/.artifacts/progress-log.md" ] || return 1
  gd=$(git -C "$dir" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
  gcd=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [ -n "$gd" ] && [ "$gd" = "$gcd" ]
}
