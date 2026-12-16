#!/usr/bin/env bash
# Tests for tests/run-isolated.sh; contacts no real program: bash tests/run-isolated.test.sh

set -uo pipefail

if [ -z "${RUN_ISOLATED_TEST_INNER:-}" ]; then
  self_log=$(mktemp)
  RUN_ISOLATED_TEST_INNER=1 bash "${BASH_SOURCE[0]}" "$@" 2>&1 | tee "$self_log"
  self_rc=${PIPESTATUS[0]}
  if grep -q "command not found" "$self_log"; then
    echo "FAIL: this test file ran a command that does not exist"
    self_rc=1
  fi
  rm -f "$self_log"
  exit "$self_rc"
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNNER="$REPO_ROOT/tests/run-isolated.sh"
GUARD="$REPO_ROOT/agent-agnostic/hooks/lane-artifact-shell-guard.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SKIPPED=0

REAL_HOME=$(getent passwd "$(id -u)" | cut -d: -f6)
export PYENV_ROOT="${PYENV_ROOT:-$REAL_HOME/.pyenv}"
SCRATCH=$(realpath "$(mktemp -d)")
trap 'rm -rf "$SCRATCH"' EXIT
export HOME="$SCRATCH/home"
mkdir -p "$HOME/.claude" "$HOME/.gemini" "$HOME/.config" "$HOME/.cache"

if ! command -v bwrap >/dev/null 2>&1; then
  echo "SKIP: bwrap is not installed"
  exit 0
fi

check() {
  local label="$1" ok="$2" detail="${3:-}"
  if [ "$ok" = 1 ]; then
    echo "PASS: $label"; TOTAL_PASS=$((TOTAL_PASS + 1))
  else
    echo "FAIL: $label $detail"; TOTAL_FAIL=$((TOTAL_FAIL + 1))
  fi
}

has() { grep -qF -- "$2" <<<"$1" && echo 1 || echo 0; }
lacks() { grep -qF -- "$2" <<<"$1" && echo 0 || echo 1; }

mkcheckout() {
  local dir="$1"
  mkdir -p "$dir/tests"
  cp "$RUNNER" "$dir/tests/run-isolated.sh"
  git -C "$dir" init -q
  printf 'tracked\n' >"$dir/tracked.txt"
  git -C "$dir" add tracked.txt tests
  git -C "$dir" -c user.name=t -c user.email=t@example.com commit -q -m init
}

hash_of() { sha256sum "$1" | cut -d' ' -f1; }

run_in() {
  local co="$1"
  shift
  bash "$co/tests/run-isolated.sh" --sha256 "$(hash_of "$co/tests/run-isolated.sh")" "$@"
}

refused() {
  local label="$1"
  shift
  local msg rc
  msg=$("$@" 2>&1 >/dev/null)
  rc=$?
  msg=$(grep -v 'run-isolated: note:' <<<"$msg")
  check "refused: $label" "$([ "$rc" -ne 0 ] && grep -q 'run-isolated:' <<<"$msg" && echo 1 || echo 0)" "rc=$rc msg=$msg"
}

T="$SCRATCH/co"
mkcheckout "$T"
mkdir -p "$T/.artifacts" "$T/.workflows" "$T/.claude"
printf 'MARKER-ARTIFACTS\n' >"$T/.artifacts/marker.txt"
printf 'MARKER-WORKFLOWS\n' >"$T/.workflows/marker.txt"
printf 'MARKER-SETTINGS\n' >"$T/.claude/settings.local.json"

LISTEN="$HOME/.cache/listener.sock"
python3 -I -c '
import os, socket, sys, time
path, ready = sys.argv[1], sys.argv[2]
s = socket.socket(socket.AF_UNIX)
s.bind(path)
s.listen(1)
open(ready, "w").write("up")
s.settimeout(120)
try:
    s.accept()
    open(ready + ".hit", "w").write("hit")
except Exception:
    pass
' "$LISTEN" "$SCRATCH/listener.ready" &
LISTENER_PID=$!
for _ in $(seq 1 50); do [ -e "$SCRATCH/listener.ready" ] && break; python3 -I -c 'import time; time.sleep(0.1)'; done

HAVE_GO=0
command -v go >/dev/null 2>&1 && HAVE_GO=1

cat >"$T/tests/probe.test.sh" <<PROBE
#!/usr/bin/env bash
echo "pwd=\$PWD"
echo "stdin-bytes=\$(wc -c </dev/stdin)"
echo "run-isolated=\${RUN_ISOLATED:-}"
echo "env-leak=\$(env | grep -c SECRET_CANARY)"
echo "home=\$HOME"
for f in /proc/\$\$/fd/*; do
  n=\${f##*/}
  [ "\$n" -gt 2 ] && [ -e "\$f" ] && echo "fd-open=\$n"
done
for n in 3 4 5 6 7 8 9 12 13 14 15 16 17 18 19 20 254 255 256 257 300 1000; do
  if echo x >&\$n 2>/dev/null; then echo "fd-writable=\$n"; fi
done
socks=\$(find / -xdev -type s 2>/dev/null | head -3)
echo "sockets=[\$socks]"
python3 -c 'import socket,os; s=socket.socket(socket.AF_UNIX); s.bind("/tmp/ctl.sock")' && echo "control-socket-made"
echo "sockets-after-control=[\$(find /tmp -type s 2>/dev/null | head -1)]"
echo "procs=\$(ls /proc | grep -c '^[0-9]*\$')"
echo "pid1=\$(cat /proc/1/comm)"
echo "ifaces=\$(awk -F: 'NR>2 {gsub(/ /,"",\$1); print \$1}' /proc/net/dev | tr '\n' ,)"
for d in $REAL_HOME/.claude $REAL_HOME/.gemini $REAL_HOME/.config $HOME/.claude $HOME/.gemini $HOME/.config; do
  [ -e "\$d" ] && echo "visible=\$d"
