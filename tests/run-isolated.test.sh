#!/usr/bin/env bash
# Tests for tests/run-isolated.sh; contacts no real program: bash tests/run-isolated.test.sh

set -uo pipefail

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
for n in 3 4 5 6 7 8 9 12 13 14 15 16 17 18 19 20; do
  [ -e /proc/\$\$/fd/\$n ] && echo "fd-open=\$n"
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
check "no open files above 2" "$(lacks "$OUT" "fd-open=")"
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
for n in 3 4 5 6 7 8 9 12 13 14 15 16 17 18 19 20; do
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
r = subprocess.run(["bash", runner, "--sha256", digest, test], pass_fds=(f.fileno(), a.fileno()),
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
refused() {
  local label="$1"
  shift
  local msg rc
  msg=$("$@" 2>&1 >/dev/null)
  rc=$?
  check "refused: $label" "$([ "$rc" -ne 0 ] && grep -q 'run-isolated:' <<<"$msg" && echo 1 || echo 0)" "rc=$rc msg=$msg"
}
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
