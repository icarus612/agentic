#!/usr/bin/env bash
# save-setting.sh <name> <value> — save one dae setting into the main checkout's .claude/settings.local.json.
set -euo pipefail

die() { echo "save-setting: $*" >&2; exit 1; }

[ $# -eq 2 ] || die "usage: save-setting.sh <name> <value>"
name=$1 value=$2

expect=()
case "$name" in
  CLAUDE_STATUS_PAGE|CLAUDE_GH_AUTO_DELETE)
    [ "$value" = true ] || [ "$value" = false ] || die "$name must be exactly true or false" ;;
  CLAUDE_DOCS_DIR|CLAUDE_PROJECT_PLANS_DIR|CLAUDE_WORKFLOWS_DIR) expect=(--expect path) ;;
  CLAUDE_DOCS_PUBLISH) expect=(--expect publish-target) ;;
  *) die "not a setting this script saves: $name" ;;
esac
case "$value" in
  "") die "$name: the value is empty" ;;
  *$'\n'*|*$'\r'*) die "$name: the value holds a line break" ;;
esac

common=$(git rev-parse --path-format=absolute --git-common-dir) || die "not inside a git repo"
worktrees=$(git worktree list --porcelain) || die "cannot list the repo's worktrees"
# git lists the main checkout first
main=${worktrees%%$'\n'*}
main=${main#worktree }
[ "$(git -C "$main" rev-parse --path-format=absolute --git-dir 2>/dev/null)" = "$common" ] \
  || die "cannot find the main checkout"
[ "$(git -C "$main" rev-parse --is-inside-work-tree 2>/dev/null)" = true ] \
  || die "$main is not a work tree (a submodule, separate git dir or bare repo), so a value saved there would never be read"

if [ "$name" = CLAUDE_WORKFLOWS_DIR ] && [ "$(grep -c '^worktree ' <<<"$worktrees")" -gt 1 ]; then
  die "$name cannot change while the repo has a linked worktree"
fi

rel=.claude/settings.local.json
file=$main/$rel
[ ! -L "$file" ] || die "$file is a symlink"
[ ! -e "$file" ] || [ -f "$file" ] || die "$file is not a regular file"
git -C "$main" check-ignore -q -- "$rel" || die "git does not ignore $file"

tmp=$(mktemp -d)
staged=""
trap 'rm -rf "$tmp"; [ -z "$staged" ] || rm -f "$staged"' EXIT
mkdir "$tmp/.claude"

added_env=$(python3 -I - "$file" "$tmp/$rel" "$name" "$value" <<'PY'
import json, os, shutil, sys

source, target, name, value = sys.argv[1:]


def refuse(why):
    sys.exit(f"save-setting: {source}: {why}")


data = {}
if os.path.exists(source):
    try:
        with open(source, encoding="utf-8") as handle:
            data = json.load(handle)
    except ValueError as error:
        refuse(f"not valid JSON ({error})")
if not isinstance(data, dict):
    refuse("the top level is not an object")
added = "env" not in data
env = data.setdefault("env", {})
if not isinstance(env, dict):
    refuse("env is not an object")
env[name] = value
try:
    text = (json.dumps(data, indent=2, ensure_ascii=False, allow_nan=False) + "\n").encode("utf-8")
except ValueError as error:
    refuse(f"cannot be written back as UTF-8 JSON ({error})")
with open(target, "wb") as handle:
    handle.write(text)
if os.path.exists(source):
    shutil.copymode(source, target)
print("yes" if added else "no")
PY
) || exit 1

resolver=$(dirname -- "${BASH_SOURCE[0]}")/../../../hooks/resolve-config.sh
if ! back=$("$resolver" "$name" --root "$tmp" "${expect[@]}" 2>"$tmp/why" && printf .); then
  cat "$tmp/why" >&2
  die "$name: the value is refused"
fi
[ "${back%.}" = "$value"$'\n' ] || die "$name: the value does not read back as given"

mkdir -p "$main/.claude"
staged=$(mktemp "$file.XXXXXX")
cp -p "$tmp/$rel" "$staged"
mv -f "$staged" "$file"

if [ "$added_env" = yes ]; then
  echo "save-setting: this file's new env block hides the env blocks of the wider settings files from the session's environment."
fi
