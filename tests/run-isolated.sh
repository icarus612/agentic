#!/usr/bin/env bash
# Runs one tests/*.test.sh of this checkout inside a sealed bwrap box: bash tests/run-isolated.sh --sha256 <hash of this file> <test-file>

set -uo pipefail

for fd_path in /proc/$$/fd/*; do
  fd=${fd_path##*/}
  case "$fd" in
    0 | 1 | 2 | 255 | *[!0-9]*) ;;
    *) eval "exec $fd>&-" ;;
  esac
done

BWRAP=/usr/bin/bwrap

die() {
  echo "run-isolated: $*" >&2
  exit 64
}

[ "$#" -eq 3 ] && [ "$1" = "--sha256" ] || die "usage: run-isolated.sh --sha256 <hash> <test-file>"
want_hash=$2
test_arg=$3

self=$(realpath "${BASH_SOURCE[0]}") || die "cannot resolve the runner"
have_hash=$(sha256sum "$self" | cut -d' ' -f1)
[ "$have_hash" = "$want_hash" ] || die "runner hash $have_hash is not the approved $want_hash"

[ -x "$BWRAP" ] || die "bwrap is missing at $BWRAP"

checkout=$(realpath "$(dirname "$self")/..")
[ -L "$test_arg" ] && die "the test is a link: $test_arg"
[ -f "$test_arg" ] || die "the test is not a file: $test_arg"
test_file=$(realpath "$test_arg")
case "$test_file" in
  "$checkout"/tests/*.test.sh) ;;
  *) die "the test must be tests/<name>.test.sh of this checkout: $test_file" ;;
esac
[ "$(dirname "$test_file")" = "$checkout/tests" ] || die "the test must sit directly in tests/"

home=$(realpath -m "${HOME:-/nonexistent}")

outside() {
  local d=$1
  [ "$d" = "/" ] && return 1
  [ "$d" = "$home" ] && return 1
  case "$home/" in
    "$d"/*) return 1 ;;
  esac
  case "$d/" in
    "$home/.claude/"* | "$home/.gemini/"*) return 1 ;;
  esac
  return 0
}

py_prefix=$(python3 -c 'import sys; print(sys.base_prefix)' 2>/dev/null || true)
go_root=$(go env GOROOT 2>/dev/null || true)
git_common=$(git -C "$checkout" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || die "not a git checkout: $checkout"
git_common=$(realpath "$git_common")

shown=("$checkout" "$git_common")
binds=()
tool_path=""
for tool in "$py_prefix" "$go_root"; do
  [ -n "$tool" ] && [ -d "$tool" ] || continue
  tool=$(realpath "$tool")
  case "$tool" in
    /usr | /usr/*) continue ;;
  esac
  shown+=("$tool")
  binds+=(--ro-bind "$tool" "$tool")
  tool_path="$tool_path$tool/bin:"
done

covers=()
for private in .artifacts .workflows; do
  [ -d "$checkout/$private" ] && covers+=(--tmpfs "$checkout/$private")
done
[ -f "$checkout/.claude/settings.local.json" ] && covers+=(--ro-bind-data 9 "$checkout/.claude/settings.local.json")

for d in "${shown[@]}"; do
  outside "$d" || die "refusing to show $d"
  hit=$(find "$d" \( -path "$checkout/.artifacts" -o -path "$checkout/.workflows" \) -prune -o -type s -print -quit 2>/dev/null)
  [ -z "$hit" ] || die "a socket file is inside $d: $hit"
done

git_bind=()
case "$git_common/" in
  "$checkout"/*) ;;
  *) git_bind=(--ro-bind "$git_common" "$git_common") ;;
esac

"$BWRAP" \
  --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
  --ro-bind /etc /etc --dev /dev --proc /proc --tmpfs /tmp \
  "${binds[@]}" "${git_bind[@]}" --ro-bind "$checkout" "$checkout" "${covers[@]}" \
  --chdir "$checkout" --clearenv \
  --setenv PATH "${tool_path}/usr/bin" --setenv HOME /tmp --setenv TMPDIR /tmp --setenv RUN_ISOLATED 1 \
  --unshare-all --die-with-parent --new-session \
  bash "$test_file" </dev/null 9</dev/null 2>&1 | cat
exit "${PIPESTATUS[0]}"
