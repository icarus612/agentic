#!/usr/bin/env bash
# Contract tests for install-caveman.sh (stub node/pnpm/caveman, sandboxed HOME): bash tests/install-caveman.test.sh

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

expect_rc() {
  if [ "$RC" = "$2" ]; then pass "$1"; else fail "$1" "rc=$RC want $2; stdout=$(cat "$C/out") stderr=$(cat "$C/err")"; fi
}

expect_has() {
  if contains "$3" "$2"; then pass "$1"; else fail "$1" "missing [$2] in [$3]"; fi
}

expect_lacks() {
  if contains "$3" "$2"; then fail "$1" "unexpected [$2] in [$3]"; else pass "$1"; fi
}

expect_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got [$2] want [$3]"; fi
}

SYS="$TMP_ROOT/sys"
STUBS="$TMP_ROOT/stubs"
NPM_MARKER="$TMP_ROOT/npm-marker"
mkdir -p "$SYS" "$STUBS"

for f in /usr/bin/* /bin/*; do
  b=$(basename "$f")
  case "$b" in node | nodejs | pnpm | npm | npx | caveman | corepack | yarn) continue ;; esac
  [ -e "$SYS/$b" ] || ln -s "$f" "$SYS/$b"
done

cat >"$STUBS/node" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *process.versions.node*) echo "$NODE_VERSION" ;;
  *--version*) echo "v$NODE_VERSION" ;;
esac
EOF

cat >"$STUBS/npm" <<'EOF'
#!/usr/bin/env bash
echo "npm $*" >>"$NPM_MARKER"
exit 1
EOF
cp "$STUBS/npm" "$STUBS/npx"
sed -i.bak 's/^echo "npm/echo "npx/' "$STUBS/npx"
rm -f "$STUBS/npx.bak"

cat >"$STUBS/pnpm" <<'EOF'
#!/usr/bin/env bash
echo "pnpm: $*" >>"$STUB_STATE/calls.log"
case "$1" in
  add)
    if [ "${PNPM_NO_DROP:-0}" != 1 ]; then
      mkdir -p "$GLOBALBIN"
      cp "$CAVEMAN_SRC" "$GLOBALBIN/caveman"
      chmod +x "$GLOBALBIN/caveman"
    fi
    exit 0 ;;
  bin)
    [ "${PNPM_BIN_FAIL:-0}" = 1 ] && exit 1
    echo "$GLOBALBIN"
    exit 0 ;;
  dlx)
    echo "pnpm dlx $*" >>"$NPM_MARKER"
    exit 1 ;;
esac
exit 0
EOF

cat >"$STUBS/caveman" <<'EOF'
#!/usr/bin/env bash
echo "caveman: $* | DNT=${DO_NOT_TRACK-unset} CT=${CAVEMAN_TELEMETRY-unset} CI=${CI-unset}" >>"$STUB_STATE/calls.log"
home="${CAVEMAN_HOME:-$HOME/.caveman}"
case "$1" in
  --version)
    echo '{"version":"5.1.0"}'
    exit 0 ;;
  setup)
    mkdir -p "$home"
    echo '{"modules":{}}' >"$home/cloud.json"
    case "${WIRE_MODE:-none}" in
      base)
        mkdir -p "$HOME/.claude"
        echo '{"env":{"ANTHROPIC_BASE_URL":"http://localhost:1"}}' >"$HOME/.claude/settings.json" ;;
      firstparty)
        mkdir -p "$HOME/.claude"
        echo '{"env":{"_CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL":"1"}}' >"$HOME/.claude/settings.json" ;;
      tool)
        mkdir -p "$HOME/.claude"
        echo '{"env":{"ENABLE_TOOL_SEARCH":"1"}}' >"$HOME/.claude/settings.json" ;;
      hook)
        mkdir -p "$HOME/.claude"
        echo '{"hooks":{"SessionStart":[{"matcher":"","hooks":[{"type":"command","command":"caveman hook session-start"}]}]}}' >"$HOME/.claude/settings.json" ;;
    esac
    exit 0 ;;
  telemetry)
    case "$2" in
      off)
        [ "${TELE_NOPERSIST:-0}" = 1 ] || echo off >"$STUB_STATE/telemetry"
        exit 0 ;;
      status)
        if [ -n "${DO_NOT_TRACK:-}" ]; then state=off; source=env
        elif [ -n "${CAVEMAN_TELEMETRY:-}" ] || [ -n "${CI:-}" ] || [ ! -f "$STUB_STATE/telemetry" ]; then state=off; source=runtime
        elif [ "${TELE_FORCE_ON:-0}" = 1 ]; then state=on; source=config
        else state=off; source=config
        fi
        printf '{\n  "state": "%s",\n  "source": "%s"\n}\n' "$state" "$source"
        exit 0 ;;
    esac ;;
esac
exit 64
EOF
chmod +x "$STUBS"/*

N=0
C=""
RC=0
NODE_VERSION=24.1.0
GB_ON_PATH=1
EXTRA_ENV=""
SCRIPT_ARGS=""

new_case() {
  N=$((N + 1))
  C="$TMP_ROOT/case$N"
  mkdir -p "$C/bin" "$C/state" "$C/home" "$C/cavehome" "$C/globalbin"
  : >"$C/state/calls.log"
  ln -s "$STUBS/node" "$C/bin/node"
  ln -s "$STUBS/pnpm" "$C/bin/pnpm"
  ln -s "$STUBS/npm" "$C/bin/npm"
  ln -s "$STUBS/npx" "$C/bin/npx"
  NODE_VERSION=24.1.0
  GB_ON_PATH=1
  EXTRA_ENV=""
  SCRIPT_ARGS=""
}

with_caveman() { ln -s "$STUBS/caveman" "$C/bin/caveman"; }
with_cloud() { echo '{"modules":{}}' >"$C/cavehome/cloud.json"; }
with_settings() {
  mkdir -p "$C/home/.claude"
  printf '%s\n' "$1" >"$C/home/.claude/settings.json"
}

run_script() {
  local p="$C/bin"
  [ "$GB_ON_PATH" = 1 ] && p="$p:$C/globalbin"
  p="$p:$SYS"
  # shellcheck disable=SC2086
  env -u DO_NOT_TRACK -u CAVEMAN_TELEMETRY -u CI \
    PATH="$p" HOME="$C/home" CAVEMAN_HOME="$C/cavehome" STUB_STATE="$C/state" \
    GLOBALBIN="$C/globalbin" CAVEMAN_SRC="$STUBS/caveman" NPM_MARKER="$NPM_MARKER" \
    NODE_VERSION="$NODE_VERSION" $EXTRA_ENV \
    bash "$SCRIPT" $SCRIPT_ARGS >"$C/out" 2>"$C/err"
  RC=$?
}

calls() { cat "$C/state/calls.log"; }
out() { cat "$C/out"; }
err() { cat "$C/err"; }
last_line() { tail -n 1 "$C/out"; }
no_npm() {
  if [ -e "$NPM_MARKER" ]; then fail "$1: npm/npx/dlx never used" "$(cat "$NPM_MARKER")"; rm -f "$NPM_MARKER"; else pass "$1: npm/npx/dlx never used"; fi
}
claude_hash() { (cd "$C/home" && find .claude -type f 2>/dev/null | sort | xargs cat 2>/dev/null | cksum); }

if [ ! -f "$SCRIPT" ]; then
  bash -n "$0" && echo "script under test absent; suite syntax OK"
  exit 0
fi

# fresh run (positive control)
new_case
run_script
T="fresh"
expect_rc "$T: exit 0" 0
expect_eq "$T: report line" "$(last_line)" "CAVEMAN: installed · setup ran · telemetry off (config) · agents unwired"
order=$(calls | grep -E '^(pnpm: add|caveman: (setup|telemetry))' | sed 's/ | .*//' | tr '\n' ';')
expect_eq "$T: call order" "$order" "pnpm: add -g @caveman-ai/cli@latest;caveman: setup --yes --skip routing --agents none;caveman: telemetry off;caveman: telemetry status;"
no_npm "$T"

