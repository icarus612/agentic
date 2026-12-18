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

declare -gA _dae_bm_cache=()

# dae_base_merge_running <lane-root>: 0 only while a merge of a commit already in origin/<base> is
# unfinished here. Every failure is "no". Call directly, not in $(...), so the cache holds.
dae_base_merge_running() {
  local lane="$1" gd gcd main parent log base head count remote
  [ -n "$lane" ] || return 1
  [ -n "${_dae_bm_cache[$lane]:-}" ] && { [ "${_dae_bm_cache[$lane]}" = 1 ]; return; }
  _dae_bm_cache[$lane]=0
  gd=$(git -C "$lane" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
  gcd=$(git -C "$lane" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [ -n "$gd" ] && [ -n "$gcd" ] && [ "$gd" != "$gcd" ] || return 1
  [ -f "$gd/MERGE_HEAD" ] || return 1
  count=$(wc -l <"$gd/MERGE_HEAD" 2>/dev/null) || return 1
  [ "${count//[[:space:]]/}" = 1 ] || return 1
  head=$(head -n 1 "$gd/MERGE_HEAD" 2>/dev/null) || return 1
  [[ "$head" =~ ^[0-9a-f]{40,64}$ ]] || return 1
  [[ "$(basename -- "$lane")" =~ ^(.+)-l[0-9]+$ ]] || return 1
  parent="$(dirname -- "$lane")/${BASH_REMATCH[1]}"
  log="$parent/.artifacts/progress-log.md"
  base=""
  if [ -f "$log" ]; then
    base=$(awk '/^## /{exit} /^- Base:/{sub(/^- Base:[ \t]*/,""); print; exit}' "$log" 2>/dev/null) || base=""
    base="${base//\`/}"
    base="${base#"${base%%[![:space:]]*}"}"
    base="${base%"${base##*[![:space:]]}"}"
  fi
  if [ -z "$base" ]; then
    main=$(dirname -- "$gcd")
    base=$("$_dae_detect_dir/resolve-config.sh" CLAUDE_BASE_BRANCH --base-branch-default --root "$main" 2>/dev/null) || return 1
  fi
  [ -n "$base" ] || return 1
  case "$base" in *[[:space:]]* | -* | *@*) return 1 ;; esac
  git check-ref-format --branch "$base" >/dev/null 2>&1 || return 1
  remote="refs/remotes/origin/$base"
  git -C "$lane" rev-parse --verify --quiet "$remote^{commit}" >/dev/null 2>&1 || return 1
  git -C "$lane" merge-base --is-ancestor "$head" "$remote" >/dev/null 2>&1 || return 1
  _dae_bm_cache[$lane]=1
  return 0
}

# _dae_lane_rel <lane-root> <abs-path>: path relative to the lane top, else fail.
_dae_lane_rel() {
  local top abs
  local lex dir
  top=$(realpath -m -- "$1" 2>/dev/null) || return 1
  lex=$(realpath -m -s -- "$2" 2>/dev/null) || return 1
  dir=$(realpath -m -- "${lex%/*}" 2>/dev/null) || return 1
  abs="$dir/${lex##*/}"
  case "$abs" in "$top"/?*) printf '%s' "${abs#"$top"/}" ;; *) return 1 ;; esac
}

# dae_merge_conflict_path <lane-root> <abs-path>: running base merge, path listed in conflict
# (unmerged, or resolved but not yet committed).
dae_merge_conflict_path() {
  local lane="$1" rel entry
  dae_base_merge_running "$lane" || return 1
  rel=$(_dae_lane_rel "$lane" "$2") || return 1
  while IFS= read -r -d '' entry; do
    [ "${entry#*$'\t'}" = "$rel" ] && return 0
  done < <(git -C "$lane" ls-files -u -z 2>/dev/null)
  while IFS= read -r -d '' entry; do
    [ "${entry#*$'\t'}" = "$rel" ] && return 0
  done < <(git -C "$lane" ls-files --resolve-undo -z 2>/dev/null)
  return 1
}