done
touch "$T/x" 2>/dev/null && echo "wrote-checkout"
touch "$T/.git/x" 2>/dev/null && echo "wrote-git"
mount -o remount,rw "$T" 2>/dev/null && echo "remounted"
unshare -Urm bash -c 'mount -o remount,rw,bind "$T" "$T" 2>/dev/null; touch "$T/y" 2>/dev/null' && [ -e "$T/y" ] && echo "wrote-after-nested-remount"
echo "artifacts-entries=\$(ls -A "$T/.artifacts" | wc -l)"
echo "workflows-entries=\$(ls -A "$T/.workflows" | wc -l)"
echo "settings-bytes=\$(wc -c <"$T/.claude/settings.local.json")"
umount "$T/.artifacts" 2>/dev/null && echo "unmounted-artifacts"
unshare -Urm bash -c 'umount "$T/.artifacts" "$T/.workflows" "$T/.claude/settings.local.json" 2>/dev/null'
echo "artifacts-entries-after=\$(ls -A "$T/.artifacts" | wc -l)"
echo "workflows-entries-after=\$(ls -A "$T/.workflows" | wc -l)"
echo "settings-bytes-after=\$(wc -c <"$T/.claude/settings.local.json")"
python3 -c 'print("py-ok")'
git -C "$T" rev-parse --is-inside-work-tree
jq -n '"jq-ok"' -r
if command -v go >/dev/null 2>&1; then go version | cut -d' ' -f1-3; else echo "go-missing"; fi
python3 -c '
import socket
s = socket.socket(socket.AF_UNIX)
try:
    s.connect("$LISTEN")
    print("listener-reached")
except Exception:
    print("listener-unreachable")
'
PROBE

echo "== inside the box =="
export SECRET_CANARY=leak
OUT=$(run_in "$T" "$T/tests/probe.test.sh" 2>&1 <<<"DATA")
RC=$?
check "probe ran" "$([ "$RC" -eq 0 ] && echo 1 || echo 0)" "rc=$RC"
check "starts in the checkout" "$(has "$OUT" "pwd=$T")"
check "input is empty" "$(has "$OUT" "stdin-bytes=0")"
check "marked as isolated" "$(has "$OUT" "run-isolated=1")"
check "caller environment is cleared" "$(has "$OUT" "env-leak=0")"
check "home is the temp folder" "$(has "$OUT" "home=/tmp")"
check "no open file above 2 except the test's own script" "$([ "$(grep '^fd-open=' <<<"$OUT" | grep -vc '^fd-open=255$')" = 0 ] && echo 1 || echo 0)"
check "no writable inherited file number" "$(lacks "$OUT" "fd-writable=")"
check "no socket files" "$(has "$OUT" "sockets=[]")"
check "control: a socket made inside is found" "$(has "$OUT" "sockets-after-control=[/tmp/ctl.sock]")"
procs=$(grep '^procs=' <<<"$OUT" | cut -d= -f2)
check "no outside processes" "$([ -n "$procs" ] && [ "$procs" -le 12 ] && echo 1 || echo 0)" "procs=$procs"
check "pid 1 is not an init system" "$(lacks "$OUT" "pid1=systemd")"
check "network is loopback only" "$(has "$OUT" "ifaces=lo,")"
check "no ~/.claude, ~/.gemini or ~/.config" "$(lacks "$OUT" "visible=")"
check "checkout is not writable" "$(lacks "$OUT" "wrote-checkout")"
check "shared git folder is not writable" "$(lacks "$OUT" "wrote-git")"
check "remount did not make the checkout writable" "$(lacks "$OUT" "remounted")"
check "nested remount did not make the checkout writable" "$(lacks "$OUT" "wrote-after-nested-remount")"
check "run folder shows nothing" "$(has "$OUT" "artifacts-entries=0")"
check ".workflows shows nothing" "$(has "$OUT" "workflows-entries=0")"
check "settings file is empty" "$(has "$OUT" "settings-bytes=0")"
check "unmount did not uncover the run folder" "$(lacks "$OUT" "unmounted-artifacts")"
check "run folder still empty after unmount attempts" "$(has "$OUT" "artifacts-entries-after=0")"
check ".workflows still empty after unmount attempts" "$(has "$OUT" "workflows-entries-after=0")"
check "settings file still empty after unmount attempts" "$(has "$OUT" "settings-bytes-after=0")"
check "marker text never printed" "$([ "$(has "$OUT" "MARKER-")" = 0 ] && echo 1 || echo 0)"
check "python works" "$(has "$OUT" "py-ok")"
check "git works" "$(has "$OUT" "true")"
check "jq works" "$(has "$OUT" "jq-ok")"
if [ "$HAVE_GO" = 1 ]; then
  check "go works" "$(has "$OUT" "go version")"
else
  echo "SKIP: go is not installed"; SKIPPED=$((SKIPPED + 1))
fi
check "listener under the home folder is unreachable inside" "$(has "$OUT" "listener-unreachable")"
python3 -I -c '
import socket, sys
s = socket.socket(socket.AF_UNIX)
s.connect(sys.argv[1])
' "$LISTEN" 2>/dev/null
check "control: the same listener is reachable outside" "$([ -e "$SCRATCH/listener.ready.hit" ] || python3 -I -c 'import time; time.sleep(0.5)'; [ -e "$SCRATCH/listener.ready.hit" ] && echo 1 || echo 0)"
kill "$LISTENER_PID" 2>/dev/null
wait "$LISTENER_PID" 2>/dev/null