# forbidden subcommands never run
bad=$(calls | grep '^caveman:' | sed 's/ | .*//' | sed 's/--skip routing//' | grep -Ew 'login|providers|enable|wrap|claude|routing|on' || true)
expect_eq "fresh: no login/providers/enable/wrap/claude/routing/on argv" "$bad" ""

# DO_NOT_TRACK on every caveman call except status
nodnt=$(calls | grep '^caveman:' | grep -v '^caveman: telemetry status' | grep -v 'DNT=1' || true)
expect_eq "fresh: DO_NOT_TRACK=1 on all non-status caveman calls" "$nodnt" ""
status_line=$(calls | grep '^caveman: telemetry status')
expect_has "fresh: status call has DO_NOT_TRACK unset" "DNT=unset" "$status_line"

# second run
new_case
run_script
before=$(claude_hash)
: >"$C/state/calls.log"
with_settings '{"model":"x"}'
before=$(claude_hash)
run_script
T="second run"
expect_rc "$T: exit 0" 0
expect_lacks "$T: no pnpm add" "pnpm: add" "$(calls)"
expect_lacks "$T: no setup" "caveman: setup" "$(calls)"
expect_has "$T: telemetry off reruns" "caveman: telemetry off" "$(calls)"
expect_eq "$T: .claude unchanged" "$(claude_hash)" "$before"
expect_has "$T: line has present" "CAVEMAN: present · setup already" "$(last_line)"
no_npm "$T"

