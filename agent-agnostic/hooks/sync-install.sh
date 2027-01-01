#!/usr/bin/env bash
# sync-install.sh — sync this repo's universal-domain content to the ~/.claude or ~/.gemini/config install.
#
# SYNOPSIS
#   sync-install.sh [<git-range>] [--full] [--check] [--home <dir>] [--agy] [--claude] [--no-caveman]
#
# DESCRIPTION
#   Run after the PR merges, from the main checkout (step 3 of the source-push-sync rule), NOT a hook.
#   Universal-domain content is everything under agent-agnostic/;
#   tool-based/ (tech-bound) and this repo's own .claude/ (project-scoped) are
#   never synced. Mapping, per the source-push-sync rule:
#
#     agent-agnostic/skills/<name>/**  -> ~/.claude/skills/<name>/   (whole directory)
#     agent-agnostic/hooks/<file>      -> ~/.claude/hooks/<file>
#     agent-agnostic/rules/<name>.md   -> ~/.claude/rules/<name>.md
#     agent-agnostic/agents/<name>.md  -> ~/.claude/agents/<name>.md
#     agent-agnostic/agents/<dir>/**   -> ~/.claude/agents/<dir>/    (whole directory)
#     agent-specific/claude/{hooks,rules}/**                   -> ~/.claude/... (never Antigravity)
#     agent-specific/claude/settings.json                      -> ~/.claude/settings.json
#     agent-specific/antigravity/hooks.json                    -> ~/.gemini/config/hooks.json (if --agy)
#     agent-specific/antigravity/{hooks,rules,skills}/**       -> ~/.gemini/config/... (if --agy; never Claude)
#
#   install-lock.py MERGES settings.json: repo owns deny, ask and hooks; other
#   keys follow the repo until the user changes them; permissions.allow is joined.
#
#   With the claude target, install-lock.py also records and verifies what was
#   installed, moving aside files that a later install no longer lists.
#   Your own files in a synced folder are carried over into the new copy. A file of
#   yours, or a changed one, is copied to install-lock/changed/ before it is replaced.
#
#   With the claude target and no --home, it finally runs install-caveman.sh (Caveman CLI, unwired).
#   Files named AGENTS.md and .gitkeep are repo documentation/scaffolding and
#   are skipped. Skill and agent directories sync as WHOLE directories (the
#   install must carry sibling files and scripts/, and must drop files the
#   source dropped). Deletions propagate: a file/dir deleted in the range is
#   removed from the install.
#
# MODES
#   (no mode)     FULL reconcile — same as --full. This is the default because
#                 the old default, 'HEAD~1..HEAD', silently synced only the last
#                 commit: make several commits, run the sync once, and every
#                 commit but the newest never landed. That is how 19 installed
#                 files went stale and plan-lifecycle.sh was never installed at
#                 all, with --check disagreeing with the sync the whole time.
#                 A full reconcile has no range to get wrong.
#   <git-range>   Sync only what changed in the range (e.g. 'abc123..HEAD').
#                 Opt-in only — never a default. Deletions in the range are
#                 propagated to the install; a full reconcile cannot express
#                 deletions, so this is the mode to use when removing files.
#   --full        Explicit form of the default: treat every universal source
#                 file as changed and mirror the whole tree into the install.
#                 Does not delete unattributable install files (see --check).
#   --check       Copy nothing. Diff every universal source file against the
#                 install and report drift (missing/stale files, plus orphaned
#                 install files that have no source counterpart). Exit 1 on
#                 any drift — this is the post-landing verification (7.3).
#   --agy         Sync hooks.json, rules, and skills to ~/.gemini/config instead of ~/.claude.
#   --claude      Sync settings.json, rules, and skills to ~/.claude.
#   --no-caveman  Skip the final Caveman CLI install step.
#
# PRECONDITIONS
#   Run from the repo root, on main, not inside a linked worktree.
#   Unless --check: origin reachable, HEAD equals origin/main, only README.md may
#   be a link, and both source folders hold nothing uncommitted or ignored.
#
# EXIT CODES
#   0 - synced and verified (or --check clean)
#   1 - precondition failed, sync verification failed, or --check found drift
set -uo pipefail

self=$(readlink -f "${BASH_SOURCE[0]}")
orig_args=("$@")

