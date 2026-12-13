#!/usr/bin/env bash
# Contract tests for smart-test.sh running a *_test.go edit from its owning module.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="${SMART_TEST_SCRIPT:-$REPO_ROOT/agent-agnostic/hooks/smart-test.sh}"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -e "$d" ] && rm -rf "$d"
  done
  return 0
}
trap cleanup EXIT

if ! command -v go >/dev/null 2>&1 || ! go version >/dev/null 2>&1; then
  echo "SKIP: go not on PATH"
  exit 0
fi

# new_module <dir> <want-value> -- module with pkg util and pkg app whose test imports util
new_module() {
  mkdir -p "$1/util" "$1/app"
  printf 'module example.com/nested\n\ngo 1.21\n' >"$1/go.mod"
  printf 'package util\n\nfunc Value() int { return 7 }\n' >"$1/util/util.go"
  printf 'package app\n' >"$1/app/app.go"
  cat >"$1/app/app_test.go" <<GO
package app

import (
	"testing"

	"example.com/nested/util"
)

func TestValue(t *testing.T) {
	if util.Value() != $2 {
		t.Fatal("unexpected value")
	}
}
GO
}

payload() {
  python3 -c '
import json, sys
print(json.dumps({"tool_name": "Edit", "file_path": sys.argv[1], "cwd": sys.argv[2]}))
' "$1" "$2"
}

CODE=0
ERR=""
run_hook() {
  (cd "$1" && CLAUDE_HOOKS_TEST_MODES=focused,package timeout 120 bash "$SCRIPT" <"$2" >/dev/null 2>"$3")
  CODE=$?
  ERR=$(cat "$3")
}

pl=$(mktemp); SCRATCH_DIRS+=("$pl"); errf=$(mktemp); SCRATCH_DIRS+=("$errf")

# 01 nested module test importing a sibling package passes from the repo root
root=$(mktemp -d); SCRATCH_DIRS+=("$root")
new_module "$root/tools/nested" 7
payload "$root/tools/nested/app/app_test.go" "$root" >"$pl"
run_hook "$root" "$pl" "$errf"
if [ "$CODE" = "0" ] && ! printf '%s' "$ERR" | grep -qE 'is not in std|cannot find main module'; then
  pass "01 nested-module test with sibling import passes from repo root"
else
  fail "01 nested-module test with sibling import passes from repo root" "code=$CODE err=[$ERR]"
fi

# 02 same from the module dir
payload "$root/tools/nested/app/app_test.go" "$root/tools/nested" >"$pl"
run_hook "$root/tools/nested" "$pl" "$errf"
if [ "$CODE" = "0" ] && ! printf '%s' "$ERR" | grep -qE 'is not in std|cannot find main module'; then
  pass "02 nested-module test passes from the module dir"
else
  fail "02 nested-module test passes from the module dir" "code=$CODE err=[$ERR]"
fi

# 03 failing test reports failure
root=$(mktemp -d); SCRATCH_DIRS+=("$root")
new_module "$root/tools/nested" 8
payload "$root/tools/nested/app/app_test.go" "$root" >"$pl"
run_hook "$root" "$pl" "$errf"
if [ "$CODE" != "0" ] && printf '%s' "$ERR" | grep -qF 'Tests failed in'; then
  pass "03 failing nested-module test is reported"
else
  fail "03 failing nested-module test is reported" "code=$CODE err=[$ERR]"
fi

# 04 root go.mod works
root=$(mktemp -d); SCRATCH_DIRS+=("$root")
new_module "$root" 7
payload "$root/app/app_test.go" "$root" >"$pl"
run_hook "$root" "$pl" "$errf"
if [ "$CODE" = "0" ]; then
  pass "04 root go.mod test passes"
else
  fail "04 root go.mod test passes" "code=$CODE err=[$ERR]"
fi