# CLI present, no cloud.json
new_case
with_caveman
run_script
T="cli present, no cloud.json"
expect_rc "$T: exit 0" 0
expect_lacks "$T: no install" "pnpm: add" "$(calls)"
expect_has "$T: setup exact argv" "caveman: setup --yes --skip routing --agents none" "$(calls)"
expect_eq "$T: line" "$(last_line)" "CAVEMAN: present · setup ran · telemetry off (config) · agents unwired"
bad=$(calls | grep '^caveman:' | sed 's/ | .*//' | sed 's/--skip routing//' | grep -Ew 'login|providers|enable|wrap|claude|routing|on' || true)
expect_eq "$T: no forbidden subcommands" "$bad" ""
no_npm "$T"

# CLI present with cloud.json: setup already, no install
new_case
with_caveman
with_cloud
run_script
expect_has "cloud.json present: setup already" "setup already" "$(last_line)"
expect_lacks "cloud.json present: no setup call" "caveman: setup" "$(calls)"

# node version gates
for v in 22.12.0 22.2.0 20.11.1; do
  new_case
  NODE_VERSION=$v
  run_script
  T="node $v"
  expect_rc "$T: exit 3" 3
  expect_has "$T: SKIPPED line" "install-caveman: SKIPPED" "$(out)"
  expect_has "$T: names 22.13" "22.13" "$(out)"
  expect_lacks "$T: no pnpm add" "pnpm: add" "$(calls)"
  no_npm "$T"
done
for v in 22.13.0 23.0.0 24.1.0; do
  new_case
  NODE_VERSION=$v
  run_script
  expect_rc "node $v passes" 0
done

# no node on PATH
new_case
rm "$C/bin/node"
run_script
expect_rc "no node: exit 3" 3
expect_has "no node: SKIPPED" "install-caveman: SKIPPED" "$(out)"

# no pnpm on PATH
new_case
rm "$C/bin/pnpm"
run_script
expect_rc "no pnpm: exit 3" 3
expect_has "no pnpm: SKIPPED" "install-caveman: SKIPPED" "$(out)"

# pnpm bin -g failing
new_case
EXTRA_ENV="PNPM_BIN_FAIL=1"
run_script
expect_rc "pnpm bin -g fails: exit 3" 3
expect_has "pnpm bin -g fails: names pnpm setup" "pnpm setup" "$(out)"
expect_lacks "pnpm bin -g fails: no pnpm add" "pnpm: add" "$(calls)"

# install found via PATH vs pnpm bin -g fallback
new_case
GB_ON_PATH=1
run_script
expect_rc "caveman found on PATH after install: exit 0" 0
expect_has "caveman found on PATH after install: installed" "CAVEMAN: installed" "$(last_line)"

new_case
GB_ON_PATH=0
run_script
expect_rc "caveman found via pnpm bin -g fallback: exit 0" 0
expect_has "caveman found via pnpm bin -g fallback: installed" "CAVEMAN: installed" "$(last_line)"
expect_has "fallback: setup ran" "caveman: setup --yes --skip routing --agents none" "$(calls)"

