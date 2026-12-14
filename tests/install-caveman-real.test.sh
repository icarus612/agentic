#!/usr/bin/env bash
# Real-CLI check for install-caveman.sh (recording shim, no network): bash tests/install-caveman-real.test.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/install-caveman.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

contains() { case "$1" in *"$2"*) return 0 ;; esac; return 1; }

expect_has() {
  if contains "$3" "$2"; then pass "$1"; else fail "$1" "missing [$2] in [$3]"; fi
}

expect_lacks() {
  if contains "$3" "$2"; then fail "$1" "unexpected [$2] in [$3]"; else pass "$1"; fi
}

expect_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got [$2] want [$3]"; fi
}

real_state_present() {
  local home="$1" cli
  cli=$(command -v caveman 2>/dev/null) || return 1
  [ -n "$cli" ] || return 1
  [ -f "$home/.caveman/cloud.json" ] || return 1
  node -e 'const j=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));process.exit(j&&typeof j.modules==="object"&&j.modules&&!Array.isArray(j.modules)?0:1)' "$home/.caveman/cloud.json" 2>/dev/null
}

if [ ! -f "$SCRIPT" ]; then
  bash -n "$0" && echo "script under test absent; suite syntax OK"
  exit 0
fi

echo "case 2: skip path with empty HOME"
EMPTY_HOME="$TMP_ROOT/empty-home"
mkdir -p "$EMPTY_HOME"
if real_state_present "$EMPTY_HOME"; then
  fail "empty HOME reports absent" "real_state_present returned present"
else
  pass "empty HOME reports absent"
  echo "SKIP: real caveman CLI or cloud.json absent under $EMPTY_HOME"
fi

echo "case 1: real CLI, real cloud.json copy"
if ! real_state_present "$HOME"; then
  echo "SKIP: real caveman CLI or $HOME/.caveman/cloud.json absent"
else
  REAL_CAVEMAN=$(command -v caveman)
  REAL_PNPM=$(command -v pnpm || true)
  SHIM="$TMP_ROOT/shim"
  LOG="$TMP_ROOT/shim.log"
  CAVEHOME="$TMP_ROOT/cavehome"
  mkdir -p "$SHIM" "$CAVEHOME"
  : >"$LOG"
  cp "$HOME/.caveman/cloud.json" "$CAVEHOME/cloud.json"

  cat >"$SHIM/caveman" <<EOF
#!/usr/bin/env bash
echo "caveman \$*" >>"$LOG"
case "\$1" in
  setup | install | add) echo "REFUSED caveman \$1" >>"$LOG"; echo "shim refuses \$1" >&2; exit 99 ;;
esac
exec "$REAL_CAVEMAN" "\$@"
EOF
  cat >"$SHIM/pnpm" <<EOF
#!/usr/bin/env bash
echo "pnpm \$*" >>"$LOG"
case "\$1" in
  add | install | dlx) echo "REFUSED pnpm \$1" >>"$LOG"; echo "shim refuses \$1" >&2; exit 99 ;;
esac
[ -n "$REAL_PNPM" ] || exit 1
exec "$REAL_PNPM" "\$@"
EOF
  chmod +x "$SHIM/caveman" "$SHIM/pnpm"

  PATH="$SHIM:$PATH" CAVEMAN_HOME="$CAVEHOME" bash "$SCRIPT" >"$TMP_ROOT/out" 2>"$TMP_ROOT/err"
  rc=$?
  last=$(tail -n 1 "$TMP_ROOT/out")
  log=$(cat "$LOG")

  expect_eq "real run: exit 0" "$rc" "0"
  expect_has "real run: final line reports setup already" "setup already" "$last"
  expect_has "real run: final line is CAVEMAN report" "CAVEMAN: " "$last"
  expect_has "real run: telemetry off (config)" "telemetry off (config)" "$last"
  expect_has "real run: agents unwired" "agents unwired" "$last"
  expect_lacks "shim log: no setup call" "caveman setup" "$log"
  expect_lacks "shim log: nothing refused (no setup/install/add)" "REFUSED" "$log"
  expect_has "shim log: shim was on the path" "caveman " "$log"
  if [ "$rc" != 0 ]; then echo "stdout: $(cat "$TMP_ROOT/out")"; echo "stderr: $(cat "$TMP_ROOT/err")"; fi
fi

echo
echo "passed=$TOTAL_PASS failed=$TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
