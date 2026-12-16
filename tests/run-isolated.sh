#!/usr/bin/env bash
# Runs one tests/*.test.sh of this checkout inside a sealed bwrap box: bash tests/run-isolated.sh --sha256 <hash of this file> <test-file>

set -uo pipefail

BWRAP=/usr/bin/bwrap
TIME_LIMIT=1200

die() {
  echo "run-isolated: $*" >&2
  exit 64
}

[ "$#" -eq 3 ] && [ "$1" = "--sha256" ] || die "usage: run-isolated.sh --sha256 <hash> <test-file>"
want_hash=$2
test_arg=$3

self=$(/usr/bin/realpath "${BASH_SOURCE[0]}") || die "cannot resolve the runner"

for fd_path in /proc/$$/fd/*; do
  fd=${fd_path##*/}
  case "$fd" in
    0 | 1 | 2 | *[!0-9]*) continue ;;
  esac
  [ "$(/usr/bin/readlink "$fd_path")" = "$self" ] && continue
  eval "exec $fd>&-"
done

have_hash=$(/usr/bin/sha256sum "$self" | /usr/bin/cut -d' ' -f1)
[ "$have_hash" = "$want_hash" ] || die "runner hash $have_hash is not the approved $want_hash"

[ -x "$BWRAP" ] || die "bwrap is missing at $BWRAP"

limit=$TIME_LIMIT
case "${RUN_ISOLATED_TIMEOUT:-}" in
  "" | *[!0-9]*) ;;
  *) [ "$RUN_ISOLATED_TIMEOUT" -ge 1 ] && [ "$RUN_ISOLATED_TIMEOUT" -lt "$limit" ] && limit=$RUN_ISOLATED_TIMEOUT ;;
esac

checkout=$(/usr/bin/realpath "$(dirname "$self")/..")
[ -L "$test_arg" ] && die "the test is a link: $test_arg"
[ -f "$test_arg" ] || die "the test is not a file: $test_arg"
test_file=$(/usr/bin/realpath "$test_arg")
case "$test_file" in
  "$checkout"/tests/*.test.sh) ;;
  *) die "the test must be tests/<name>.test.sh of this checkout: $test_file" ;;
esac
[ "$(dirname "$test_file")" = "$checkout/tests" ] || die "the test must sit directly in tests/"

[ -n "${HOME:-}" ] && [ "${HOME#/}" != "$HOME" ] || die "HOME must be set to an absolute path"
homes=("$(/usr/bin/realpath -m "$HOME")")
account_home=$(/usr/bin/getent passwd "$(/usr/bin/id -u)" | /usr/bin/cut -d: -f6)
[ -n "$account_home" ] && homes+=("$(/usr/bin/realpath -m "$account_home")")

outside() {
  local d=$1 home sub
  [ "$d" = "/" ] && return 1
  for home in "${homes[@]}"; do
    [ "$d" = "$home" ] && return 1
    case "$home/" in
      "$d"/*) return 1 ;;
    esac
    for sub in .claude .gemini; do
      case "$d/" in
        "$home/$sub/"* | "$(/usr/bin/realpath -m "$home/$sub")/"*) return 1 ;;
      esac
    done
  done
  return 0
}

py_prefix=$(python3 -c 'import sys; print(sys.base_prefix)' 2>/dev/null || true)
go_root=$(GOTOOLCHAIN=local go env GOROOT 2>/dev/null || true)
git_common=$(/usr/bin/git -C "$checkout" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || die "not a git checkout: $checkout"
git_common=$(/usr/bin/realpath "$git_common")

shown=("$checkout" "$git_common")
binds=()
tool_path=""
for tool in "$py_prefix" "$go_root"; do
  [ -n "$tool" ] && [ -d "$tool" ] || continue
  tool=$(/usr/bin/realpath "$tool")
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
done
for d in "${shown[@]}" /usr /etc; do
  hit=$(/usr/bin/find "$d" \( -path "$checkout/.artifacts" -o -path "$checkout/.workflows" \) -prune -o \( -type s -o -type p -o -type b -o -type c \) -print -quit 2>/dev/null)
  find_rc=$?
  [ -z "$hit" ] || die "a socket, pipe or device file is inside $d: $hit"
  if [ "$find_rc" -ne 0 ]; then
    case "$d" in
      /usr | /etc) echo "run-isolated: note: some folders under $d could not be read and were not searched" >&2 ;;
      *) die "cannot search every folder under $d" ;;
    esac
  fi
done

git_bind=()
case "$git_common/" in
  "$checkout"/*) ;;
  *) git_bind=(--ro-bind "$git_common" "$git_common") ;;
esac

seccomp_py='
import os, struct, sys
machine = os.uname().machine
if machine == "x86_64":
    arch, nrs, x32 = 0xC000003E, (248, 249, 250), True
elif machine == "aarch64":
    arch, nrs, x32 = 0xC00000B7, (217, 218, 219), False
else:
    sys.exit(70)
sock = 41 if x32 else 198
nrs += (425,)
KILL, ALLOW, EPERM = 0x80000000, 0x7FFF0000, 0x00050001
ins = [(0x20, 0, 0, 4), (0x15, 1, 0, arch), (0x06, 0, 0, KILL), (0x20, 0, 0, 0)]
if x32:
    ins += [(0x35, 0, 1, 0x40000000), (0x06, 0, 0, KILL)]
n = len(nrs)
ins += [(0x15, n + 4 - i, 0, nr) for i, nr in enumerate(nrs)]
ins += [(0x15, 1, 0, sock), (0x06, 0, 0, ALLOW), (0x20, 0, 0, 16), (0x15, 1, 0, 38), (0x06, 0, 0, ALLOW), (0x06, 0, 0, EPERM)]
fd = os.memfd_create("seccomp")
os.write(fd, b"".join(struct.pack("=HBBI", *i) for i in ins))
rfd = os.open("/proc/self/fd/%d" % fd, os.O_RDONLY)
os.close(fd)
os.set_inheritable(rfd, True)
if len(sys.argv) > 1:
    os.execve(sys.argv[1], [sys.argv[1], "--seccomp", str(rfd)] + sys.argv[2:], {})
'
python3 -c "$seccomp_py" || die "cannot build the seccomp filter that blocks the kernel keyring"

launch() {
  /usr/bin/timeout --kill-after=10 "$limit" python3 -c "$seccomp_py" "$BWRAP" \
  --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
  --ro-bind /etc /etc --dev /dev --proc /proc --ro-bind /dev/null /proc/keys --ro-bind /dev/null /proc/key-users --tmpfs /tmp \
  "${binds[@]}" "${git_bind[@]}" --ro-bind "$checkout" "$checkout" "${covers[@]}" \
  --chdir "$checkout" --clearenv \
  --setenv PATH "${tool_path}/usr/bin" --setenv HOME /tmp --setenv TMPDIR /tmp --setenv RUN_ISOLATED 1 \
  --unshare-all --die-with-parent --new-session \
  bash "$test_file" </dev/null 255>&- 2>&1 | /usr/bin/cat
  return "${PIPESTATUS[0]}"
}

started=$SECONDS
if [ -f "$checkout/.claude/settings.local.json" ]; then
  launch 9</dev/null
else
  launch
fi
code=$?
if { [ "$code" -eq 124 ] || [ "$code" -eq 137 ]; } && [ "$((SECONDS - started))" -ge "$limit" ]; then
  echo "run-isolated: the test passed its time limit of $limit s and was killed" >&2
  exit 124
fi
exit "$code"