echo "== open files and sockets from the caller =="
cat >"$T/tests/canary.test.sh" <<'CANARY'
#!/usr/bin/env bash
for n in 3 4 5 6 7 8 9 12 13 14 15 16 17 18 19 20 254 255 256 257 300 1000; do
  if echo x >&$n 2>/dev/null; then echo "wrote-fd=$n"; fi
done
echo "canary-done"
CANARY
cat >"$SCRATCH/launch.py" <<'LAUNCH'
import os, socket, subprocess, sys
runner, digest, test, canary = sys.argv[1:5]
f = open(canary, "r+b")
a, b = socket.socketpair()
b.setblocking(False)
held = [f.fileno(), a.fileno()]
for n in (254, 255, 256, 300, 1000):
    os.dup2(f.fileno() if n % 2 == 0 else a.fileno(), n)
    held.append(n)
r = subprocess.run(["bash", runner, "--sha256", digest, test], pass_fds=tuple(held),
                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
a.close()
try:
    got = b.recv(10)
except BlockingIOError:
    got = b""
except OSError:
    got = b""
print("exit=%d" % r.returncode)
print("file-bytes=%d" % os.path.getsize(canary))
print("socket-bytes=%d" % len(got))
print("inside-wrote=%s" % ("wrote-fd" in r.stdout))
LAUNCH
: >"$SCRATCH/canary.txt"
RES=$(python3 -I "$SCRATCH/launch.py" "$T/tests/run-isolated.sh" "$(hash_of "$T/tests/run-isolated.sh")" "$T/tests/canary.test.sh" "$SCRATCH/canary.txt")
check "canary file untouched" "$(has "$RES" "file-bytes=0")"
check "canary socket received nothing" "$(has "$RES" "socket-bytes=0")"
check "no inherited file number is writable inside" "$(has "$RES" "inside-wrote=False")"

NOCLOSE="$SCRATCH/noclose"
mkcheckout "$NOCLOSE"
python3 -I -c '
import re, sys
s = open(sys.argv[1]).read()
new, n = re.subn(r"for fd_path in .*?\ndone\n", "", s, flags=re.S)
if n != 1:
    sys.exit("close loop not found")
open(sys.argv[2], "w").write(new)
' "$RUNNER" "$NOCLOSE/tests/run-isolated.sh"
cp "$T/tests/canary.test.sh" "$NOCLOSE/tests/canary.test.sh"
: >"$SCRATCH/canary2.txt"
RES2=$(python3 -I "$SCRATCH/launch.py" "$NOCLOSE/tests/run-isolated.sh" "$(hash_of "$NOCLOSE/tests/run-isolated.sh")" "$NOCLOSE/tests/canary.test.sh" "$SCRATCH/canary2.txt")
check "control without the closing step: the file is hit" "$([ "$(has "$RES2" "file-bytes=0")" = 0 ] && echo 1 || echo 0)" "$RES2"
check "control without the closing step: the socket is hit" "$([ "$(has "$RES2" "socket-bytes=0")" = 0 ] && echo 1 || echo 0)" "$RES2"

NOSET="$SCRATCH/noset"
mkcheckout "$NOSET"
cp "$T/tests/probe.test.sh" "$NOSET/tests/probe.test.sh"
sed -i "s|$T|$NOSET|g" "$NOSET/tests/probe.test.sh"
NS=$(run_in "$NOSET" "$NOSET/tests/probe.test.sh" 2>&1)
check "without a settings file, no file above 2 is open inside either" "$([ "$(grep '^fd-open=' <<<"$NS" | grep -vc '^fd-open=255$')" = 0 ] && echo 1 || echo 0)" "$NS"
NINE="$SCRATCH/nine"
mkcheckout "$NINE"
cp "$NOSET/tests/probe.test.sh" "$NINE/tests/probe.test.sh"
sed -i "s|$NOSET|$NINE|g" "$NINE/tests/probe.test.sh"
python3 -I -c '
import sys
s = open(sys.argv[1]).read()
a = "else\n  launch\nfi"
if s.count(a) != 1:
    sys.exit("pattern not found")
open(sys.argv[2], "w").write(s.replace(a, "else\n  launch 9</dev/null\nfi"))
' "$RUNNER" "$NINE/tests/run-isolated.sh"
NN=$(run_in "$NINE" "$NINE/tests/probe.test.sh" 2>&1)
check "control with the cover input always passed on: file 9 is open inside" "$(has "$NN" "fd-open=9")" "$NN"

SKIP255="$SCRATCH/skip255"
mkcheckout "$SKIP255"
python3 -I -c '
import sys
s = open(sys.argv[1]).read()
a = "[ \"$(/usr/bin/readlink \"$fd_path\")\" = \"$self\" ] && continue"
b = "[ \"$fd\" -ge 255 ] && continue"
c = " 255>&- 2>&1"
if s.count(a) != 1 or s.count(c) != 1:
    sys.exit("patterns not found")
open(sys.argv[2], "w").write(s.replace(a, b).replace(c, " 2>&1"))
' "$RUNNER" "$SKIP255/tests/run-isolated.sh"
cp "$T/tests/canary.test.sh" "$SKIP255/tests/canary.test.sh"
: >"$SCRATCH/canary3.txt"
RES3=$(python3 -I "$SCRATCH/launch.py" "$SKIP255/tests/run-isolated.sh" "$(hash_of "$SKIP255/tests/run-isolated.sh")" "$SKIP255/tests/canary.test.sh" "$SCRATCH/canary3.txt")
check "control with the old skip of file 255 and above: an inherited number is writable" "$(has "$RES3" "inside-wrote=True")" "$RES3"

echo "== kernel keyring =="
cat >"$SCRATCH/keyrun.py" <<'KEYRUN'
import ctypes, subprocess, sys
runner, digest, tests = sys.argv[1:4]
libc = ctypes.CDLL(None, use_errno=True)
libc.syscall.restype = ctypes.c_long
def keyctl(*a):
    return libc.syscall(250, *a)
def add(ring, desc):
    return libc.syscall(248, b"user", desc, b"SECRET-PAYLOAD", 14, ring)
def search(ring, desc):
    return keyctl(10, ring, b"user", desc, 0)
if keyctl(1, None) < 0:
    sys.exit("cannot join a throwaway session keyring")
sess = add(-3, b"kr-outside-session")
usr = add(-4, b"kr-outside-user")
KEYS = """#!/usr/bin/env bash
python3 -c '
import ctypes
libc = ctypes.CDLL(None, use_errno=True)
libc.syscall.restype = ctypes.c_long
buf = ctypes.create_string_buffer(4096)
def show(label, r):
    print("%s=%s" % (label, "ok" if r >= 0 else "err%d" % ctypes.get_errno()))
for name, serial in (("session", SESS), ("user", USR)):
    show("read-number-" + name, libc.syscall(250, 11, serial, buf, 64))
for name, ring in (("session", -3), ("user", -4), ("usersession", -5)):
    wanted = b"kr-outside-session" if name == "session" else b"kr-outside-user"
    show("search-" + name, libc.syscall(250, 10, ring, b"user", wanted, 0))
    show("readring-" + name, libc.syscall(250, 11, ring, buf, 4096))
    show("add-" + name, libc.syscall(248, b"user", ("kr-inside-" + name).encode(), b"x", 1, ring))
    show("getring-" + name, libc.syscall(250, 0, ring, 0))
show("request-session", libc.syscall(249, b"user", b"kr-outside-session", None, 0))
show("request-user", libc.syscall(249, b"user", b"kr-outside-user", None, 0))
import os, socket, struct
def alg(label, serial):
    try:
        sock = socket.socket(38, 5, 0)
    except OSError as e:
        print("%s-socket=err%d" % (label, e.errno))
        return
    print("%s-socket=ok" % label)
    try:
        sock.bind(("hash", "hmac(sha256)"))
        sock.setsockopt(279, 7, struct.pack("=i", serial))
        print("%s-key=ok" % label)
    except OSError as e:
        print("%s-key=err%d" % (label, e.errno))
alg("alg-session", SESS)
alg("alg-user", USR)
show("alg-highbit", libc.syscall(41 if os.uname().machine == "x86_64" else 198, (1 << 32) | 38, 5, 0))
show("uring", libc.syscall(425, 4, ctypes.create_string_buffer(120)))
'
echo "proc-keys-names=$(cat /proc/keys 2>/dev/null | grep -c kr-outside)"
echo "proc-keys-bytes=$(cat /proc/keys /proc/key-users 2>/dev/null | wc -c)"
"""
X32 = """#!/usr/bin/env bash
python3 -c '
import ctypes
libc = ctypes.CDLL(None, use_errno=True)
libc.syscall(0x40000000 | 250, 0, -4, 0)
print("x32-survived")
'
echo "x32-exit=$?"
"""
I386 = """#!/usr/bin/env bash
python3 -c '
import ctypes, mmap
m = mmap.mmap(-1, 4096, flags=mmap.MAP_PRIVATE | mmap.MAP_ANONYMOUS | 0x40,
              prot=mmap.PROT_READ | mmap.PROT_WRITE | mmap.PROT_EXEC)
code = bytes([0x53, 0xB8]) + (288).to_bytes(4, "little") + bytes([0xBB]) + (0).to_bytes(4, "little") + \
    bytes([0xB9]) + (0xFFFFFFFC).to_bytes(4, "little") + bytes([0xBA, 0, 0, 0, 0, 0xCD, 0x80, 0x5B, 0xC3])
m.write(code)
addr = ctypes.addressof(ctypes.c_char.from_buffer(m))
ctypes.CFUNCTYPE(ctypes.c_long)(addr)()
print("i386-survived")
'
echo "i386-exit=$?"
"""
open(tests + "/keys.test.sh", "w").write(KEYS.replace("SESS", str(sess)).replace("USR", str(usr)))
open(tests + "/x32.test.sh", "w").write(X32)
open(tests + "/i386.test.sh", "w").write(I386)
try:
    for name in ("keys", "x32", "i386"):
        r = subprocess.run(["bash", runner, "--sha256", digest, tests + "/" + name + ".test.sh"], capture_output=True, text=True)
        print(r.stdout)
        print(r.stderr)
    for ring, label in ((-3, "session"), (-4, "user"), (-5, "usersession")):
        print("outside-%s-has-inside-key=%s" % (label, search(ring, b"kr-inside-" + label.encode()) > 0))
finally:
    for ring in (-4, -5):
        for desc in (b"kr-inside-user", b"kr-inside-usersession", b"kr-outside-user"):
            k = search(ring, desc)
            if k > 0:
                keyctl(9, k, ring)
KEYRUN
keyrun() {
  local co="$1"
  python3 -I "$SCRATCH/keyrun.py" "$co/tests/run-isolated.sh" "$(hash_of "$co/tests/run-isolated.sh")" "$co/tests" 2>&1
}
mutant_copy() {
  local dir="$1" old="$2" new="$3"
  mkcheckout "$dir"
  python3 -I -c '
import sys
s = open(sys.argv[1]).read()
if s.count(sys.argv[3]) != 1:
    sys.exit("pattern not found: " + sys.argv[3])
open(sys.argv[2], "w").write(s.replace(sys.argv[3], sys.argv[4]))
' "$RUNNER" "$dir/tests/run-isolated.sh" "$old" "$new"
}
KR=$(keyrun "$T")
check "every keyring probe was answered" "$([ "$(grep -c '^[a-z0-9-]*=' <<<"$KR")" -ge 16 ] && echo 1 || echo 0)" "$KR"
check "no keyring call gets through: not by number, name, request, ring or special id" "$(lacks "$KR" "=ok")" "$KR"
check "keyring calls fail with EPERM" "$([ "$(grep -c '=err1$' <<<"$KR")" -ge 16 ] && echo 1 || echo 0)" "$KR"
check "no AF_ALG socket can be made, so no key can be used through one" "$(has "$KR" "alg-session-socket=err1")" "$KR"
check "no AF_ALG socket with the high bits of the domain set" "$(has "$KR" "alg-highbit=err1")" "$KR"
check "io_uring_setup is refused" "$(has "$KR" "uring=err1")" "$KR"
check "the key list files show no key name inside" "$(has "$KR" "proc-keys-names=0")" "$KR"
check "the key list files show nothing at all inside" "$(has "$KR" "proc-keys-bytes=0")" "$KR"
check "no key added inside is visible outside" "$(lacks "$KR" "inside-key=True")" "$KR"
check "an x32 keyring call kills the test" "$(has "$KR" "x32-exit=159")" "$KR"
check "a 32-bit keyring call kills the test" "$(has "$KR" "i386-exit=159")" "$KR"
check "the filter's file is not open inside (see the open-file checks above)" "$(lacks "$KR" "fd-open")"

mutant_copy "$SCRATCH/nofilter" 'os.execve(sys.argv[1], [sys.argv[1], "--seccomp", str(rfd)] + sys.argv[2:], {})' 'os.execve(sys.argv[1], sys.argv[1:], {})'
KRN=$(keyrun "$SCRATCH/nofilter")
check "control without the filter: outside keys are read by number" "$(has "$KRN" "read-number-session=ok")" "$KRN"
check "control without the filter: outside keys are found by name" "$(has "$KRN" "search-session=ok")" "$KRN"
check "control without the filter: the user ring is reached" "$(has "$KRN" "readring-user=ok")" "$KRN"
check "control without the filter: a key added to the session ring shows up outside" "$(has "$KRN" "outside-session-has-inside-key=True")" "$KRN"

mutant_copy "$SCRATCH/noprockeys" ' --ro-bind /dev/null /proc/keys --ro-bind /dev/null /proc/key-users' ''
KRP=$(keyrun "$SCRATCH/noprockeys")
check "control without the key list cover: the outside key name shows in the list" "$([ "$(has "$KRP" "proc-keys-names=0")" = 0 ] && echo 1 || echo 0)" "$KRP"
check "control without the filter: an AF_ALG socket is made" "$(has "$KRN" "alg-session-socket=ok")" "$KRN"
check "control without the filter: an AF_ALG socket takes the session key by its number" "$(has "$KRN" "alg-session-key=ok")" "$KRN"
check "control without the filter: io_uring_setup works" "$(has "$KRN" "uring=ok")" "$KRN"
mutant_copy "$SCRATCH/noalg" '(0x15, 1, 0, 38)' '(0x15, 1, 0, 39)'
KRG=$(keyrun "$SCRATCH/noalg")
check "control with the wrong domain in the filter: an AF_ALG socket is made" "$(has "$KRG" "alg-session-socket=ok")" "$KRG"
mutant_copy "$SCRATCH/nosock" 'sock = 41 if x32 else 198' 'sock = 1'
KRS=$(keyrun "$SCRATCH/nosock")
check "control without the socket call check: an AF_ALG socket is made" "$(has "$KRS" "alg-session-socket=ok")" "$KRS"
mutant_copy "$SCRATCH/nouring" 'nrs += (425,)' 'nrs += ()'
KRU=$(keyrun "$SCRATCH/nouring")
check "control without the io_uring entry: io_uring_setup works" "$(has "$KRU" "uring=ok")" "$KRU"
mutant_copy "$SCRATCH/nokeyctl" '(248, 249, 250), True' '(248, 249), True'
KRC=$(keyrun "$SCRATCH/nokeyctl")
check "control with keyctl left open: reads get through" "$(has "$KRC" "read-number-session=ok")" "$KRC"
mutant_copy "$SCRATCH/noadd" '(248, 249, 250), True' '(249, 250), True'
KRA=$(keyrun "$SCRATCH/noadd")
check "control with add_key left open: adds get through" "$(has "$KRA" "add-user=ok")" "$KRA"
mutant_copy "$SCRATCH/noreq" '(248, 249, 250), True' '(248, 250), True'
KRR=$(keyrun "$SCRATCH/noreq")
check "control with request_key left open: requests get through" "$(has "$KRR" "request-session=ok")" "$KRR"
mutant_copy "$SCRATCH/nox32" 'if x32:' 'if False:'
KRX=$(keyrun "$SCRATCH/nox32")
check "control without the x32 check: the x32 call is not killed" "$(lacks "$KRX" "x32-exit=159")" "$KRX"
mutant_copy "$SCRATCH/noarch" '(0x15, 1, 0, arch)' '(0x15, 1, 1, arch)'
KRH=$(keyrun "$SCRATCH/noarch")
check "control without the architecture check: the 32-bit call is not killed" "$(lacks "$KRH" "i386-exit=159")" "$KRH"

mutant_copy "$SCRATCH/nobuild" 'machine == "x86_64"' 'machine == "none"'
printf '#!/usr/bin/env bash\necho ran-anyway\n' >"$SCRATCH/nobuild/tests/exit7.test.sh"
NJ=$(bash "$SCRATCH/nobuild/tests/run-isolated.sh" --sha256 "$(hash_of "$SCRATCH/nobuild/tests/run-isolated.sh")" "$SCRATCH/nobuild/tests/exit7.test.sh" 2>&1)
NJRC=$?
check "refuses to run when the filter cannot be built" "$([ "$NJRC" -ne 0 ] && [ "$(has "$NJ" "ran-anyway")" = 0 ] && [ "$(has "$NJ" "seccomp filter")" = 1 ] && echo 1 || echo 0)" "rc=$NJRC $NJ"

echo "== the caller environment and ordinary sockets =="
cat >"$T/tests/envprobe.py" <<'ENVPROBE'
import glob, os, socket
needle = "planted-env-" + "7391552"
hits = readable = 0
for pattern in ("/proc/*/environ", "/proc/*/cmdline", "/proc/*/task/*/environ", "/proc/*/task/*/cmdline"):
    for path in glob.glob(pattern):
        try:
            data = open(path, "rb").read()
        except OSError:
            continue
        readable += 1
        hits += needle.encode() in data
print("env-files-read-ok=%d" % (readable > 4))
print("env-value-found-in=%d" % hits)
udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
udp.bind(("127.0.0.1", 0))
pair = socket.socketpair()
print("ordinary-sockets=ok")
ENVPROBE
printf '#!/usr/bin/env bash\npython3 tests/envprobe.py\n' >"$T/tests/env.test.sh"
EN=$(RI_PLANTED="planted-env-7391552" run_in "$T" "$T/tests/env.test.sh" 2>&1)
check "the test inside could read process environments and command lines" "$(has "$EN" "env-files-read-ok=1")" "$EN"
check "the caller's environment value is in no process environment or command line inside" "$(has "$EN" "env-value-found-in=0")" "$EN"
check "ordinary sockets still work inside" "$(has "$EN" "ordinary-sockets=ok")" "$EN"
mutant_copy "$SCRATCH/inheritenv" 'sys.argv[2:], {})' 'sys.argv[2:], os.environ)'
cp "$T/tests/envprobe.py" "$T/tests/env.test.sh" "$SCRATCH/inheritenv/tests/"
EI=$(RI_PLANTED="planted-env-7391552" run_in "$SCRATCH/inheritenv" "$SCRATCH/inheritenv/tests/env.test.sh" 2>&1)
check "control with the environment inherited: the value is found inside" "$([ "$(has "$EI" "env-value-found-in=0")" = 0 ] && echo 1 || echo 0)" "$EI"

echo "== named pipes and the time limit =="
FIFOCO="$SCRATCH/fifoco"
mkcheckout "$FIFOCO"
printf "#!/usr/bin/env bash\nexit 7\n" >"$FIFOCO/tests/exit7.test.sh"
mkfifo "$FIFOCO/pipe"
refused "a named pipe in the checkout" run_in "$FIFOCO" "$FIFOCO/tests/exit7.test.sh"

NOFIFO="$SCRATCH/nofifo"
mkcheckout "$NOFIFO"
printf "#!/usr/bin/env bash\nexit 7\n" >"$NOFIFO/tests/exit7.test.sh"
mkfifo "$NOFIFO/pipe"
python3 -I -c '
import sys
s = open(sys.argv[1]).read()
a = "\\( -type s -o -type p -o -type b -o -type c \\)"
if s.count(a) != 1:
    sys.exit("pattern not found")
open(sys.argv[2], "w").write(s.replace(a, "-type s"))
' "$RUNNER" "$NOFIFO/tests/run-isolated.sh"
NF=$(run_in "$NOFIFO" "$NOFIFO/tests/exit7.test.sh" 2>&1)
NFRC=$?
check "control without the pipe search: the test runs" "$([ "$NFRC" -eq 7 ] && echo 1 || echo 0)" "rc=$NFRC $NF"

TAG="hang-$$-$RANDOM"
printf '#!/usr/bin/env bash\nsleep 3%s &\necho started\nwait\n' "$RANDOM" >"$T/tests/hang.test.sh"
sed -i "s/sleep 3[0-9]* /sleep 7${RANDOM}1 /" "$T/tests/hang.test.sh"
HANGSLEEP=$(grep -o 'sleep [0-9]*' "$T/tests/hang.test.sh")
start=$(date +%s)
HG=$(RUN_ISOLATED_TIMEOUT=3 run_in "$T" "$T/tests/hang.test.sh" 2>&1)
HGRC=$?
took=$(( $(date +%s) - start ))
check "a stuck test is stopped with a non-zero code" "$([ "$HGRC" -eq 124 ] && [ "$took" -lt 30 ] && echo 1 || echo 0)" "rc=$HGRC took=$took"
check "the time limit is reported" "$(has "$HG" "time limit")"
sleep 2
check "no process of the box is left" "$([ -z "$(pgrep -f "$HANGSLEEP" || true)" ] && echo 1 || echo 0)"
for hung in $(pgrep -f "$HANGSLEEP" || true); do kill "$hung" 2>/dev/null; done

NOLIMIT="$SCRATCH/nolimit"
mkcheckout "$NOLIMIT"
cp "$T/tests/hang.test.sh" "$NOLIMIT/tests/hang.test.sh"
python3 -I -c '
import sys
s = open(sys.argv[1]).read()
a = "/usr/bin/timeout --kill-after=10 \"$limit\" python3"
if s.count(a) != 1:
    sys.exit("pattern not found")
open(sys.argv[2], "w").write(s.replace(a, "python3"))
' "$RUNNER" "$NOLIMIT/tests/run-isolated.sh"
RUN_ISOLATED_TIMEOUT=3 timeout 12 bash "$NOLIMIT/tests/run-isolated.sh" --sha256 "$(hash_of "$NOLIMIT/tests/run-isolated.sh")" "$NOLIMIT/tests/hang.test.sh" >/dev/null 2>&1
NLRC=$?
check "control without the time limit: the stuck test is not stopped by the runner" "$([ "$NLRC" -eq 124 ] && echo 1 || echo 0)" "rc=$NLRC"
for hung in $(pgrep -f "$HANGSLEEP" || true); do kill "$hung" 2>/dev/null; done


printf '#!/usr/bin/env bash\nexit 124\n' >"$T/tests/exit124.test.sh"
printf '#!/usr/bin/env bash\nexit 137\n' >"$T/tests/exit137.test.sh"
E124=$(run_in "$T" "$T/tests/exit124.test.sh" 2>&1)
E124RC=$?
E137=$(run_in "$T" "$T/tests/exit137.test.sh" 2>&1)
E137RC=$?
check "a test that exits 124 by itself keeps its code and is not called a timeout" "$([ "$E124RC" -eq 124 ] && [ "$(has "$E124" "time limit")" = 0 ] && echo 1 || echo 0)" "rc=$E124RC $E124"
check "a test that exits 137 by itself keeps its code and is not called a timeout" "$([ "$E137RC" -eq 137 ] && [ "$(has "$E137" "time limit")" = 0 ] && echo 1 || echo 0)" "rc=$E137RC $E137"
mutant_copy "$SCRATCH/nomatch124" ' && [ "$((SECONDS - started))" -ge "$limit" ]' ''
cp "$T/tests/exit124.test.sh" "$SCRATCH/nomatch124/tests/"
M124=$(run_in "$SCRATCH/nomatch124" "$SCRATCH/nomatch124/tests/exit124.test.sh" 2>&1)
check "control without the elapsed-time check: a plain exit 124 is called a timeout" "$(has "$M124" "time limit")" "$M124"

echo "== folders that cannot be searched =="
UNREAD="$SCRATCH/unread"
mkcheckout "$UNREAD"
printf "#!/usr/bin/env bash\nexit 7\n" >"$UNREAD/tests/exit7.test.sh"
mkdir "$UNREAD/closed"
chmod 000 "$UNREAD/closed"
refused "an unreadable folder in the checkout" run_in "$UNREAD" "$UNREAD/tests/exit7.test.sh"
mutant_copy "$SCRATCH/nofindrc" '*) die "cannot search every folder under $d" ;;' '*) ;;'
printf "#!/usr/bin/env bash\nexit 7\n" >"$SCRATCH/nofindrc/tests/exit7.test.sh"
mkdir "$SCRATCH/nofindrc/closed"
chmod 000 "$SCRATCH/nofindrc/closed"
NR=$(run_in "$SCRATCH/nofindrc" "$SCRATCH/nofindrc/tests/exit7.test.sh" 2>&1)
NRRC=$?
check "control without the unreadable-folder check: the test runs" "$([ "$NRRC" -eq 7 ] && echo 1 || echo 0)" "rc=$NRRC $NR"
chmod 755 "$UNREAD/closed" "$SCRATCH/nofindrc/closed"
NOTE=$(run_in "$T" "$T/tests/exit124.test.sh" 2>&1 >/dev/null)
check "an unreadable folder under /usr or /etc is only noted, never refused" "$([ "$(has "$NOTE" "run-isolated: note:")" = 1 ] || [ -z "$(find /usr /etc -type d ! -readable 2>/dev/null | head -1)" ] && echo 1 || echo 0)" "$NOTE"

echo "== output goes through a pipe =="
cat >"$T/tests/output.test.sh" <<'OUTPUT'
#!/usr/bin/env bash
echo "before-cut"
: >/proc/self/fd/1
echo "cut-exit=$?"
echo "overwrite" >/proc/self/fd/1
if timeout 2 cat </proc/self/fd/1 >/dev/null 2>&1; then echo "readback=returned"; else echo "readback=none-or-timeout"; fi
echo "after"
OUTPUT
printf 'KEEP-THIS-LINE\n' >"$SCRATCH/out.txt"
run_in "$T" "$T/tests/output.test.sh" >>"$SCRATCH/out.txt" 2>&1
OUTFILE=$(cat "$SCRATCH/out.txt")
check "text already in the output file survived" "$([ "$(head -1 "$SCRATCH/out.txt")" = "KEEP-THIS-LINE" ] && echo 1 || echo 0)"
check "test output was appended" "$(has "$OUTFILE" "before-cut")"
check "the read-back attempt got nothing" "$(has "$OUTFILE" "readback=none-or-timeout")"
check "output after the attempts still arrives" "$(has "$OUTFILE" "after")"

echo "== exit code and skip text =="
printf '#!/usr/bin/env bash\necho "SKIP: no gpu"\nexit 7\n' >"$T/tests/exit7.test.sh"
OUT7=$(run_in "$T" "$T/tests/exit7.test.sh" 2>&1)
RC7=$?
check "exit code comes back unchanged" "$([ "$RC7" -eq 7 ] && echo 1 || echo 0)" "rc=$RC7"
check "SKIP text arrives intact" "$(has "$OUT7" "SKIP: no gpu")"

echo "== the runner's own text =="
PATTERNS=$(python3 -I -c '
import re, sys
s = open(sys.argv[1]).read()
for name in ("TEXT_TARGET", "TEXT_PLOG"):
    m = re.search(r"^" + name + r" = re.compile\(r\"(.*)\"\)$", s, flags=re.M)
    print(m.group(1) if m else "MISSING")
' "$GUARD")
TT=$(sed -n 1p <<<"$PATTERNS")
TP=$(sed -n 2p <<<"$PATTERNS")
check "guard patterns were found" "$([ "$TT" != MISSING ] && [ "$TP" != MISSING ] && echo 1 || echo 0)"
matches() { python3 -I -c '
import re, sys
text = open(sys.argv[3]).read()
print(1 if re.search(sys.argv[1], text) or re.search(sys.argv[2], text) else 0)
' "$TT" "$TP" "$1"; }
check "runner text matches no run-file pattern" "$([ "$(matches "$RUNNER")" = 0 ] && echo 1 || echo 0)"
check "this test's text matches no run-file pattern" "$([ "$(matches "${BASH_SOURCE[0]}")" = 0 ] && echo 1 || echo 0)"
check "control: the patterns match an existing test file" "$([ "$(matches "$REPO_ROOT/tests/scope-writes.test.sh")" = 1 ] && echo 1 || echo 0)"

echo "== refusals =="
H=$(hash_of "$T/tests/run-isolated.sh")
RUN="$T/tests/run-isolated.sh"
OK="$T/tests/exit7.test.sh"
refused "no test file" bash "$RUN" --sha256 "$H"
refused "two test files" bash "$RUN" --sha256 "$H" "$OK" "$OK"
refused "no hash" bash "$RUN" "$OK"
refused "wrong hash" bash "$RUN" --sha256 0000000000000000000000000000000000000000000000000000000000000000 "$OK"
ln -s "$OK" "$T/tests/link.test.sh"
refused "a link" bash "$RUN" --sha256 "$H" "$T/tests/link.test.sh"
cp "$OK" "$T/outside.test.sh"
refused "a file outside tests" bash "$RUN" --sha256 "$H" "$T/outside.test.sh"
mkdir -p "$T/tests/sub"
cp "$OK" "$T/tests/sub/deep.test.sh"
refused "a file below tests" bash "$RUN" --sha256 "$H" "$T/tests/sub/deep.test.sh"
cp "$OK" "$T/tests/notatest.sh"
refused "a file not named *.test.sh" bash "$RUN" --sha256 "$H" "$T/tests/notatest.sh"
OTHER="$SCRATCH/other"
mkcheckout "$OTHER"
cp "$OK" "$OTHER/tests/exit7.test.sh"
refused "another checkout's test" bash "$RUN" --sha256 "$H" "$OTHER/tests/exit7.test.sh"

NOBWRAP="$SCRATCH/nobwrap"
mkcheckout "$NOBWRAP"
sed -i 's|^BWRAP=.*|BWRAP=/nonexistent/bwrap|' "$NOBWRAP/tests/run-isolated.sh"
cp "$OK" "$NOBWRAP/tests/exit7.test.sh"
refused "HOME unset" env -u HOME bash "$RUN" --sha256 "$H" "$OK"
refused "a missing bwrap" bash "$NOBWRAP/tests/run-isolated.sh" --sha256 "$(hash_of "$NOBWRAP/tests/run-isolated.sh")" "$NOBWRAP/tests/exit7.test.sh"

SOCKCO="$SCRATCH/sockco"
mkcheckout "$SOCKCO"
cp "$OK" "$SOCKCO/tests/exit7.test.sh"
python3 -I -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])' "$SOCKCO/a.sock"
refused "a socket file in the checkout" run_in "$SOCKCO" "$SOCKCO/tests/exit7.test.sh"

HOMEIS="$SCRATCH/homeis"
mkcheckout "$HOMEIS"
cp "$OK" "$HOMEIS/tests/exit7.test.sh"
refused "home is the checkout" env HOME="$HOMEIS" bash "$HOMEIS/tests/run-isolated.sh" --sha256 "$(hash_of "$HOMEIS/tests/run-isolated.sh")" "$HOMEIS/tests/exit7.test.sh"
mkdir -p "$HOMEIS/inner"
refused "home is inside the checkout" env HOME="$HOMEIS/inner" bash "$HOMEIS/tests/run-isolated.sh" --sha256 "$(hash_of "$HOMEIS/tests/run-isolated.sh")" "$HOMEIS/tests/exit7.test.sh"

INCLAUDE="$HOME/.claude/co"
mkcheckout "$INCLAUDE"
cp "$OK" "$INCLAUDE/tests/exit7.test.sh"
refused "checkout under ~/.claude" run_in "$INCLAUDE" "$INCLAUDE/tests/exit7.test.sh"
INGEMINI="$HOME/.gemini/co"
mkcheckout "$INGEMINI"
cp "$OK" "$INGEMINI/tests/exit7.test.sh"
refused "checkout under ~/.gemini" run_in "$INGEMINI" "$INGEMINI/tests/exit7.test.sh"

echo
echo "Passed: $TOTAL_PASS  Failed: $TOTAL_FAIL  Skipped: $SKIPPED"
[ "$TOTAL_FAIL" -eq 0 ]