{
err() { echo "sync-install: $*" >&2; exit 1; }

range=""; full=0; check=0; custom_home=""; agy=0; claude=0; no_caveman=0
while [ $# -gt 0 ]; do
  case "$1" in
    --full) full=1; shift ;;
    --check) check=1; shift ;;
    --home) custom_home="${2:-}"; shift 2 ;;
    --agy) agy=1; shift ;;
    --claude) claude=1; shift ;;
    --no-caveman) no_caveman=1; shift ;;
    -*) err "unknown flag: $1 (usage: sync-install.sh [<git-range>] [--full] [--check] [--home <dir>] [--agy] [--claude] [--no-caveman])" ;;
    *) [ -z "$range" ] || err "unexpected argument: $1"; range="$1"; shift ;;
  esac
done
[ "$full" = 1 ] && [ -n "$range" ] && err "--full and a <git-range> are mutually exclusive"

targets=()
if [ "$claude" = 1 ] || { [ "$claude" = 0 ] && [ "$agy" = 0 ]; }; then targets+=("claude"); fi
if [ "$agy" = 1 ] || { [ "$claude" = 0 ] && [ "$agy" = 0 ]; }; then targets+=("agy"); fi

# --- preconditions ----------------------------------------------------------
root=$(git rev-parse --show-toplevel 2>/dev/null) || err "not inside a git repository"
cd "$root"
[ -d "$root/agent-agnostic" ] \
  || err "source dir agent-agnostic/ not found — run from the agentic repo"
gitdir=$(git rev-parse --git-dir)
common=$(git rev-parse --git-common-dir)
[ "$gitdir" = "$common" ] || err "inside a linked worktree — sync only from the main checkout"
branch=$(git rev-parse --abbrev-ref HEAD)
[ "$branch" = "main" ] || err "on branch '$branch' — sync only from main"

repo_script="$root/agent-agnostic/hooks/sync-install.sh"
if [ -z "${SYNC_INSTALL_HANDED_OVER:-}" ] && [ -f "$repo_script" ] \
  && [ "$self" != "$(readlink -f "$repo_script")" ] && ! cmp -s "$self" "$repo_script" \
  && git ls-files --error-unmatch agent-agnostic/hooks/sync-install.sh >/dev/null 2>&1 \
  && git diff --quiet HEAD -- agent-agnostic/hooks/sync-install.sh; then
  SYNC_INSTALL_HANDED_OVER=1 exec bash "$repo_script" "${orig_args[@]}"
fi

lock_tool="$root/agent-specific/claude/hooks/install-lock.py"

if [ "$check" = 0 ]; then
  if [[ " ${targets[*]} " == *" claude "* ]] && ! command -v python3 >/dev/null 2>&1; then
    err "python3 not found — REFUSING to sync settings.json or anything else"
  fi
  if [ -n "$range" ]; then
    git diff --name-only "$range" -- >/dev/null 2>&1 || err "bad git range: $range"
  fi
  git fetch -q origin +refs/heads/main:refs/remotes/origin/main \
    || err "can't reach origin to fetch main — nothing synced"
  [ "$(git rev-parse HEAD)" = "$(git rev-parse refs/remotes/origin/main)" ] \
    || err "HEAD is not origin/main — pull or push first"
  stray=$(find agent-agnostic agent-specific -type l ! -name README.md 2>/dev/null | tr '\n' ' ')
  [ -z "$stray" ] || err "only README.md may be a link — nothing synced: $stray"
  mapfile -t linked < <(find agent-agnostic agent-specific -type l -exec readlink -f {} \; 2>/dev/null)
  dirty=$(git status --porcelain --untracked-files=all --ignored -- agent-agnostic agent-specific "${linked[@]}") \
    || err "git status failed — nothing synced"
  [ -z "$dirty" ] \
    || err "source files differ from origin/main: $(printf '%s\n' "$dirty" | cut -c4- | tr '\n' ' ')"
fi

global_drift=0
global_fail=0

