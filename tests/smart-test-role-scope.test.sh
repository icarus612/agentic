#!/usr/bin/env bash
# smart-test-role-scope.test.sh
#
# Contract test for smart-test.sh's blind-role short-circuit: the hook reads
# agent_type from the stdin JSON payload and exits 0 before running any suite
# when it is exactly "coder" or "contract-tester". Any other state (absent,
# other role, unknown token) runs the fixture's Go suite. No file is consulted
# for a role. Never reads smart-test.sh source.
#
# Usage: bash tests/smart-test-role-scope.test.sh   (exit 0 all pass, 1 otherwise)

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/smart-test.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -d "$d" ] && rm -rf "$d"
  done
}
trap cleanup EXIT

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

MARKER="zzqsmarttestfixturewidget"

new_go_fixture() {
  local d
  d=$(new_scratch)
  cat >"$d/go.mod" <<EOF
module $MARKER

go 1.21
EOF
  cat >"$d/${MARKER}.go" <<EOF
package $MARKER

func Add(a, b int) int {
	return a + b
}
EOF
  cat >"$d/${MARKER}_test.go" <<EOF
package $MARKER

import (
	"fmt"
	"testing"
)

func TestAdd(t *testing.T) {
	fmt.Println("${MARKER}-ran")
	if Add(2, 3) != 5 {
		t.Fatalf("${MARKER}: unexpected result")
	}
}
EOF
  printf '%s' "$d"
}

OUT=""
ERR=""
CODE=0
COMBINED=""

# run_hook <fixture> [agent_type]  (omit agent_type to send a payload without it)
run_hook() {
  local fixture="$1" agent_type="${2-}"
  local payload out_f err_f extra=""
  if [ -n "$agent_type" ]; then
    extra=$(printf ', "agent_type": "%s"' "$agent_type")
  fi
  payload=$(printf '{"tool_name": "Write", "file_path": "%s/%s.go", "cwd": "%s"%s}' \
    "$fixture" "$MARKER" "$fixture" "$extra")
  out_f=$(mktemp)
  err_f=$(mktemp)
  ( cd "$fixture" && printf '%s' "$payload" | "$SCRIPT" ) >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  COMBINED="${OUT}"$'\n'"${ERR}"
  rm -f "$out_f" "$err_f"
}

contains_marker() {
  case "$COMBINED" in
    *"$MARKER"*) return 0 ;;
    *) return 1 ;;
  esac
}

expect_runs() {
  local label="$1" fixture="$2" agent_type="${3-}"
  run_hook "$fixture" "$agent_type"
  if ! contains_marker; then
    fail "$label" "code=$CODE marker=[$MARKER] combined=[$COMBINED]"
    return
  fi
  pass "$label (code=$CODE)"
}

expect_skips() {
  local label="$1" fixture="$2" agent_type="$3"
  run_hook "$fixture" "$agent_type"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> exit 0" "code=$CODE combined=[$COMBINED]"
    return
  fi
  if contains_marker; then
    fail "$label -> no marker in combined output" "marker=[$MARKER] combined=[$COMBINED]"
    return
  fi
  pass "$label"
}

SYN_ERR_FILE=$(mktemp)
if bash -n "$SCRIPT" 2>"$SYN_ERR_FILE"; then
  pass "00: bash -n smart-test.sh exits 0"
else
  fail "00: bash -n smart-test.sh exits 0" "syntax error: $(cat "$SYN_ERR_FILE")"
  rm -f "$SYN_ERR_FILE"
  echo "sanity failed: nothing else can be trusted, stopping."
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
rm -f "$SYN_ERR_FILE"

# Positive controls run first so the no-leak cases below are meaningful.
case03() {
  expect_runs "03: POSITIVE CONTROL, agent_type=builder -> suite runs (marker present)" \
    "$(new_go_fixture)" builder
}
case03

case03b() {
  expect_runs "03b: POSITIVE CONTROL, no agent_type in payload -> suite runs (marker present)" \
    "$(new_go_fixture)"
}
case03b

case01() {
  expect_skips "01: agent_type=coder -> exit 0, no suite output leaks" \
    "$(new_go_fixture)" coder
}
case01

case02() {
  expect_skips "02: agent_type=contract-tester -> exit 0, no suite output leaks" \
    "$(new_go_fixture)" contract-tester
}
case02

case04() {
  expect_runs "04: agent_type=unknown token -> suite runs" \
    "$(new_go_fixture)" not-a-real-role
}
case04

case05() {
  expect_runs "05: agent_type=planner (not blind) -> suite runs" \
    "$(new_go_fixture)" planner
}
case05

# A stale dae-role file must have no effect: role comes only from agent_type.
case06() {
  local fixture
  fixture=$(new_go_fixture)
  mkdir -p "$fixture/.artifacts"
  printf 'coder\n' >"$fixture/.artifacts/dae-role"
  expect_runs "06: stale dae-role=coder file, no agent_type -> suite runs" "$fixture"
}
case06

case07() {
  local fixture
  fixture=$(new_go_fixture)
  mkdir -p "$fixture/.artifacts"
  printf 'builder\n' >"$fixture/.artifacts/dae-role"
  expect_skips "07: stale dae-role=builder file, agent_type=coder -> still skips" "$fixture" coder
}
case07

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
if [ "$TOTAL_FAIL" -eq 0 ]; then
  exit 0
else
  exit 1
fi