# dae_merge_untouched_path <lane-root> <abs-path>: running base merge, path whose index and working
# tree both still equal AUTO_MERGE, or one the merge deleted (gone from index, AUTO_MERGE and disk).
dae_merge_untouched_path() {
  local lane="$1" rel listed
  dae_base_merge_running "$lane" || return 1
  rel=$(_dae_lane_rel "$lane" "$2") || return 1
  git -C "$lane" rev-parse --verify --quiet 'AUTO_MERGE^{tree}' >/dev/null 2>&1 || return 1
  if ! git -C "$lane" --literal-pathspecs ls-files --error-unmatch -- "$rel" >/dev/null 2>&1; then
    listed=$(git -C "$lane" --literal-pathspecs ls-files -- "$rel" 2>/dev/null) || return 1
    [ -z "$listed" ] || return 1
    listed=$(git -C "$lane" --literal-pathspecs ls-tree AUTO_MERGE -- "$rel" 2>/dev/null) || return 1
    [ -z "$listed" ] || return 1
    [ ! -e "$lane/$rel" ] && [ ! -L "$lane/$rel" ] || return 1
    listed=$(git -C "$lane" --literal-pathspecs ls-tree HEAD -- "$rel" 2>/dev/null) || return 1
    [ -n "$listed" ] || return 1
    return 0
  fi
  git -C "$lane" --literal-pathspecs diff --quiet AUTO_MERGE -- "$rel" >/dev/null 2>&1 || return 1
  git -C "$lane" --literal-pathspecs diff --cached --quiet AUTO_MERGE -- "$rel" >/dev/null 2>&1 || return 1
  return 0
}

# dae_content_hash <path>: sha256 of a file, link:<sha256 of readlink> for a symlink, else absent.
dae_content_hash() {
  if [ -L "$1" ]; then
    printf 'link:%s' "$(printf '%s' "$(readlink -- "$1" 2>/dev/null)" | sha256sum | cut -d' ' -f1)"
  elif [ -f "$1" ]; then
    sha256sum <"$1" 2>/dev/null | cut -d' ' -f1
  else
    printf 'absent'
  fi
}

# dae_porcelain_path <porcelain-line>: the entry's path (rename target, quotes stripped), else fail.
dae_porcelain_path() {
  local path="${1:3}" plen
  case "$path" in
    *' -> '*) path="${path##*' -> '}" ;;
  esac
  plen=${#path}
  if [ "$plen" -ge 2 ] && [ "${path:0:1}" = '"' ] && [ "${path: -1}" = '"' ]; then
    path="${path:1:plen-2}"
  fi
  [ -n "$path" ] || return 1
  printf '%s' "$path"
}

# dae_porcelain_abs <root> <porcelain-line>: the entry's absolute path, else fail.
dae_porcelain_abs() {
  local path
  path=$(dae_porcelain_path "$2") || return 1
  realpath -m -- "$1/$path" 2>/dev/null || printf '%s/%s' "$1" "$path"
}