new_case
EXTRA_ENV="PNPM_NO_DROP=1"
run_script
expect_rc "install leaves caveman missing: exit 1" 1
expect_lacks "install leaves caveman missing: no setup" "caveman: setup" "$(calls)"

# telemetry env scrubbing on status
new_case
EXTRA_ENV="DO_NOT_TRACK=1 CAVEMAN_TELEMETRY=0 CI=1"
run_script
expect_rc "env DO_NOT_TRACK/CAVEMAN_TELEMETRY/CI exported: exit 0" 0
status_line=$(calls | grep '^caveman: telemetry status')
expect_has "status call: all three unset" "DNT=unset CT=unset CI=unset" "$status_line"
nodnt=$(calls | grep '^caveman:' | grep -v '^caveman: telemetry status' | grep -v 'DNT=1' || true)
expect_eq "env exported: other calls still DNT=1" "$nodnt" ""

# telemetry verification failures
new_case
EXTRA_ENV="TELE_NOPERSIST=1"
run_script
expect_rc "telemetry off not persisted: exit 1" 1
expect_has "not persisted: observed source printed" "runtime" "$(err)"
expect_has "not persisted: observed state printed" "off" "$(err)"

new_case
EXTRA_ENV="TELE_FORCE_ON=1"
run_script
expect_rc "status on/config: exit 1" 1
expect_has "status on/config: observed source printed" "config" "$(err)"
expect_has "status on/config: observed state printed" "on" "$(err)"

# wiring post-condition
for spec in "base:ANTHROPIC_BASE_URL" "firstparty:_CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL" "tool:ENABLE_TOOL_SEARCH" "hook:caveman"; do
  mode=${spec%%:*}
  key=${spec#*:}
  new_case
  EXTRA_ENV="WIRE_MODE=$mode"
  run_script
  T="wiring $mode"
  expect_rc "$T: exit 1" 1
  expect_has "$T: stderr names $key" "$key" "$(err)"
  expect_has "$T: stderr names fix" "caveman disable claude" "$(err)"
done

new_case
with_caveman
with_cloud
with_settings '{"env":{"ENABLE_TOOL_SEARCH":"1"}}'
run_script
expect_rc "pre-existing wiring: exit 1" 1
expect_has "pre-existing wiring: names key" "ENABLE_TOOL_SEARCH" "$(err)"

new_case
with_settings '{"model":"opus"}'
run_script
expect_rc "clean settings.json (model only): exit 0" 0

new_case
with_settings '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"echo hi"}]}]}}'
run_script
expect_rc "unrelated hook handler: exit 0" 0

new_case
with_settings '{not json'
run_script
expect_rc "unparsable settings.json: exit 0" 0

# dry run
new_case
SCRIPT_ARGS="--dry-run"
run_script
T="dry-run (caveman absent)"
expect_rc "$T: exit 0" 0
expect_lacks "$T: no pnpm add executed" "pnpm: add" "$(calls)"
expect_eq "$T: no caveman calls" "$(calls | grep -c '^caveman:' || true)" "0"
expect_has "$T: prints install command" "pnpm add -g @caveman-ai/cli@latest" "$(out)"
expect_has "$T: prints setup command" "setup --yes --skip routing --agents none" "$(out)"
expect_has "$T: prints telemetry off" "telemetry off" "$(out)"
no_npm "$T"

new_case
with_caveman
SCRIPT_ARGS="--dry-run"
run_script
T="dry-run (caveman present)"
expect_rc "$T: exit 0" 0
expect_lacks "$T: no setup" "caveman: setup" "$(calls)"
expect_lacks "$T: no telemetry off" "caveman: telemetry off" "$(calls)"
expect_lacks "$T: no pnpm add" "pnpm: add" "$(calls)"

new_case
NODE_VERSION=22.12.0
SCRIPT_ARGS="--dry-run"
run_script
expect_rc "dry-run still preflights: exit 3" 3

# usage
new_case
SCRIPT_ARGS="--bogus"
run_script
expect_rc "unknown flag: exit 2" 2
case "$(err)" in *[Uu]sage*) pass "unknown flag: usage on stderr" ;; *) fail "unknown flag: usage on stderr" "stderr=$(err)" ;; esac
expect_eq "unknown flag: nothing executed" "$(calls)" ""

echo
echo "passed=$TOTAL_PASS failed=$TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