for TARGET_MODE in "${targets[@]}"; do
  if [ "$TARGET_MODE" = "agy" ]; then
    claude_home="${custom_home:-$HOME/.gemini/config}"
  else
    claude_home="${custom_home:-$HOME/.claude}"
  fi
  mkdir -p "$claude_home"
  
  # --- path mapping -----------------------------------------------------------
  install_path() {
    local p="$1"
    case "$(basename "$p")" in AGENTS.md|.gitkeep) return 0 ;; esac
    case "$p" in
      agent-specific/antigravity/skills/*/*)                      [ "$TARGET_MODE" = "agy" ] && echo "skills/${p#*/skills/}" ;;
      agent-specific/antigravity/hooks/*)                         [ "$TARGET_MODE" = "agy" ] && echo "hooks/${p#*/hooks/}" ;;
      agent-specific/antigravity/rules/*)                         [ "$TARGET_MODE" = "agy" ] && echo "rules/${p#*/rules/}" ;;
      agent-agnostic/skills/*/*)                   echo "skills/${p#*/skills/}" ;;
      agent-agnostic/hooks/*)                      echo "hooks/${p#*/hooks/}" ;;
      agent-agnostic/rules/*)                      echo "rules/${p#*/rules/}" ;;
      agent-agnostic/agents/*)                     echo "agents/${p#agent-agnostic/agents/}" ;;
      agent-specific/claude/hooks/*)                              [ "$TARGET_MODE" = "claude" ] && echo "hooks/${p#*/hooks/}" ;;
      agent-specific/claude/rules/*)                              [ "$TARGET_MODE" = "claude" ] && echo "rules/${p#*/rules/}" ;;
      agent-specific/claude/settings.json)                        [ "$TARGET_MODE" = "claude" ] && echo "settings.json" ;;
      agent-specific/antigravity/hooks.json)                      [ "$TARGET_MODE" = "agy" ] && echo "hooks.json" ;;
    esac
  }

  unit_of() {
    local rel="$1"
    case "$rel" in
      skills/*/*) echo "skills/$(echo "$rel" | cut -d/ -f2)" ;;
      agents/*/*) echo "agents/$(echo "$rel" | cut -d/ -f2)" ;;
      *)          echo "$rel" ;;
    esac
  }

  source_of() {
    local unit="$1" cand
    case "$unit" in
      skills/*) for cand in "agent-agnostic/$unit" $([ "$TARGET_MODE" = "agy" ] && echo "agent-specific/antigravity/$unit"); do [ -e "$cand" ] && { echo "$cand"; return; }; done ;;
      hooks/*)  for cand in "agent-agnostic/$unit" $([ "$TARGET_MODE" = "agy" ] && echo "agent-specific/antigravity/$unit") $([ "$TARGET_MODE" = "claude" ] && echo "agent-specific/claude/$unit"); do [ -e "$cand" ] && { echo "$cand"; return; }; done ;;
      rules/*)  for cand in "agent-agnostic/$unit" $([ "$TARGET_MODE" = "agy" ] && echo "agent-specific/antigravity/$unit") $([ "$TARGET_MODE" = "claude" ] && echo "agent-specific/claude/$unit"); do [ -e "$cand" ] && { echo "$cand"; return; }; done ;;
      agents/*) cand="agent-agnostic/$unit"; [ -e "$cand" ] && echo "$cand" ;;
      settings.json) cand="agent-specific/claude/settings.json"; [ "$TARGET_MODE" = "claude" ] && [ -e "$cand" ] && echo "$cand" ;;
      hooks.json)    cand="agent-specific/antigravity/hooks.json"; [ "$TARGET_MODE" = "agy" ] && [ -e "$cand" ] && echo "$cand" ;;
    esac
  }

  # --- settings.json merge (see header) ---------------------------------------
  merge_settings() { # <source-file> <install-file> -> merged JSON on stdout
    python3 "$lock_tool" --home "$claude_home" merge "$1" "$2"
  }

  keep_user_files() { # <unit> <installed> <staged>
    [ "$TARGET_MODE" != "claude" ] || { [ ! -e "$2" ] && [ ! -L "$2" ]; } \
      || python3 "$lock_tool" --home "$claude_home" keep "$1" "$3"
  }

  fail=0
  sync_unit() {
    local unit="$1" label="${2:-SYNCED}" src dest tmp
    src=$(source_of "$unit")
    dest="$claude_home/$unit"
    if [ -z "$src" ]; then
      [ "$unit" = "settings.json" ] && return
      if [ -e "$dest" ] || { [ "$TARGET_MODE" = "claude" ] && [ -L "$dest" ]; }; then
        tmp="$dest.sync-tmp.$$"
        rm -rf "$tmp"
        keep_user_files "$unit" "$dest" "$tmp" || { echo "sync-install: could not keep your files in $unit ($TARGET_MODE)" >&2; rm -rf "$tmp"; fail=1; return; }
        # The staged folder exists only when a user file was carried over.
        rm -rf "$dest" && { [ ! -d "$tmp" ] || mv "$tmp" "$dest"; } \
          || { echo "sync-install: delete failed for $unit ($TARGET_MODE); any files of yours are also in $tmp" >&2; fail=1; return; }
        echo "DELETED ($TARGET_MODE): $unit"
      fi
      return
    fi
    mkdir -p "$(dirname "$dest")"
    if [ "$unit" = "settings.json" ]; then
      # Never a plain copy: that would clobber live-owned keys (see header).
      tmp="$dest.sync-tmp.$$"
      # Copying first makes the redirect below keep the installed file's mode.
      if [ -f "$dest" ] && ! cp -p "$dest" "$tmp"; then
        echo "sync-install: merge failed for settings.json ($TARGET_MODE)" >&2
        rm -f "$tmp"; fail=1; return
      fi
      if ! merge_settings "$src" "$dest" > "$tmp"; then
        echo "sync-install: merge failed for settings.json ($TARGET_MODE)" >&2
        rm -f "$tmp"; fail=1; return
      fi
      mv "$tmp" "$dest" || { echo "sync-install: install failed for settings.json ($TARGET_MODE)" >&2; rm -f "$tmp"; fail=1; return; }
      echo "MERGED ($TARGET_MODE): $unit"
      return
    fi
    if [ -d "$src" ]; then
      tmp="$dest.sync-tmp.$$"
      rm -rf "$tmp"
      cp -RL "$src" "$tmp" || { echo "sync-install: copy failed for $unit ($TARGET_MODE)" >&2; rm -rf "$tmp"; fail=1; return; }
      diff -r "$src" "$tmp" >/dev/null || { echo "sync-install: verify failed for $unit ($TARGET_MODE)" >&2; rm -rf "$tmp"; fail=1; return; }
      keep_user_files "$unit" "$dest" "$tmp" || { echo "sync-install: could not keep your files in $unit ($TARGET_MODE)" >&2; rm -rf "$tmp"; fail=1; return; }
      rm -rf "$dest" && mv "$tmp" "$dest" \
        || { echo "sync-install: install failed for $unit ($TARGET_MODE); the new copy is in $tmp" >&2; fail=1; return; }
    else
      tmp="$dest.sync-tmp.$$"
      cp "$src" "$tmp" || { echo "sync-install: copy failed for $unit ($TARGET_MODE)" >&2; rm -f "$tmp"; fail=1; return; }
      keep_user_files "$unit" "$dest" "$tmp" || { echo "sync-install: could not keep your files in $unit ($TARGET_MODE)" >&2; rm -f "$tmp"; fail=1; return; }
      # -T: a link to a folder is replaced, not moved into.
      mv $([ "$TARGET_MODE" = "claude" ] && echo -T) "$tmp" "$dest" || { echo "sync-install: install failed for $unit ($TARGET_MODE)" >&2; rm -f "$tmp"; fail=1; return; }
      diff "$src" "$dest" >/dev/null || { echo "sync-install: verify failed for $unit ($TARGET_MODE)" >&2; fail=1; return; }
    fi
    echo "$label ($TARGET_MODE): $unit"
  }

  all_source_files() {
    find agent-agnostic agent-specific \( -type f -o -type l -exec test -f {} \; \) ! -name AGENTS.md ! -name .gitkeep \
      \( -path '*/skills/*' -o -path '*/hooks/*' -o -path '*/rules/*' -o -path '*/agents/*' \
         -o -path 'agent-specific/claude/settings.json' -o -path 'agent-specific/antigravity/hooks.json' \) -print \
      2>/dev/null | sort
  }

  # --- --check: report drift, copy nothing ------------------------------------
  if [ "$check" = 1 ]; then
    drift=0
    while IFS= read -r p; do
      rel=$(install_path "$p"); [ -n "$rel" ] || continue
      if [ ! -f "$claude_home/$rel" ]; then echo "MISSING ($TARGET_MODE): $rel (source: $p)"; drift=1
      elif [ "$rel" = "settings.json" ]; then
        # Merged, not copied — drift is "the merge would change the install",
        # not "the two files differ" (they differ by design: live-owned keys).
        if ! command -v python3 >/dev/null 2>&1; then
          echo "SKIPPED ($TARGET_MODE): $rel (python3 not found — cannot verify a merged unit)" >&2
        elif ! merge_settings "$p" "$claude_home/$rel" | diff -q - "$claude_home/$rel" >/dev/null 2>&1; then
          echo "STALE ($TARGET_MODE): $rel (merging $p would change it)"; drift=1
        fi
      elif ! diff "$p" "$claude_home/$rel" >/dev/null; then echo "STALE ($TARGET_MODE): $rel (differs from $p)"; drift=1
      fi
    done < <(all_source_files)
    
    for area in skills hooks rules agents; do
      [ -d "$claude_home/$area" ] || continue
      while IFS= read -r f; do
        rel="${f#"$claude_home"/}"
        unit=$(unit_of "$rel")
        [ -n "$(source_of "$unit")" ] || { echo "ORPHAN ($TARGET_MODE): $rel (no source in repo)"; drift=1; }
      done < <(find "$claude_home/$area" -type f | sort)
    done
    [ "$drift" = 0 ] && echo "CHECK ($TARGET_MODE): clean — install matches source"
    [ "$drift" = 1 ] && global_drift=1
    continue
  fi

  # --- install lock -----------------------------------------------------------
  if [ "$TARGET_MODE" = "claude" ]; then
    notes="$claude_home/install-lock"
    if [ -L "$notes" ] || [ -L "$notes/lock" ]; then err "$notes or its lock is a link — nothing synced"; fi
    [ -d "$notes" ] || mkdir -m 700 "$notes" || err "cannot create $notes"
    exec 9>>"$notes/lock" || err "cannot open $notes/lock"
    python3 "$lock_tool" --home "$claude_home" begin --lock-fd 9 || err "install lock refused — nothing copied"
  fi

  # --- collect changed units --------------------------------------------------
  units=""
  restored=""
  if [ "$full" = 1 ] || [ -z "$range" ]; then
    while IFS= read -r p; do
      rel=$(install_path "$p"); [ -n "$rel" ] || continue
      units="$units$(unit_of "$rel")\n"
    done < <(all_source_files)
  else
    while IFS=$'\t' read -r _status p _rest; do
      [ -n "${p:-}" ] || continue
      # Renames report two paths; handle both old (delete side) and new.
      for q in "$p" "${_rest:-}"; do
        [ -n "$q" ] || continue
        rel=$(install_path "$q"); [ -n "$rel" ] || continue
        units="$units$(unit_of "$rel")\n"
      done
    done < <(git diff --name-status "$range" -- agent-agnostic agent-specific)
    ranged=$(printf '%b' "$units" | sort -u | sed '/^$/d')
    while IFS= read -r p; do
      rel=$(install_path "$p"); [ -n "$rel" ] || continue
      u=$(unit_of "$rel")
      [ -e "$claude_home/$rel" ] && { [ ! -L "$p" ] || { [ -f "$claude_home/$rel" ] && diff -q "$p" "$claude_home/$rel" >/dev/null; }; } \
        && { [ "$TARGET_MODE" != "claude" ] || [ ! -L "$claude_home/$u" ]; } && continue
      printf '%s\n' "$ranged" | grep -qxF -- "$u" && continue
      units="$units$u\n"
      [ -e "$claude_home/$rel" ] || restored="$restored$u\n"
    done < <(all_source_files)
  fi

  if [ "$TARGET_MODE" = "claude" ] && [ -f agent-specific/claude/settings.json ]; then
    units="${units}settings.json\n"
  fi

  units=$(printf '%b' "$units" | sort -u | sed '/^$/d')
  if [ -z "$units" ]; then
    echo "sync-install ($TARGET_MODE): no universal-domain changes to sync"
  else
    restored=$(printf '%b' "$restored" | sort -u | sed '/^$/d')
    while IFS= read -r unit; do
      if [ -n "$restored" ] && printf '%s\n' "$restored" | grep -qxF -- "$unit"; then
        sync_unit "$unit" RESTORED
      else
        sync_unit "$unit"
      fi
    done <<< "$units"

    [ "$fail" = 0 ] || err "one or more units failed to sync for target $TARGET_MODE"
    echo "sync-install ($TARGET_MODE): done ($(echo "$units" | wc -l | tr -d ' ') unit(s))"
  fi

  if [ "$TARGET_MODE" = "claude" ]; then
    while IFS= read -r p; do
      rel=$(install_path "$p")
      if [ -n "$rel" ]; then printf '%s\t%s\n' "$p" "$rel"; fi
    done < <(all_source_files) \
      | python3 "$lock_tool" --home "$claude_home" finish --lock-fd 9 --repo "$root" \
      || { echo "sync-install: install lock could not finish" >&2; global_fail=1; }
    exec 9>&-
  fi
done

if [ "$check" = 1 ]; then
  exit "$global_drift"
fi

run_caveman=0
for target in "${targets[@]}"; do
  [ "$target" = "claude" ] && run_caveman=1
done
if [ "$run_caveman" = 1 ] && [ -z "$custom_home" ] && [ "$no_caveman" = 0 ]; then
  bash "$root/agent-agnostic/hooks/install-caveman.sh"
  caveman_rc=$?
  if [ "$caveman_rc" != 0 ] && [ "$caveman_rc" != 3 ]; then
    echo "sync-install: caveman step failed (exit $caveman_rc)" >&2
  fi
fi

[ "$global_fail" = 0 ] || exit 1
exit 0
}