dae_main_marker() {
  local dir="$1" gd gcd
  [ -f "$dir/.artifacts/progress-log.md" ] || return 1
  gd=$(git -C "$dir" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
  gcd=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [ -n "$gd" ] && [ "$gd" = "$gcd" ]
}

DAE_RUN_IDLE_MIN=720

dae_run_store() {
  local base="${XDG_RUNTIME_DIR:-/tmp}"
  printf '%s/dae-run' "${base%/}"
}

# dae_run_path <session_id>: the record file for a valid id, else fail.
dae_run_path() {
  [[ "${1:-}" =~ ^[A-Za-z0-9_-]{1,128}$ ]] || return 1
  printf '%s/%s' "$(dae_run_store)" "$1"
}

# dae_run_read <session_id>: record on stdout; an idle-expired record is removed with its baseline.
dae_run_read() {
  local p
  p=$(dae_run_path "${1:-}") || return 1
  [ -f "$p" ] && [ ! -L "$p" ] || return 1
  if [ -n "$(find "$p" -maxdepth 0 -mmin "+$DAE_RUN_IDLE_MIN" 2>/dev/null)" ]; then
    rm -f -- "$p" "$p.baseline" 2>/dev/null
    return 1
  fi
  cat -- "$p" 2>/dev/null
}

# dae_run_write <session_id>: record from stdin, atomic via a temp file in the store folder.
dae_run_write() {
  local p store tmp
  p=$(dae_run_path "${1:-}") || return 1
  store=$(dae_run_store)
  mkdir -p -- "$store" 2>/dev/null || return 1
  chmod 700 -- "$store" 2>/dev/null || return 1
  tmp=$(mktemp "$store/.tmp.XXXXXX" 2>/dev/null) || return 1
  if cat >"$tmp" 2>/dev/null && chmod 600 -- "$tmp" 2>/dev/null && mv -f -- "$tmp" "$p" 2>/dev/null; then
    return 0
  fi
  rm -f -- "$tmp" 2>/dev/null
  return 1
}

# dae_run_get <key>: value of the first KEY=value line on stdin with that key.
dae_run_get() {
  local key="${1:-}" line
  [ -n "$key" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      "$key"=*) printf '%s\n' "${line#*=}"; return 0 ;;
    esac
  done
  return 1
}

dae_run_touch() {
  local p
  p=$(dae_run_path "${1:-}") || return 1
  [ -f "$p" ] && [ ! -L "$p" ] || return 1
  touch -- "$p" 2>/dev/null
}

dae_run_clear() {
  local p
  p=$(dae_run_path "${1:-}") || return 1
  rm -f -- "$p" "$p.baseline" 2>/dev/null
  return 0
}

# dae_run_mode <pipeline>: look-only for report and proof, else building.
dae_run_mode() {
  case "${1:-}" in
    report | proof) printf '%s\n' "look-only" ;;
    *) printf '%s\n' "building" ;;
  esac
}

# dae_seed_baseline <repo-root> <baseline-file>: one "<content-hash> <abs-path>" line per dirty path.
dae_seed_baseline() {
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

# dae_baseline_has <baseline-file> <hash> <abs-path>: the exact line is present.
dae_baseline_has() {
  [ -f "${1:-}" ] || return 1
  grep -qxF -e "${2:-} ${3:-}" -- "$1" 2>/dev/null
}

# dae_gitignore_stripped_hash <repo-root>: sha256 of .gitignore minus blanks and the dae setup lines.
dae_gitignore_stripped_hash() {
  local root="${1:-}" f wf rel
  f="$root/.gitignore"
  wf=$(dae_workflows_dir "$root")
  case "$wf" in "${root%/}"/*) rel="${wf#"${root%/}"/}" ;; *) rel=".workflows" ;; esac
  rel="${rel%/}/"
  {
    [ -f "$f" ] && grep -v -x -F \
      -e '# dae-pipeline worktrees (workflow-setup.sh)' \
      -e '# dae-pipeline run dirs, inside each worktree (workflow-setup.sh)' \
      -e '.artifacts/' \
      -e "$rel" -- "$f" 2>/dev/null | grep -v '^[[:space:]]*$'
  } | sha256sum | cut -d' ' -f1
}

# dae_run_seed_record_baseline <repo-root> <session_id>: baseline file beside the session's record.
dae_run_seed_record_baseline() {
  local p store out hash
  p=$(dae_run_path "${2:-}") || return 1
  store=$(dae_run_store)
  mkdir -p -- "$store" 2>/dev/null || return 1
  chmod 700 -- "$store" 2>/dev/null || return 1
  out="$p.baseline"
  dae_seed_baseline "$1" "$out" || { rm -f -- "$out" 2>/dev/null; return 1; }
  hash=$(dae_gitignore_stripped_hash "$1")
  printf 'gitignore-stripped %s\n' "$hash" >>"$out" || return 1
}