# 05 no go.mod keeps the direct-file run
root=$(mktemp -d); SCRATCH_DIRS+=("$root")
printf 'package solo\n\nimport "testing"\n\nfunc TestSolo(t *testing.T) {}\n' >"$root/solo_test.go"
payload "$root/solo_test.go" "$root" >"$pl"
run_hook "$root" "$pl" "$errf"
if [ "$CODE" = "0" ] && printf '%s' "$ERR" | grep -qF 'Tests passed in'; then
  pass "05 no go.mod above the file keeps the direct-file run"
else
  fail "05 no go.mod above the file keeps the direct-file run" "code=$CODE err=[$ERR]"
fi

# 06 a go.mod above the repo root is ignored (recording fake go shows cwd and args)
outer=$(mktemp -d); SCRATCH_DIRS+=("$outer")
printf 'module example.com/outer\n\ngo 1.21\n' >"$outer/go.mod"
mkdir -p "$outer/repo" "$outer/fakebin"
git -C "$outer/repo" init -q
printf 'package solo\n\nimport "testing"\n\nfunc TestSolo(t *testing.T) {}\n' >"$outer/repo/solo_test.go"
printf '#!/usr/bin/env bash\n[ "$1" = version ] && { echo "go version fake"; exit 0; }\nprintf "%%s|%%s\\n" "$PWD" "$*" >>"%s/calls.log"\n' "$outer" >"$outer/fakebin/go"
chmod +x "$outer/fakebin/go"
repo_real=$(cd "$outer/repo" && pwd -P)
payload "$outer/repo/solo_test.go" "$outer/repo" >"$pl"
(cd "$outer/repo" && PATH="$outer/fakebin:$PATH" CLAUDE_HOOKS_TEST_MODES=focused,package timeout 120 bash "$SCRIPT" <"$pl" >/dev/null 2>"$errf")
calls=$(cat "$outer/calls.log" 2>/dev/null || true)
if printf '%s' "$calls" | grep -qF "$repo_real|" && ! printf '%s' "$calls" | grep -qF "$outer|" && ! printf '%s' "$calls" | grep -qF '|test ./repo'; then
  pass "06 go.mod above the repo root is ignored"
else
  fail "06 go.mod above the repo root is ignored" "calls=[$calls]"
fi

# 07 a go whose version probe passes on a pipe but goes silent on a file is rejected
broke=$(mktemp -d); SCRATCH_DIRS+=("$broke")
mkdir -p "$broke/repo" "$broke/badbin" "$broke/home/go/bin"
git -C "$broke/repo" init -q
printf 'package solo\n\nimport "testing"\n\nfunc TestSolo(t *testing.T) {}\n' >"$broke/repo/solo_test.go"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s/bad.log"\n[ -f /proc/self/fd/1 ] && { [ "$1" = version ] && exit 0; exit 1; }\n[ "$1" = version ] && { echo "go version fake"; exit 0; }\nexit 0\n' "$broke" >"$broke/badbin/go"
printf '#!/usr/bin/env bash\n[ "$1" = version ] && { echo "go version fake"; exit 0; }\nexit 0\n' >"$broke/home/go/bin/go"
chmod +x "$broke/badbin/go" "$broke/home/go/bin/go"
payload "$broke/repo/solo_test.go" "$broke/repo" >"$pl"
(cd "$broke/repo" && HOME="$broke/home" PATH="$broke/badbin:$PATH" CLAUDE_HOOKS_TEST_MODES=focused,package timeout 120 bash "$SCRIPT" <"$pl" >/dev/null 2>"$errf")
code7=$?
badlog=$(cat "$broke/bad.log" 2>/dev/null || true)
if [ "$code7" = "0" ] && ! printf '%s' "$badlog" | grep -qE '^test( |$)'; then
  pass "07 go that is silent on file stdout is rejected by the probe"
else
  fail "07 go that is silent on file stdout is rejected by the probe" "code=$code7 badlog=[$badlog]"
fi

echo "passed=$TOTAL_PASS failed=$TOTAL_FAIL"
[ "$TOTAL_FAIL" = "0" ]
